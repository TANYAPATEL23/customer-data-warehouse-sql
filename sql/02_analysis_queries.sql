-- 02_analysis_queries.sql
-- Eight business questions answered from customer_rental_dw.

-- Q1. Country-level revenue, behavior and churn risk
SELECT
    co.country,
    COUNT(dw.customer_id)                     AS total_customers,
    ROUND(AVG(dw.total_spend), 2)             AS avg_spend,
    ROUND(SUM(dw.total_spend), 2)             AS total_revenue,
    ROUND(AVG(dw.total_rentals), 2)           AS avg_rentals,
    ROUND(AVG(dw.customer_lifetime_days), 2)  AS avg_loyalty_days,
    ROUND(AVG(DATEDIFF(ref.max_date, dw.last_rental_date)), 2) AS avg_days_inactive,
    CASE
        WHEN AVG(DATEDIFF(ref.max_date, dw.last_rental_date)) > 90 THEN 'High Churn Risk'
        WHEN AVG(DATEDIFF(ref.max_date, dw.last_rental_date)) > 60 THEN 'Medium Churn Risk'
        ELSE 'Actively Renting'
    END                                       AS country_churn_status,
    ROUND(SUM(dw.total_spend) / (SELECT SUM(total_spend) FROM customer_rental_dw) * 100, 2) AS pct_of_global_revenue,
    (
        SELECT dw2.favorite_category
        FROM customer_rental_dw dw2
        JOIN customer c2  ON dw2.customer_id = c2.customer_id
        JOIN address a2   ON c2.address_id   = a2.address_id
        JOIN city ci2     ON a2.city_id      = ci2.city_id
        WHERE ci2.country_id = co.country_id
        GROUP BY dw2.favorite_category
        ORDER BY COUNT(*) DESC
        LIMIT 1
    )                                         AS most_popular_genre
FROM customer_rental_dw dw
CROSS JOIN (SELECT MAX(last_rental_date) AS max_date FROM customer_rental_dw) ref  -- latest date in the data
JOIN customer c ON dw.customer_id = c.customer_id
JOIN address a  ON c.address_id   = a.address_id
JOIN city ci    ON a.city_id      = ci.city_id
JOIN country co ON ci.country_id  = co.country_id
WHERE c.active = 1
GROUP BY co.country_id, co.country
HAVING COUNT(dw.customer_id) >= 5
ORDER BY total_revenue DESC
LIMIT 25;

-- Q2. Top-spending long-tenure customers (200+ lifetime days)
SELECT
    dw.customer_id, dw.full_name, dw.store_id,
    dw.customer_lifetime_days, dw.total_rentals,
    ROUND(dw.total_spend, 2)  AS total_spend,
    ROUND(dw.avg_payment, 2)  AS avg_payment,
    dw.favorite_category,
    DATEDIFF(ref.max_date, dw.last_rental_date) AS days_since_last_rental,
    CASE
        WHEN DATEDIFF(ref.max_date, dw.last_rental_date) > 90 THEN 'High Churn Risk'
        WHEN DATEDIFF(ref.max_date, dw.last_rental_date) > 60 THEN 'Medium Churn Risk'
        ELSE 'Actively Renting'
    END AS churn_status
FROM customer_rental_dw dw
CROSS JOIN (SELECT MAX(last_rental_date) AS max_date FROM customer_rental_dw) ref
JOIN customer c ON dw.customer_id = c.customer_id
WHERE c.active = 1
  AND dw.customer_lifetime_days >= 200
ORDER BY dw.total_spend DESC
LIMIT 25;

-- Q3. Store-level performance: revenue, loyalty and churn
SELECT
    dw.store_id,
    COUNT(dw.customer_id)                AS total_customers,
    ROUND(SUM(dw.total_spend), 2)        AS store_total_revenue,
    ROUND(AVG(dw.total_spend), 2)        AS avg_customer_spend,
    ROUND(AVG(dw.total_rentals), 2)      AS avg_rentals_per_customer,
    SUM(CASE WHEN dw.customer_lifetime_days >= 200 THEN 1 ELSE 0 END) AS loyal_customers,
    ROUND(AVG(CASE WHEN dw.customer_lifetime_days >= 200 THEN 1 ELSE 0 END) * 100, 2) AS pct_loyal_customers,
    SUM(CASE WHEN DATEDIFF(ref.max_date, dw.last_rental_date) >= 60
             THEN 1 ELSE 0 END)          AS churn_risk_customers,
    ROUND(AVG(CASE WHEN DATEDIFF(ref.max_date, dw.last_rental_date) >= 60
                   THEN 1 ELSE 0 END) * 100, 2) AS pct_churn_risk_customers
FROM customer_rental_dw dw
CROSS JOIN (SELECT MAX(last_rental_date) AS max_date FROM customer_rental_dw) ref
GROUP BY dw.store_id
ORDER BY avg_customer_spend DESC, pct_loyal_customers DESC;

-- Q4. Spending and rental behavior by favorite category
SELECT
    favorite_category,
    COUNT(customer_id)              AS num_customers,
    ROUND(AVG(total_spend), 2)      AS avg_spend,
    ROUND(AVG(total_rentals), 2)    AS avg_rentals,
    ROUND(MAX(total_spend), 2)      AS highest_spender,
    ROUND(MIN(total_spend), 2)      AS lowest_spender,
    CASE
        WHEN AVG(total_spend) >= (SELECT AVG(total_spend) * 1.2 FROM customer_rental_dw) THEN 'Premium'
        WHEN AVG(total_spend) >= (SELECT AVG(total_spend)       FROM customer_rental_dw) THEN 'Mid'
        ELSE 'Budget'
    END                             AS spending_tier
FROM customer_rental_dw
GROUP BY favorite_category
HAVING COUNT(customer_id) > 5
ORDER BY avg_spend DESC
LIMIT 25;

-- Q5. Genre preferences of high-value customers (>= 1.5x average spend)
SELECT
    cat.name                         AS category,
    COUNT(DISTINCT c.customer_id)    AS high_value_customers_in_category,
    COUNT(r.rental_id)               AS rentals_by_high_value,
    ROUND(SUM(p.amount), 2)          AS spend_by_high_value,
    ROUND(COUNT(r.rental_id) / (
        SELECT COUNT(*)
        FROM rental r3
        JOIN customer c3            ON r3.customer_id  = c3.customer_id
        JOIN customer_rental_dw dw3 ON dw3.customer_id = c3.customer_id
        WHERE c3.active = 1
          AND dw3.total_spend >= (SELECT AVG(total_spend) * 1.5 FROM customer_rental_dw)
    ) * 100, 2)                      AS pct_of_high_value_rentals,
    ROUND(SUM(p.amount) / (
        SELECT SUM(p4.amount)
        FROM payment p4
        JOIN customer c4            ON p4.customer_id  = c4.customer_id
        JOIN customer_rental_dw dw4 ON dw4.customer_id = c4.customer_id
        WHERE c4.active = 1
          AND dw4.total_spend >= (SELECT AVG(total_spend) * 1.5 FROM customer_rental_dw)
    ) * 100, 2)                      AS pct_of_high_value_spend
FROM customer_rental_dw dw
JOIN customer c       ON dw.customer_id = c.customer_id
JOIN rental r         ON r.customer_id  = c.customer_id
JOIN payment p        ON p.rental_id    = r.rental_id
JOIN inventory i      ON i.inventory_id = r.inventory_id
JOIN film_category fc ON fc.film_id     = i.film_id
JOIN category cat     ON cat.category_id = fc.category_id
WHERE c.active = 1
  AND dw.total_spend >= (SELECT AVG(total_spend) * 1.5 FROM customer_rental_dw)
GROUP BY cat.name
ORDER BY spend_by_high_value DESC
LIMIT 25;

-- Q6. Highest-spending customers overall (VIP list)
SELECT
    customer_id, full_name, store_id, total_rentals,
    ROUND(total_spend, 2) AS total_spend,
    favorite_category
FROM customer_rental_dw
ORDER BY total_spend DESC
LIMIT 25;

-- Q7. High-frequency, below-average-spend customers (upsell targets)
SELECT
    dw.customer_id, dw.full_name, dw.store_id,
    dw.total_rentals,
    ROUND(dw.total_spend, 2)  AS total_spend,
    ROUND(dw.avg_payment, 2)  AS avg_payment,
    ROUND(dw.total_spend / NULLIF(dw.total_rentals, 0), 2) AS revenue_per_rental,
    dw.favorite_category
FROM customer_rental_dw dw
JOIN customer c ON dw.customer_id = c.customer_id
WHERE c.active = 1
  AND dw.total_rentals > (SELECT AVG(total_rentals) FROM customer_rental_dw)
  AND dw.total_spend   < (SELECT AVG(total_spend)   FROM customer_rental_dw)
ORDER BY dw.total_rentals DESC, dw.total_spend ASC
LIMIT 25;

-- Q8. Genre revenue efficiency: share of revenue vs share of customers
SELECT
    favorite_category,
    total_customers,
    total_revenue,
    avg_spend,
    revenue_per_customer,
    pct_of_global_revenue,
    pct_of_customer_base,
    revenue_punch_ratio,
    CASE
        WHEN revenue_punch_ratio > 1.2  THEN 'Punching Above Weight'
        WHEN revenue_punch_ratio >= 0.8 THEN 'Balanced'
        ELSE 'Underperforming'
    END AS genre_status
FROM (
    SELECT
        favorite_category,
        COUNT(customer_id)                                   AS total_customers,
        ROUND(SUM(total_spend), 2)                           AS total_revenue,
        ROUND(AVG(total_spend), 2)                           AS avg_spend,
        ROUND(SUM(total_spend) / COUNT(customer_id), 2)      AS revenue_per_customer,
        ROUND(SUM(total_spend) / (SELECT SUM(total_spend) FROM customer_rental_dw) * 100, 2) AS pct_of_global_revenue,
        ROUND(COUNT(customer_id) / (SELECT COUNT(customer_id) FROM customer_rental_dw) * 100, 2) AS pct_of_customer_base,
        ROUND((SUM(total_spend) / (SELECT SUM(total_spend) FROM customer_rental_dw)) /
              (COUNT(customer_id) / (SELECT COUNT(customer_id) FROM customer_rental_dw)), 2) AS revenue_punch_ratio
    FROM customer_rental_dw
    GROUP BY favorite_category
    HAVING COUNT(customer_id) > 3
) genre_stats
ORDER BY revenue_punch_ratio DESC
LIMIT 25;
