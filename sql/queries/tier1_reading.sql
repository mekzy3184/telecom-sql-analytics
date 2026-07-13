-- ============================================================================
-- TIER 1 — Reading data (SELECT, WHERE, ORDER BY, LIMIT, DISTINCT, operators)
-- Goal: pull and filter a single table fluently.
-- ============================================================================

-- Q1.1  Which 5G sites do we operate, newest first?
--       Business question: "Show me our 5G footprint and when each went live."
SELECT site_code, region_id, vendor, commissioned_date
FROM   sites
WHERE  technology = '5G-NR'
ORDER  BY commissioned_date DESC;

-- Q1.2  Which distinct vendor/technology combinations are deployed?
--       Useful for a vendor-consolidation conversation.
SELECT DISTINCT vendor, technology
FROM   sites
ORDER  BY vendor, technology;

-- Q1.3  Which site-days breached our 2% drop-call-rate SLA in January 2025?
--       Operations wants a worklist of the worst breaches.
SELECT site_id, kpi_date, drop_call_rate
FROM   kpi_daily
WHERE  drop_call_rate > 2.0
  AND  kpi_date BETWEEN '2025-01-01' AND '2025-01-31'
ORDER  BY drop_call_rate DESC
LIMIT  20;

-- Q1.4  Which readings are missing a throughput value (telemetry gaps)?
--       Data-quality check before any throughput analysis.
SELECT site_id, kpi_date
FROM   kpi_daily
WHERE  avg_throughput_mbps IS NULL
ORDER  BY kpi_date;
