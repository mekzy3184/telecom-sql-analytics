-- ============================================================================
-- TIER 4 — Subqueries & CTEs (WITH)
-- Goal: express multi-step logic readably. CTEs keep complex queries legible.
-- ============================================================================

-- Q4.1  Which sites perform worse than the network-wide average drop-call rate?
--       Scalar subquery computes the benchmark once.
SELECT site_id,
       ROUND(AVG(drop_call_rate), 3) AS avg_dcr
FROM   kpi_daily
GROUP  BY site_id
HAVING AVG(drop_call_rate) > (SELECT AVG(drop_call_rate) FROM kpi_daily)
ORDER  BY avg_dcr DESC;

-- Q4.2  For each region, what share of the network's total data did it carry?
--       CTE builds regional totals, then compares each to the grand total.
WITH regional AS (
    SELECT r.region_name,
           SUM(k.data_volume_gb) AS region_gb
    FROM   kpi_daily k
    JOIN   sites   s ON s.site_id   = k.site_id
    JOIN   regions r ON r.region_id = s.region_id
    GROUP  BY r.region_name
)
SELECT region_name,
       ROUND(region_gb, 0)                                  AS region_gb,
       ROUND(100.0 * region_gb / SUM(region_gb) OVER (), 1) AS pct_of_network
FROM   regional
ORDER  BY region_gb DESC;

-- Q4.3  Flag the chronic problem sites: SLA-breaching on the majority of days.
--       Layered CTEs: per-site daily breach flag -> breach rate -> filter.
WITH daily_flags AS (
    SELECT site_id,
           CASE WHEN drop_call_rate > 2.0 THEN 1 ELSE 0 END AS breached
    FROM   kpi_daily
),
breach_rate AS (
    SELECT site_id,
           ROUND(100.0 * SUM(breached) / COUNT(*), 1) AS pct_days_breached
    FROM   daily_flags
    GROUP  BY site_id
)
SELECT b.site_id, s.site_code, b.pct_days_breached
FROM   breach_rate b
JOIN   sites s ON s.site_id = b.site_id
WHERE  b.pct_days_breached > 50
ORDER  BY b.pct_days_breached DESC;
