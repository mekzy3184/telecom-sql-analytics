# Findings — working notes

Rough notes as I explore. Not polished. Anything good here gets promoted into
the README; the rest stays as a record of what I tried.

Format for each entry: what I asked, what I ran, what came back, what it means.

---

## 2025-xx-xx — Telemetry gaps

105 of 9,540 throughput readings are NULL (~1.1%). Checked whether they cluster
on particular sites before trusting any throughput average.

Reminder to self: `COUNT(column)` skips NULLs, `COUNT(*)` doesn't. The gap
between them IS the null count.

---

## 2025-xx-xx — Availability vs traffic

Hypothesis: quiet sites are reliable because they're quiet.
Result: WRONG. Traffic varies 3x across regions, availability moves 0.026 pts.
No relationship.

→ Promoted to README case study.

---

## 2025-xx-xx — Site 14 outage

MIN + COUNT FILTER found what AVG hid. Sites 14 and 24 are the only two that
ever dropped below 99% availability.

Site 14: May 20-24, availability 16-63%, traffic UNCHANGED, DCR peaked 8.2%.
Site 14 is also the worst DCR site overall → likely hardware fault.

→ Promoted to README case study.

---

## Open questions to chase

- [ ] Do the three chronic Huawei 4G sites share anything else (age? region?)
- [ ] Does PRB utilisation predict drop-call rate?
- [ ] Is the weekend traffic dip uniform across regions, or stronger in
      commercial areas?
- [ ] Any correlation between commissioned_date and performance? (older kit?)

---

## Site 14 — was the outage predictable? (window functions)

7-day moving average of DCR across all 180 days.

NO. Zero precursor signal. MA7 sits in 2.21-2.60 for the entire 139 days before
the outage. May 19 (day before) = 2.59, totally normal. Then May 20 it breaks.
Recovery is equally sharp — May 25 raw DCR back to 2.16.

=> Step failure, not degradation. Hardware/transport fault, not RF drift.
=> Trend monitoring would NOT have caught this. There was no trend.
=> Real question for ops: why 5 days to fix, not why didn't we predict it.

Also noticed: MA7 LAGS the recovery (still reads 5.64 on May 25 when raw is
already 2.16) because the outage days are still inside the trailing window.
Matters if you ever alert on a smoothed metric.

## Site 24 vs site 14 — relative severity

times_worse = dcr_on_worst_day / site's own avg dcr

Site 24: 4.7x its own baseline
Site 14: 3.2x its own baseline

Site 24's failure was actually the bigger anomaly. Site 14 only looks worse in
absolute terms because it was ALREADY bad. Chronic vs acute.

→ Both promoted to README.
