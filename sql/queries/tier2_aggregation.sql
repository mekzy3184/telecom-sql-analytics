-- ============================================================================
-- TIER 2 — Aggregating (GROUP BY, HAVING, COUNT/SUM/AVG/MIN/MAX)
-- Goal: think in groupings — the heart of analytics work.
-- ============================================================================

-- Q2.1  What is total data carried per calendar month across the network?
--       Capacity-planning trend line.
SELECT DATE_TRUNC('month', kpi_date)::date AS month,
       ROUND(SUM(data_volume_gb), 0)        AS total_gb
FROM   kpi_daily
GROUP  BY DATE_TRUNC('month', kpi_date)
ORDER  BY month;

-- Q2.2  Which 10 sites have the worst average drop-call rate over the period?
--       The optimisation team's priority list.
SELECT site_id,
       COUNT(*)                       AS days_measured,
       ROUND(AVG(drop_call_rate), 3)  AS avg_dcr,
       ROUND(MAX(drop_call_rate), 3)  AS worst_day_dcr
FROM   kpi_daily
GROUP  BY site_id
ORDER  BY avg_dcr DESC
LIMIT  10;

-- Q2.3  Which sites average a drop-call rate above the 2% SLA?  (HAVING)
--       HAVING filters on the aggregate, not the row.
SELECT site_id,
       ROUND(AVG(drop_call_rate), 3) AS avg_dcr
FROM   kpi_daily
GROUP  BY site_id
HAVING AVG(drop_call_rate) > 2.0
ORDER  BY avg_dcr DESC;

-- Q2.4  How many site-days fell below 99% availability, and how low did it get?
--       Reliability summary for a monthly ops review.
SELECT COUNT(*)                      AS days_below_99,
       ROUND(MIN(availability_pct),2) AS lowest_availability
FROM   kpi_daily
WHERE  availability_pct < 99.0;



 sites with 100% availability with low carried traffic for jan and feb 2025

SELECT kpi_date, availability_pct, drop_call_rate, traffic_erlangs
FROM   kpi_daily
WHERE  site_id = 14
  AND  availability_pct < 99
ORDER  BY kpi_date;