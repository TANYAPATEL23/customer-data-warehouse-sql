-- 03_functions_procedures.sql
-- Reusable business logic on top of customer_rental_dw.

-- Function 1: spending tier
DROP FUNCTION IF EXISTS fn_customer_tier;
DELIMITER $$
CREATE FUNCTION fn_customer_tier(p_total_spend DECIMAL(10,2))
RETURNS VARCHAR(20)
DETERMINISTIC
BEGIN
    RETURN CASE
        WHEN p_total_spend >= 150 THEN 'Platinum'
        WHEN p_total_spend >= 100 THEN 'Gold'
        WHEN p_total_spend >=  50 THEN 'Silver'
        ELSE                           'Bronze'
    END;
END $$
DELIMITER ;

-- Function 2: upsell priority vs. the global average payment
DROP FUNCTION IF EXISTS fn_upsell_priority;
DELIMITER $$
CREATE FUNCTION fn_upsell_priority(p_avg_payment DECIMAL(10,2))
RETURNS VARCHAR(30)
READS SQL DATA
BEGIN
    DECLARE v_avg DECIMAL(10,2);
    SELECT avg_avg_payment INTO v_avg FROM dw_global_kpis;
    RETURN CASE
        WHEN p_avg_payment < v_avg * 0.80 THEN 'High Upsell Priority'
        WHEN p_avg_payment < v_avg        THEN 'Medium Upsell Priority'
        ELSE                                   'Monitor'
    END;
END $$
DELIMITER ;

-- Procedure 1: campaign target lists (UPSELL, CHURN or VIP)
DROP PROCEDURE IF EXISTS sp_campaign_targets;
DELIMITER $$
CREATE PROCEDURE sp_campaign_targets(
    IN p_campaign_type VARCHAR(10),
    IN p_days          INT,
    IN p_min_spend     DECIMAL(10,2),
    IN p_limit_rows    INT
)
BEGIN
    DECLARE v_max_date    DATETIME;
    DECLARE v_avg_rentals DECIMAL(10,2);
    DECLARE v_avg_spend   DECIMAL(10,2);

    SELECT MAX(last_rental_date) INTO v_max_date FROM customer_rental_dw;
    SELECT AVG(total_rentals), AVG(total_spend)
      INTO v_avg_rentals, v_avg_spend
      FROM customer_rental_dw;

    IF UPPER(p_campaign_type) = 'UPSELL' THEN
        SELECT dw.customer_id, dw.full_name, dw.store_id,
               dw.total_rentals,
               ROUND(dw.total_spend, 2) AS total_spend,
               ROUND(dw.avg_payment, 2) AS avg_payment,
               ROUND(dw.total_spend / NULLIF(dw.total_rentals, 0), 2) AS revenue_per_rental,
               fn_upsell_priority(dw.avg_payment) AS upsell_priority,
               dw.favorite_category, 'UPSELL' AS campaign_type
        FROM customer_rental_dw dw
        JOIN customer c ON dw.customer_id = c.customer_id
        WHERE c.active = 1
          AND dw.total_rentals > v_avg_rentals
          AND dw.total_spend   < v_avg_spend
        ORDER BY dw.total_rentals DESC, dw.total_spend ASC
        LIMIT p_limit_rows;

    ELSEIF UPPER(p_campaign_type) = 'CHURN' THEN
        SELECT dw.customer_id, dw.full_name, dw.store_id,
               ROUND(dw.total_spend, 2) AS total_spend,
               dw.total_rentals, dw.favorite_category,
               dw.last_rental_date,
               DATEDIFF(v_max_date, dw.last_rental_date) AS days_inactive,
               fn_customer_tier(dw.total_spend) AS customer_tier,
               'CHURN' AS campaign_type
        FROM customer_rental_dw dw
        JOIN customer c ON dw.customer_id = c.customer_id
        WHERE c.active = 1
          AND DATEDIFF(v_max_date, dw.last_rental_date) >= p_days
        ORDER BY days_inactive DESC, total_spend DESC
        LIMIT p_limit_rows;

    ELSEIF UPPER(p_campaign_type) = 'VIP' THEN
        SELECT dw.customer_id, dw.full_name, dw.store_id,
               ROUND(dw.total_spend, 2) AS total_spend,
               dw.total_rentals, dw.favorite_category,
               fn_customer_tier(dw.total_spend) AS customer_tier,
               DATEDIFF(v_max_date, dw.last_rental_date) AS days_inactive,
               'VIP' AS campaign_type
        FROM customer_rental_dw dw
        JOIN customer c ON dw.customer_id = c.customer_id
        WHERE c.active = 1
          AND dw.total_spend >= p_min_spend
        ORDER BY dw.total_spend DESC
        LIMIT p_limit_rows;

    ELSE
        SELECT 'Invalid campaign type. Use UPSELL, CHURN, or VIP.' AS message;
    END IF;
END $$
DELIMITER ;

-- Procedure 2: store-level KPI summary
DROP PROCEDURE IF EXISTS sp_store_kpis;
DELIMITER $$
CREATE PROCEDURE sp_store_kpis(IN p_inactive_days INT)
BEGIN
    DECLARE v_max_date DATETIME;
    SELECT MAX(last_rental_date) INTO v_max_date FROM customer_rental_dw;

    SELECT
        dw.store_id,
        COUNT(*)                         AS total_customers,
        ROUND(SUM(dw.total_spend), 2)    AS store_total_revenue,
        ROUND(AVG(dw.total_spend), 2)    AS avg_customer_spend,
        ROUND(AVG(dw.total_rentals), 2)  AS avg_rentals_per_customer,
        ROUND(100 * AVG(CASE WHEN DATEDIFF(v_max_date, dw.last_rental_date) >= p_inactive_days
                             THEN 1 ELSE 0 END), 2) AS pct_churn_risk,
        ROUND(100 * AVG(CASE WHEN fn_customer_tier(dw.total_spend) IN ('Gold', 'Platinum')
                             THEN 1 ELSE 0 END), 2) AS pct_vip_customers
    FROM customer_rental_dw dw
    GROUP BY dw.store_id
    ORDER BY store_total_revenue DESC;
END $$
DELIMITER ;

-- Verification calls
CALL sp_campaign_targets('UPSELL', 60, 120, 25);
CALL sp_campaign_targets('CHURN',  60, 120, 25);
CALL sp_campaign_targets('VIP',    60, 120, 25);
CALL sp_store_kpis(60);
