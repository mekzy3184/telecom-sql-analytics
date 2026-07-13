"""
Generate a realistic, reproducible synthetic telecom network performance dataset.

Produces:
  - sql/02_seed.sql   PostgreSQL INSERT statements (regions, sites, kpi_daily)
  - data/network.db   SQLite copy (used only to validate queries locally)

The data is deliberately shaped to contain real analytical signal:
  - a handful of chronically under-performing "problem" sites
  - traffic that grows over the 6-month window with weekly seasonality
  - two sites with a multi-day outage (availability drop)
  - a small number of NULL throughput readings (real telemetry is never complete)

Run:  python3 data/generate_data.py
"""

import random
import sqlite3
import datetime as dt
from pathlib import Path

SEED = 9184  # reproducible
random.seed(SEED)

ROOT = Path(__file__).resolve().parent.parent
SQL_DIR = ROOT / "sql"
DATA_DIR = ROOT / "data"

START_DATE = dt.date(2025, 1, 1)
DAYS = 180  # ~6 months of daily KPIs

# ----------------------------------------------------------------------------
# Dimensions
# ----------------------------------------------------------------------------
REGIONS = [
    (1, "Winnipeg Central", "Manitoba"),
    (2, "Winnipeg South",   "Manitoba"),
    (3, "Brandon",          "Manitoba"),
    (4, "Portage",          "Manitoba"),
    (5, "Thompson",         "Manitoba"),
]

VENDORS = ["Ericsson", "Nokia", "Huawei"]
TECHS = ["4G-LTE", "5G-NR", "3G-UMTS"]
# urban regions skew denser / higher traffic
REGION_DENSITY = {1: 1.35, 2: 1.15, 3: 0.85, 4: 0.65, 5: 0.50}

sites = []
site_id = 0
for region_id, _, _ in REGIONS:
    n = random.randint(9, 12)  # sites per region
    for _ in range(n):
        site_id += 1
        # tech mix: mostly 4G/5G, a few legacy 3G
        tech = random.choices(TECHS, weights=[0.55, 0.30, 0.15])[0]
        vendor = random.choice(VENDORS)
        commissioned = START_DATE - dt.timedelta(days=random.randint(120, 1500))
        lat = round(49.0 + random.uniform(-0.5, 6.0), 5)
        lon = round(-97.1 + random.uniform(-3.0, 1.0), 5)
        site_code = f"MB{region_id}{site_id:03d}"
        sites.append({
            "site_id": site_id,
            "site_code": site_code,
            "region_id": region_id,
            "technology": tech,
            "vendor": vendor,
            "commissioned_date": commissioned,
            "latitude": lat,
            "longitude": lon,
        })

NUM_SITES = len(sites)

# Designate a few chronic problem sites and two outage sites for real signal
problem_sites = set(random.sample([s["site_id"] for s in sites], 4))
outage_sites = random.sample([s["site_id"] for s in sites], 2)
outage_windows = {}
for sid in outage_sites:
    start = START_DATE + dt.timedelta(days=random.randint(40, 140))
    outage_windows[sid] = (start, start + dt.timedelta(days=random.randint(2, 4)))

# ----------------------------------------------------------------------------
# Fact: daily KPIs
# ----------------------------------------------------------------------------
def clamp(v, lo, hi):
    return max(lo, min(hi, v))

kpi_rows = []
kpi_id = 0
for s in sites:
    sid = s["site_id"]
    density = REGION_DENSITY[s["region_id"]]
    base_traffic = random.uniform(20, 60) * density
    is_problem = sid in problem_sites
    # baseline quality; problem sites are worse
    base_dcr = random.uniform(0.4, 0.9) + (1.8 if is_problem else 0.0)   # drop call rate %
    base_cssr = random.uniform(98.2, 99.6) - (2.5 if is_problem else 0.0)  # call setup success %
    base_ho = random.uniform(97.0, 99.5) - (3.0 if is_problem else 0.0)    # handover success %
    tech = s["technology"]
    tput_ceiling = {"5G-NR": 320, "4G-LTE": 90, "3G-UMTS": 12}[tech]

    for d in range(DAYS):
        kpi_id += 1
        cur = START_DATE + dt.timedelta(days=d)
        dow = cur.weekday()  # 0=Mon
        # weekly seasonality: lower weekend traffic; slow upward trend over time
        season = 0.82 if dow >= 5 else 1.0
        trend = 1.0 + (d / DAYS) * 0.18
        traffic = base_traffic * season * trend * random.uniform(0.9, 1.1)
        data_vol = traffic * random.uniform(1.5, 3.2) * (3.0 if tech == "5G-NR" else 1.0)

        dcr = clamp(base_dcr + random.uniform(-0.25, 0.35), 0.05, 9.0)
        cssr = clamp(base_cssr + random.uniform(-0.6, 0.4), 90.0, 99.99)
        ho = clamp(base_ho + random.uniform(-0.8, 0.5), 88.0, 99.99)
        availability = clamp(random.uniform(99.3, 99.99), 95.0, 100.0)
        prb_util = clamp(traffic / (base_traffic * 2.2) * 100 * random.uniform(0.8, 1.15), 3, 99)
        users = int(traffic * random.uniform(6, 11))
        tput = round(tput_ceiling * random.uniform(0.45, 0.95) * (1 - prb_util / 250), 2)

        # inject an outage window
        if sid in outage_windows:
            o_start, o_end = outage_windows[sid]
            if o_start <= cur <= o_end:
                availability = round(random.uniform(12.0, 68.0), 2)
                dcr = clamp(dcr + random.uniform(3, 6), 0, 30)
                traffic *= 0.3

        # real telemetry has gaps: ~1.2% NULL throughput
        tput_val = "NULL" if random.random() < 0.012 else f"{tput}"

        kpi_rows.append({
            "kpi_id": kpi_id,
            "site_id": sid,
            "kpi_date": cur.isoformat(),
            "traffic_erlangs": round(traffic, 2),
            "data_volume_gb": round(data_vol, 2),
            "drop_call_rate": round(dcr, 3),
            "call_setup_success_rate": round(cssr, 3),
            "handover_success_rate": round(ho, 3),
            "availability_pct": round(availability, 2),
            "avg_throughput_mbps": tput_val,
            "prb_utilization_pct": round(prb_util, 2),
            "rrc_connected_users": users,
        })

print(f"Sites: {NUM_SITES} | KPI rows: {len(kpi_rows)} | "
      f"problem sites: {sorted(problem_sites)} | outage sites: {outage_sites}")

# ----------------------------------------------------------------------------
# Emit PostgreSQL seed file
# ----------------------------------------------------------------------------
def sql_str(v):
    return "'" + str(v).replace("'", "''") + "'"

lines = ["-- Auto-generated seed data (PostgreSQL). Do not edit by hand.",
         "-- Regenerate with: python3 data/generate_data.py", "",
         "BEGIN;", "TRUNCATE kpi_daily, sites, regions RESTART IDENTITY CASCADE;", ""]

lines.append("INSERT INTO regions (region_id, region_name, province) VALUES")
vals = [f"  ({r[0]}, {sql_str(r[1])}, {sql_str(r[2])})" for r in REGIONS]
lines.append(",\n".join(vals) + ";\n")

lines.append("INSERT INTO sites (site_id, site_code, region_id, technology, vendor, "
             "commissioned_date, latitude, longitude) VALUES")
vals = []
for s in sites:
    vals.append(f"  ({s['site_id']}, {sql_str(s['site_code'])}, {s['region_id']}, "
                f"{sql_str(s['technology'])}, {sql_str(s['vendor'])}, "
                f"{sql_str(s['commissioned_date'].isoformat())}, {s['latitude']}, {s['longitude']})")
lines.append(",\n".join(vals) + ";\n")

# chunk the big fact insert for readability/performance
lines.append("-- daily KPI fact table")
CHUNK = 500
cols = ("kpi_id, site_id, kpi_date, traffic_erlangs, data_volume_gb, drop_call_rate, "
        "call_setup_success_rate, handover_success_rate, availability_pct, "
        "avg_throughput_mbps, prb_utilization_pct, rrc_connected_users")
for i in range(0, len(kpi_rows), CHUNK):
    chunk = kpi_rows[i:i + CHUNK]
    lines.append(f"INSERT INTO kpi_daily ({cols}) VALUES")
    vals = []
    for r in chunk:
        vals.append(
            f"  ({r['kpi_id']}, {r['site_id']}, {sql_str(r['kpi_date'])}, "
            f"{r['traffic_erlangs']}, {r['data_volume_gb']}, {r['drop_call_rate']}, "
            f"{r['call_setup_success_rate']}, {r['handover_success_rate']}, "
            f"{r['availability_pct']}, {r['avg_throughput_mbps']}, "
            f"{r['prb_utilization_pct']}, {r['rrc_connected_users']})")
    lines.append(",\n".join(vals) + ";\n")

lines.append("COMMIT;")
(SQL_DIR / "02_seed.sql").write_text("\n".join(lines))
print("Wrote sql/02_seed.sql")

# ----------------------------------------------------------------------------
# Build a SQLite copy for local query validation
# ----------------------------------------------------------------------------
db = DATA_DIR / "network.db"
if db.exists():
    db.unlink()
con = sqlite3.connect(db)
cur = con.cursor()
cur.executescript("""
CREATE TABLE regions (region_id INTEGER PRIMARY KEY, region_name TEXT, province TEXT);
CREATE TABLE sites (site_id INTEGER PRIMARY KEY, site_code TEXT, region_id INTEGER,
  technology TEXT, vendor TEXT, commissioned_date TEXT, latitude REAL, longitude REAL);
CREATE TABLE kpi_daily (kpi_id INTEGER PRIMARY KEY, site_id INTEGER, kpi_date TEXT,
  traffic_erlangs REAL, data_volume_gb REAL, drop_call_rate REAL,
  call_setup_success_rate REAL, handover_success_rate REAL, availability_pct REAL,
  avg_throughput_mbps REAL, prb_utilization_pct REAL, rrc_connected_users INTEGER);
""")
cur.executemany("INSERT INTO regions VALUES (?,?,?)", REGIONS)
cur.executemany("INSERT INTO sites VALUES (?,?,?,?,?,?,?,?)",
                [(s["site_id"], s["site_code"], s["region_id"], s["technology"],
                  s["vendor"], s["commissioned_date"].isoformat(), s["latitude"],
                  s["longitude"]) for s in sites])
cur.executemany(
    "INSERT INTO kpi_daily VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
    [(r["kpi_id"], r["site_id"], r["kpi_date"], r["traffic_erlangs"],
      r["data_volume_gb"], r["drop_call_rate"], r["call_setup_success_rate"],
      r["handover_success_rate"], r["availability_pct"],
      (None if r["avg_throughput_mbps"] == "NULL" else float(r["avg_throughput_mbps"])),
      r["prb_utilization_pct"], r["rrc_connected_users"]) for r in kpi_rows])
con.commit()
con.close()
print(f"Wrote data/network.db ({db.stat().st_size // 1024} KB)")
