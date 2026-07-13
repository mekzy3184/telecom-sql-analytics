-- ============================================================================
-- TIER 3 — Combining tables (INNER / LEFT joins, multi-table grouping)
-- Goal: joins reflexive enough to answer questions that span the schema.
-- ============================================================================

-- Q3.1  Average drop-call rate and total data volume per region.
--       The headline regional scorecard — needs kpi_daily + sites + regions.
SELECT r.region_name,
       ROUND(AVG(k.drop_call_rate), 3) AS avg_dcr,
       ROUND(SUM(k.data_volume_gb), 0) AS total_gb
FROM   kpi_daily k
JOIN   sites   s ON s.site_id   = k.site_id
JOIN   regions r ON r.region_id = s.region_id
GROUP  BY r.region_name
ORDER  BY avg_dcr DESC;

-- Q3.2  How does performance differ by technology and vendor?
--       Helps answer "is one vendor's 5G underperforming?"
SELECT s.technology,
       s.vendor,
       COUNT(DISTINCT s.site_id)        AS sites,
       ROUND(AVG(k.drop_call_rate), 3)  AS avg_dcr,
       ROUND(AVG(k.avg_throughput_mbps), 1) AS avg_throughput
FROM   kpi_daily k
JOIN   sites s ON s.site_id = k.site_id
GROUP  BY s.technology, s.vendor
ORDER  BY s.technology, avg_dcr DESC;

-- Q3.3  How many sites does each region have?  (LEFT JOIN keeps empty regions)
--       LEFT JOIN guarantees every region appears even with zero sites.
SELECT r.region_name,
       COUNT(s.site_id) AS site_count
FROM   regions r
LEFT   JOIN sites s ON s.region_id = r.region_id
GROUP  BY r.region_name
ORDER  BY site_count DESC;

-- Q3.4  Name the 10 worst sites by drop-call rate, with their region and vendor.
--       Same as Tier 2's list, now human-readable for a stakeholder.
SELECT s.site_code,
       r.region_name,
       s.technology,
       s.vendor,
       ROUND(AVG(k.drop_call_rate), 3) AS avg_dcr
FROM   kpi_daily k
JOIN   sites   s ON s.site_id   = k.site_id
JOIN   regions r ON r.region_id = s.region_id
GROUP  BY s.site_code, r.region_name, s.technology, s.vendor
ORDER  BY avg_dcr DESC
LIMIT  10;
