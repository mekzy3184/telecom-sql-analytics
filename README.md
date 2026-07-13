# Telecom Network Performance — SQL Analytics

I spent 11 years as a Senior RF Optimization Engineer at 9mobile in Lagos,
where drop-call rate, CSSR, handover success and cell availability were the
numbers I lived in every day. This project takes that domain and rebuilds it in
SQL — six months of daily cell-site KPIs, and the queries an optimisation team
actually runs against them: *where are calls dropping, which sites are
chronically underperforming, how is traffic growing, and where do we send a
crew first?*

The dataset is synthetic but deliberately shaped the way real network data
behaves — chronic problem sites, a multi-day outage, weekly traffic
seasonality, and genuine telemetry gaps. That matters, because clean textbook
data never teaches you the thing that actually matters: that averages hide
incidents, and that a filter almost everything passes isn't a filter at all.
Both of those lessons are documented in the case study below.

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

## Case study: finding an outage that averages had hidden

This is the investigation I'm most pleased with, because the first three
queries were all *wrong* in instructive ways. Queries in
`sql/queries/my_explorations.sql`.

**The question:** which sites are highly available but carry little traffic?

**Attempt 1 failed — zero rows.** I filtered on
`HAVING AVG(availability_pct) >= 99.9`. Nothing matched. The reason is worth
stating plainly: daily availability reaches 99.99, but no site's *59-day
average* gets near 99.9, because averaging pulls hard toward the middle. An
aggregate is never as extreme as the values that produced it. Checking the
actual distribution first (`MIN`/`AVG`/`MAX`) showed the best site averaged
99.716, so I set the threshold where the data could actually reach it.

**Attempt 2 produced a misleading answer.** The results were dominated by
rural, low-traffic sites, which suggested they might be reliable *because*
nobody was using them. I tested that hypothesis by comparing traffic and
availability per region — and it was **wrong**. Traffic varies 3× across
regions (18.8 → 58.0 Erlangs) while availability moves just 0.026 points.
Availability is independent of load.

That mattered, because it meant my availability filter was doing no real work:
nearly every site passed it. I was presenting "low-traffic sites" dressed up as
"reliable low-traffic sites." A filter almost everything passes is decoration,
not analysis.

**Attempt 3 found the real story.** If availability is flat on average, then
averages are the wrong tool entirely — a site that runs at 99.9% for 175 days
and collapses for 5 still *averages* fine. Switching from `AVG` to `MIN` plus a
conditional count surfaced exactly two sites in the whole network:

| Site | Worst day | Days below 99% | DCR vs its own baseline |
|------|-----------|----------------|-------------------------|
| 14 | 16.16% | 5 | 3.2× worse |
| 24 | 18.47% | 4 | **4.7× worse** |

Measured against each site's *own* normal behaviour, site 24's failure was the
more dramatic anomaly — its drop-call rate went 4.7× its baseline, versus 3.2×
for site 14. Site 14 is worse in absolute terms only because it was already
broken. That distinction matters operationally: **site 14 is chronic, site 24 is
acute** — two different failure modes needing two different responses.

**Site 14, drilled down to the day (May 20–24, 2025):** availability oscillated
between 16% and 63% while **traffic held at normal levels throughout**. The cell
never stopped attracting load it could no longer serve, and its drop-call rate
peaked at 8.2% — roughly 3× its own already-elevated baseline.

That flat traffic line is the key detail. A cell that fails cleanly lets
neighbouring cells absorb its users. A cell that *flaps* keeps accepting calls
and dropping them, which is the worse outcome for subscribers.

**Recommendation:** Site 14 is the network's priority intervention — it is both a
chronic SLA breacher (2.5% average DCR, worst in the network) *and* the site
that suffered the worst outage, which points at a hardware fault rather than a
configuration issue. Site 24's outage is isolated, with normal performance
otherwise. During future degradation, locking a flapping cell would let
neighbouring sites take over cleanly.

---

## Follow-up: was the outage predictable?

The obvious next question — and the one an ops manager actually asks — is
whether site 14 was *deteriorating* before May 20. If it was, monitoring should
have caught it. A 7-day moving average over the drop-call rate answers this;
smoothing strips out daily noise so any underlying trend becomes visible.

**It wasn't predictable. There was no precursor signal at all.**

| Phase | 7-day avg DCR |
|-------|---------------|
| 139 days before the outage | 2.21 – 2.60 (never leaves this band) |
| May 19 — day before failure | 2.59 — squarely normal |
| Outage peak (May 24) | 5.71 (raw DCR 8.22) |
| May 25 — day after | raw DCR back to 2.16 |

Flat, then a cliff, then a clean recovery. This is a **step failure, not a
degradation** — the signature of a hardware or transport fault rather than
gradual RF drift, antenna misalignment, or growing interference.

That inverts the recommendation. No trend-based monitoring would have prevented
this, because there was no trend to detect. The lever is not prediction, it's
**response time**: the cell sat at 16% availability for five days and then
recovered the moment it was addressed. The question worth asking the ops team is
not *"why didn't we see it coming"* but *"why did it take five days."*

*(Queries E6–E8 in `my_explorations.sql`. Note also that the moving average
**lags** the recovery — it still reads 5.64 on May 25 when the raw value is
already normal, because the outage days remain inside its trailing window. Worth
knowing before building alerting on a smoothed metric.)*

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
| `my_explorations.sql` | my own investigation — distribution checks before thresholds, hypothesis testing, `COUNT(*) FILTER`, `MIN` vs `AVG` for incident detection |

---

## Repository layout

```
telecom-sql-analytics/
├── README.md
├── findings.md                    # working notes from my own exploration
├── sql/
│   ├── 01_schema.sql              # DDL: tables, constraints, indexes
│   ├── 02_seed.sql                # generated INSERTs (PostgreSQL)
│   └── queries/
│       ├── tier1_reading.sql
│       ├── tier2_aggregation.sql
│       ├── tier3_joins.sql
│       ├── tier4_cte_subqueries.sql
│       ├── tier5_window_functions.sql
│       ├── tier6_performance.sql
│       └── my_explorations.sql    # the queries behind the case study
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
