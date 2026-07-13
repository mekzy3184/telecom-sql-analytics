-- ============================================================================
-- TIER 5 — Window functions (OVER / PARTITION BY, RANK, LAG, moving averages)
-- Goal: the single biggest differentiator on a data-analyst resume.
-- ============================================================================

-- Q5.1  7-day moving average of drop-call rate for one site.
--       Smooths daily noise to reveal the real trend. Frame = trailing 7 rows.
SELECT kpi_date,
       drop_call_rate,
       ROUND(AVG(drop_call_rate) OVER (
           ORDER BY kpi_date
           ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 3) AS dcr_7day_avg
FROM   kpi_daily
WHERE  site_id = 7
ORDER  BY kpi_date;

-- Q5.2  Rank sites within each region by total traffic.
--       PARTITION BY restarts the ranking per region; pick the regional leaders.
WITH site_traffic AS (
    SELECT s.region_id, s.site_code, SUM(k.traffic_erlangs) AS total_traffic
    FROM   kpi_daily k
    JOIN   sites s ON s.site_id = k.site_id
    GROUP  BY s.region_id, s.site_code
)
SELECT region_id,
       site_code,
       ROUND(total_traffic, 0) AS total_traffic,
       RANK() OVER (PARTITION BY region_id ORDER BY total_traffic DESC) AS rank_in_region
FROM   site_traffic
ORDER  BY region_id, rank_in_region;

-- Q5.3  Month-over-month data-volume growth per region (LAG).
--       LAG pulls the previous month's value onto the current row to diff it.
WITH monthly AS (
    SELECT r.region_name,
           DATE_TRUNC('month', k.kpi_date)::date AS month,
           SUM(k.data_volume_gb)                 AS gb
    FROM   kpi_daily k
    JOIN   sites   s ON s.site_id   = k.site_id
    JOIN   regions r ON r.region_id = s.region_id
    GROUP  BY r.region_name, DATE_TRUNC('month', k.kpi_date)
)
SELECT region_name,
       month,
       ROUND(gb, 0) AS gb,
       ROUND(gb - LAG(gb) OVER (PARTITION BY region_name ORDER BY month), 0) AS mom_change_gb,
       ROUND(100.0 * (gb - LAG(gb) OVER (PARTITION BY region_name ORDER BY month))
             / NULLIF(LAG(gb) OVER (PARTITION BY region_name ORDER BY month), 0), 1) AS mom_pct
FROM   monthly
ORDER  BY region_name, month;

-- Q5.4  The 3 worst drop-call days for each site (ROW_NUMBER + filter).
--       Classic "top-N per group": number rows per partition, then keep 1..3.
WITH ranked AS (
    SELECT site_id, kpi_date, drop_call_rate,
           ROW_NUMBER() OVER (PARTITION BY site_id ORDER BY drop_call_rate DESC) AS rn
    FROM   kpi_daily
)
SELECT site_id, kpi_date, drop_call_rate
FROM   ranked
WHERE  rn <= 3
ORDER  BY site_id, drop_call_rate DESC;
