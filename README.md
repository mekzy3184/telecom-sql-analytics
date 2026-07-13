# Telecom Network Performance — SQL Analytics

Analytical SQL over six months of daily cell-site KPIs, built to answer the
questions an RF / network-optimisation team actually asks: *where are calls
dropping, which sites are chronically underperforming, how is traffic growing,
and where should we send a crew first?*

The dataset is synthetic but realistically shaped (chronic problem sites, a
multi-day outage, weekly traffic seasonality, and genuine telemetry gaps), so
the queries return findings worth acting on rather than tidy textbook output.

**Stack:** PostgreSQL · star schema · CTEs · window functions
**Scale:** 53 cell sites · 5 regions · 9,540 daily KPI records · Jan–Jun 2025

---

## The data model

A small star schema — two dimensions and one daily fact table.

```mermaid
erDiagram
    regions ||--o{ sites : "located in"
    sites   ||--o{ kpi_daily : "reports"

    regions {
        int  region_id PK
        text region_name
        text province
    }
    sites {
        int  site_id PK
        text site_code
        int  region_id FK
        text technology
        text vendor
        date commissioned_date
    }
    kpi_daily {
        int     kpi_id PK
        int     site_id FK
        date    kpi_date
        numeric drop_call_rate
        numeric call_setup_success_rate
        numeric handover_success_rate
        numeric availability_pct
        numeric avg_throughput_mbps
        numeric traffic_erlangs
        numeric data_volume_gb
    }
```

The KPIs mirror real mobile-network metrics: drop-call rate (DCR), call-setup
success rate (CSSR), handover success rate (HOSR), cell availability, user
throughput, PRB utilisation and traffic in Erlangs.

---

## Quick start

```bash
# PostgreSQL (primary)
createdb telecom
psql telecom -f sql/01_schema.sql      # tables + indexes
psql telecom -f sql/02_seed.sql        # 53 sites, 9,540 KPI rows
psql telecom -f sql/queries/tier3_joins.sql

# Regenerate the data from scratch (reproducible, seeded)
python3 data/generate_data.py
```

`data/network.db` is a SQLite mirror of the same data for quick exploration
without standing up PostgreSQL. (Query files use PostgreSQL date functions.)

---

## What the data revealed

Every figure below comes from a query in `sql/queries/`.

**Four sites breach the drop-call SLA every single day.** Sites MB1007,
MB2019, MB2014 and MB4034 each exceeded the 2% drop-call-rate threshold on
100% of measured days, averaging 2.4–2.6% versus a ~0.85% network norm. These
four are the entire optimisation backlog — *(see `tier4_cte_subqueries.sql` Q4.3).*

**The worst offenders cluster on one vendor/technology.** Three of the four
chronic sites are Huawei 4G-LTE cells, which points an investigation at a
specific RAN configuration rather than at scattered bad luck —
*(`tier3_joins.sql` Q3.2, Q3.4).*

**One outage dominates the reliability picture.** Across the whole period only
9 site-days dropped below 99% availability, but one site fell to **16%** for
several days, with its drop-call rate spiking to 8.2% the same day — a textbook
hardware-failure signature — *(`tier2_aggregation.sql` Q2.4).*

**Traffic is concentrated.** Winnipeg South carries ~32% of all network data on
its own; the two Winnipeg regions together account for over half —
*(`tier4_cte_subqueries.sql` Q4.2).*

**Network data volume is growing ~8% over the window** with a clear weekend
dip, visible once month-over-month deltas are computed per region —
*(`tier5_window_functions.sql` Q5.3).*

---

## Skills demonstrated

The query files are organised as a difficulty ladder; each builds on the last.

| File | Techniques |
|------|-----------|
| `tier1_reading.sql` | `SELECT`, `WHERE`, `ORDER BY`, `LIMIT`, `DISTINCT`, `IS NULL`, `BETWEEN` |
| `tier2_aggregation.sql` | `GROUP BY`, `HAVING`, `COUNT/SUM/AVG/MIN/MAX`, monthly bucketing |
| `tier3_joins.sql` | `INNER` & `LEFT JOIN` across the star schema, multi-table grouping |
| `tier4_cte_subqueries.sql` | scalar subqueries, single & layered CTEs, `OVER ()` for share-of-total |
| `tier5_window_functions.sql` | moving averages, `RANK`/`ROW_NUMBER` with `PARTITION BY`, `LAG` deltas, top-N-per-group |
| `tier6_performance.sql` | `EXPLAIN ANALYZE`, composite indexing, `ANALYZE` statistics |

---

## Repository layout

```
telecom-sql-analytics/
├── README.md
├── sql/
│   ├── 01_schema.sql              # DDL: tables, constraints, indexes
│   ├── 02_seed.sql                # generated INSERTs (PostgreSQL)
│   └── queries/
│       ├── tier1_reading.sql
│       ├── tier2_aggregation.sql
│       ├── tier3_joins.sql
│       ├── tier4_cte_subqueries.sql
│       ├── tier5_window_functions.sql
│       └── tier6_performance.sql
└── data/
    ├── generate_data.py           # reproducible synthetic-data generator
    └── network.db                 # SQLite mirror for quick exploration
```

---

## Notes

The dataset is generated, not real customer data, and is seeded
(`SEED = 9184`) so results are reproducible. The generator deliberately injects
chronic problem sites, an outage window, weekly seasonality and ~1% missing
throughput readings so the analysis has real signal to find. Regional names are
Manitoba-based for flavour and carry no real-world significance.
