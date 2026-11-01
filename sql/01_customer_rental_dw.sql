-- 01_customer_rental_dw.sql
-- Customer-level data warehouse stored as a view.
-- One row per customer, integrating 8 Sakila tables:
-- customer, rental, payment, inventory, film_category, category, store, staff.

DROP VIEW IF EXISTS customer_rental_dw;

CREATE VIEW customer_rental_dw AS
SELECT
    c.customer_id,
    CONCAT(c.first_name, ' ', c.last_name)                 AS full_name,
    c.store_id,

    COUNT(DISTINCT r.rental_id)                            AS total_rentals,
    COUNT(DISTINCT i.film_id)                              AS unique_films_rented,

    SUM(p.amount)                                          AS total_spend,
    AVG(p.amount)                                          AS avg_payment,

    MIN(r.rental_date)                                     AS first_rental_date,
    MAX(r.rental_date)                                     AS last_rental_date,
    DATEDIFF(MAX(r.rental_date), MIN(r.rental_date))       AS customer_lifetime_days,

    (
        SELECT cat.name
        FROM rental r2
        JOIN inventory i2      ON r2.inventory_id = i2.inventory_id
        JOIN film_category fc2 ON i2.film_id      = fc2.film_id
        JOIN category cat      ON fc2.category_id = cat.category_id
        WHERE r2.customer_id = c.customer_id
        GROUP BY cat.name
        ORDER BY COUNT(*) DESC, cat.name   -- tie-breaker so results are repeatable
        LIMIT 1
    )                                                      AS favorite_category

FROM customer c
JOIN rental r     ON c.customer_id  = r.customer_id
JOIN payment p    ON r.rental_id    = p.rental_id
JOIN inventory i  ON r.inventory_id = i.inventory_id
JOIN store s      ON c.store_id     = s.store_id
JOIN staff st     ON r.staff_id     = st.staff_id
GROUP BY
    c.customer_id,
    full_name,
    c.store_id;

-- Lookup table of global KPIs used by fn_upsell_priority
DROP TABLE IF EXISTS dw_global_kpis;
CREATE TABLE dw_global_kpis AS
SELECT
    AVG(avg_payment)   AS avg_avg_payment,
    AVG(total_spend)   AS avg_total_spend,
    AVG(total_rentals) AS avg_total_rentals
FROM customer_rental_dw;
