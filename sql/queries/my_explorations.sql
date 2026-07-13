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
