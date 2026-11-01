# Customer Data Warehouse (MySQL)

A customer-level data warehouse for a DVD rental business, built in MySQL on the Sakila sample database. It turns 8 transactional tables into one row per customer, then uses that view to answer 8 business questions and automate campaign lists for VIP, churn and upsell targeting.

Built for CIS 467 Data Warehousing & Visualisation, Simon Business School, University of Rochester (March 2026).

## The warehouse

`customer_rental_dw` is a view that joins **customer, rental, payment, inventory, film_category, category, store and staff** into a single customer profile covering **599 customers, 16,044 rentals and $67,406 in revenue**.

| Column | What it measures |
| --- | --- |
| `total_rentals` | How often the customer rents |
| `unique_films_rented` | Breadth of viewing |
| `total_spend` / `avg_payment` | Total value and typical transaction size |
| `first_rental_date` / `last_rental_date` | When the customer started and last engaged |
| `customer_lifetime_days` | Span between first and last rental |
| `favorite_category` | Most rented genre (correlated subquery, ties broken alphabetically) |

Instead of re-joining 8 tables for every report, analysts query one table.

## Business questions

| # | Question | Key result |
| --- | --- | --- |
| Q1 | Which countries drive revenue, and where is churn risk? | India leads with $6,354 (9.4% of revenue), then China ($5,480) and the US ($4,110) |
| Q2 | Who are the top long-tenure (200+ day) customers? | Ranked VIP list with churn status for each customer |
| Q3 | How do the two stores compare? | Store 1 earns more ($36,998 vs $30,409); Store 2 has slightly lower churn risk (72.9% vs 74.2%) |
| Q4 | Which genres attract the highest spenders? | Customers whose favorite genre is New spend the most on average ($117.35); Animation has the most customers (82) |
| Q5 | What do high-value customers (1.5x average spend) rent? | Family is the anchor genre for this segment |
| Q6 | Who are the top spenders overall? | VIP list led by a customer at $221.55 across 45 rentals |
| Q7 | Who rents often but spends below average? | Upsell list, e.g. 35 rentals at only $3.05 per rental |
| Q8 | Do any genres earn more than their share of customers? | No: every genre's revenue share is within 0.90x to 1.04x of its customer share |

## Reusable logic

| Object | Type | What it does |
| --- | --- | --- |
| `fn_customer_tier` | Function | Classifies customers as Bronze, Silver, Gold or Platinum by total spend |
| `fn_upsell_priority` | Function | Flags customers whose average payment is below the global average (from `dw_global_kpis`) |
| `sp_campaign_targets` | Procedure | Returns an UPSELL, CHURN or VIP target list, with thresholds passed in as parameters |
| `sp_store_kpis` | Procedure | Store-level KPI summary: revenue, average spend, churn risk %, VIP % |

Verification: `CALL sp_store_kpis(60)` returns Store 1 with 326 customers and $36,997.53 in revenue, and Store 2 with 273 customers and $30,409.03, which reconciles to the $67,406.56 total in the view.

## Files

| File | Contents |
| --- | --- |
| `sql/01_customer_rental_dw.sql` | The warehouse view and the `dw_global_kpis` lookup table |
| `sql/02_analysis_queries.sql` | The 8 business questions |
| `sql/03_functions_procedures.sql` | 2 functions, 2 stored procedures and verification calls |
| `results/` | Output from running every script |

## How to run

1. Install MySQL and load the [Sakila sample database](https://dev.mysql.com/doc/sakila/en/)
2. Run the three scripts in `sql/` in order

## Tools

MySQL (views, joins, correlated subqueries, CASE logic, stored procedures, functions)
