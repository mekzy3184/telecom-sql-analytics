-- ============================================================================
-- Telecom Network Performance — schema (PostgreSQL)
-- A small star schema: two dimension tables (regions, sites) and one daily
-- fact table (kpi_daily) holding RF / network KPIs per site per day.
-- ============================================================================

DROP TABLE IF EXISTS kpi_daily CASCADE;
DROP TABLE IF EXISTS sites CASCADE;
DROP TABLE IF EXISTS regions CASCADE;

-- Dimension: geographic region
CREATE TABLE regions (
    region_id   INTEGER PRIMARY KEY,
    region_name TEXT NOT NULL,
    province    TEXT NOT NULL
);

-- Dimension: cell site (the physical network element)
CREATE TABLE sites (
    site_id           INTEGER PRIMARY KEY,
    site_code         TEXT NOT NULL UNIQUE,
    region_id         INTEGER NOT NULL REFERENCES regions(region_id),
    technology        TEXT NOT NULL,          -- 4G-LTE | 5G-NR | 3G-UMTS
    vendor            TEXT NOT NULL,          -- Ericsson | Nokia | Huawei
    commissioned_date DATE NOT NULL,
    latitude          NUMERIC(8,5),
    longitude         NUMERIC(8,5)
);

-- Fact: one row per site per day of network KPIs
CREATE TABLE kpi_daily (
    kpi_id                   INTEGER PRIMARY KEY,
    site_id                  INTEGER NOT NULL REFERENCES sites(site_id),
    kpi_date                 DATE NOT NULL,
    traffic_erlangs          NUMERIC(10,2),   -- voice traffic load
    data_volume_gb           NUMERIC(12,2),   -- daily data carried
    drop_call_rate           NUMERIC(6,3),    -- % of calls dropped (lower is better)
    call_setup_success_rate  NUMERIC(6,3),    -- CSSR %, higher is better
    handover_success_rate    NUMERIC(6,3),    -- HOSR %, higher is better
    availability_pct         NUMERIC(6,3),    -- cell availability %
    avg_throughput_mbps      NUMERIC(8,2),    -- mean user throughput (nullable: telemetry gaps)
    prb_utilization_pct      NUMERIC(6,2),    -- physical resource block utilisation %
    rrc_connected_users      INTEGER,
    UNIQUE (site_id, kpi_date)
);

-- Indexes that the Tier-6 performance queries reference
CREATE INDEX idx_kpi_site_date ON kpi_daily (site_id, kpi_date);
CREATE INDEX idx_kpi_date      ON kpi_daily (kpi_date);
CREATE INDEX idx_sites_region  ON sites (region_id);
