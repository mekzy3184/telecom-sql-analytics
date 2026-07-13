-- ============================================================================
-- TIER 6 — Performance & query shape (EXPLAIN ANALYZE, indexing)
-- Goal: be able to say "I added an index and cut the query from Xs to Yms."
-- These are PostgreSQL-specific. Run each EXPLAIN, read the plan, then act.
-- ============================================================================

-- Q6.1  Inspect the plan for a single-site date-range scan.
--       With idx_kpi_site_date in place you should see an Index Scan, not a
--       Seq Scan. Drop the index and re-run to feel the difference.
EXPLAIN ANALYZE
SELECT kpi_date, drop_call_rate, avg_throughput_mbps
FROM   kpi_daily
WHERE  site_id = 7
  AND  kpi_date BETWEEN '2025-03-01' AND '2025-03-31';

-- Demonstration: how the planner changes without the index.
-- DROP INDEX idx_kpi_site_date;
-- EXPLAIN ANALYZE  <re-run Q6.1>            -- now a Seq Scan over all rows
-- CREATE INDEX idx_kpi_site_date ON kpi_daily (site_id, kpi_date);  -- restore

-- Q6.2  Plan for the regional aggregation (joins + GROUP BY).
--       Watch for the join strategy (hash vs nested loop) and where time goes.
EXPLAIN ANALYZE
SELECT r.region_name, AVG(k.drop_call_rate)
FROM   kpi_daily k
JOIN   sites   s ON s.site_id   = k.site_id
JOIN   regions r ON r.region_id = s.region_id
GROUP  BY r.region_name;

-- Q6.3  Keep table statistics fresh so the planner makes good choices.
--       Run after bulk loads; cheap insurance for accurate plans.
ANALYZE kpi_daily;
ANALYZE sites;
