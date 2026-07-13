-- ============================================================================
-- MY EXPLORATIONS
-- Queries I wrote while investigating the network myself, outside the
-- structured tier files. Each one came from a question the previous
-- answer raised.
-- ============================================================================

-- E1  Are the gaps in throughput telemetry random, or concentrated on
--     particular sites? (Data quality check before trusting any average.)
SELECT site_id, COUNT(*) AS missing_days
FROM   kpi_daily
WHERE  avg_throughput_mbps IS NULL
GROUP  BY site_id
ORDER  BY missing_days DESC;

-- E2  Which sites are highly available but carry little traffic (Jan-Feb)?
--     Note: thresholds were chosen AFTER checking the actual distribution,
--     not guessed. An earlier attempt at >= 99.9 returned zero rows because
--     no site's 59-day AVERAGE reaches that, even though single days do.
SELECT site_id,
       ROUND(AVG(availability_pct), 3) AS avg_availability,
       ROUND(SUM(traffic_erlangs), 0)  AS total_traffic
FROM   kpi_daily
WHERE  kpi_date >= '2025-01-01'
  AND  kpi_date <  '2025-03-01'
GROUP  BY site_id
HAVING AVG(availability_pct) >= 99.65
ORDER  BY total_traffic ASC
LIMIT  10;

-- E3  Does heavy traffic degrade availability? (Testing the hypothesis that
--     the quiet sites above were reliable BECAUSE they were quiet.)
--     Result: no. Traffic varies 3x across regions (18.8 -> 58.0 Erlangs)
--     while availability moves only 0.026 points. The hypothesis is wrong;
--     availability is independent of load.
SELECT r.region_name,
       ROUND(AVG(k.availability_pct), 3) AS avg_availability,
       ROUND(AVG(k.traffic_erlangs), 1)  AS avg_daily_traffic
FROM   kpi_daily k
JOIN   sites   s ON s.site_id   = k.site_id
JOIN   regions r ON r.region_id = s.region_id
WHERE  k.kpi_date >= '2025-01-01' AND k.kpi_date < '2025-03-01'
GROUP  BY r.region_name
ORDER  BY avg_daily_traffic ASC;

-- E4  Find real outages. AVG hides incidents (5 bad days averaged against 175
--     good ones disappears), so use MIN and a conditional count instead.
--     This is what actually surfaced sites 14 and 24.
SELECT site_id,
       ROUND(MIN(availability_pct), 2) AS worst_day,
       COUNT(*) FILTER (WHERE availability_pct < 99) AS bad_days
FROM   kpi_daily
GROUP  BY site_id
HAVING MIN(availability_pct) < 99
ORDER  BY worst_day ASC;

-- E5  Drill into site 14's outage window to see the incident day by day.
--     Traffic holds steady while availability collapses -- the cell kept
--     accepting load it could not serve.
SELECT kpi_date, availability_pct, drop_call_rate, traffic_erlangs
FROM   kpi_daily
WHERE  site_id = 14
  AND  availability_pct < 99
ORDER  BY kpi_date;

-- E6  Did site 14 degrade gradually before its May 20 outage, or fail without
--     warning? A 7-day moving average smooths daily noise to expose the trend.
--     ANSWER: no warning. The MA7 never leaves the band 2.21-2.60 across the
--     139 days before the outage, then jumps to 5.71 during it, then snaps
--     straight back. This was a step failure, not a degradation.
SELECT kpi_date,
       drop_call_rate,
       AVG(drop_call_rate) OVER (
           ORDER BY kpi_date
           ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
       ) AS dcr_7day_avg
FROM   kpi_daily
WHERE  site_id = 14
ORDER  BY kpi_date;

-- E7  The same analysis, narrowed to the 26 days around the incident and
--     phase-labelled so the story reads itself. This is the version worth
--     showing someone.
WITH trend AS (
    SELECT kpi_date,
           drop_call_rate,
           availability_pct,
           AVG(drop_call_rate) OVER (
               ORDER BY kpi_date
               ROWS BETWEEN 6 PRECEDING AND CURRENT ROW
           ) AS dcr_7day_avg
    FROM   kpi_daily
    WHERE  site_id = 14
)
SELECT kpi_date,
       ROUND(drop_call_rate, 2)   AS dcr,
       ROUND(dcr_7day_avg, 2)     AS dcr_7day_avg,
       ROUND(availability_pct, 1) AS availability,
       CASE
           WHEN availability_pct < 99 THEN 'OUTAGE'
           WHEN kpi_date BETWEEN '2025-05-06' AND '2025-05-19' THEN 'pre-outage'
           WHEN kpi_date BETWEEN '2025-05-25' AND '2025-05-31' THEN 'recovery'
       END AS phase
FROM   trend
WHERE  kpi_date BETWEEN '2025-05-06' AND '2025-05-31'
ORDER  BY kpi_date;

-- E8  Which sites' worst day was most anomalous RELATIVE TO THEIR OWN normal?
--     Window functions collapse the three-CTE version of this into one pass:
--     ROW_NUMBER picks each site's worst day, and the partitioned AVG carries
--     the site's baseline onto the same row for comparison.
--     Filtering to availability < 99 strips out the ~51 sites whose "worst"
--     day was simply an ordinary day.
WITH ranked AS (
    SELECT site_id, kpi_date, availability_pct, drop_call_rate,
           AVG(drop_call_rate) OVER (PARTITION BY site_id) AS site_avg_dcr,
           ROW_NUMBER() OVER (PARTITION BY site_id
                              ORDER BY availability_pct ASC) AS rn
    FROM   kpi_daily
)
SELECT s.site_code,
       r.kpi_date,
       ROUND(r.availability_pct, 2)              AS worst_availability,
       ROUND(r.site_avg_dcr, 3)                  AS normal_dcr,
       ROUND(r.drop_call_rate, 3)                AS dcr_on_worst_day,
       ROUND(r.drop_call_rate / r.site_avg_dcr, 1) AS times_worse
FROM   ranked r
JOIN   sites s ON s.site_id = r.site_id
WHERE  r.rn = 1
  AND  r.availability_pct < 99
ORDER  BY times_worse DESC;
