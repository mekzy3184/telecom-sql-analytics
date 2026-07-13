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
