# ADR-003: Pre-compute two answer tables and the readmission flags; rebuild them every refresh

- **Status:** Accepted
- **Date:** 2026-12-04
- **Decision owner:** Jonathan Tsekpo

## Context

Target: each of the four questions answered in **under 2 seconds** (median), at the default volume
and at three times it, because Dr Mensah wants to pull the numbers up during a meeting
(measurement_report.md, Target).

Measured medians at x12 (3x default), from results/measurements.md:

| Question | Clinical as-is | Indexes on a copy | Fact table alone | With answer tables |
|---|---|---|---|---|
| Q1 volume | 4,775 ms | 7,316 ms | 6,708 ms | 2.7 ms |
| Q2 pairs | 10,819 ms | 19,006 ms | 3,485 ms | 0.5 ms |
| Q3 readmissions | 2,329 ms | 1,806 ms | 998 ms | 1.3 ms |
| Q4 revenue | 2,812 ms | 6,345 ms | 1,496 ms | 2.9 ms |

## Decision

On every refresh, in the same transaction as the fact table, compute:

- the readmission flags on each encounter: `readmitted_within_30d` (the brief's rule, literally) and
  `strict_index` / `readmitted_strict` (inpatient discharge, known patient, not died or transferred,
  not a planned return, next *inpatient* admission within 30 days, and only discharges at least
  30 days before the end of the data);
- `agg_specialty_month` (specialty x month x visit type: encounters, distinct patients, discharges,
  readmissions under both rules, charge, paid);
- `agg_dx_px_pairs` (diagnosis x procedure: number of encounters having both).

## Alternatives considered

### Alternative A: no pre-computation (fact table and bridges only)

- **How it would work:** the queries in `queries/reporting_fact/` read the fact table directly.
- **Why it is attractive:** fewer tables, nothing extra to keep in step.
- **Why rejected:** measured, it misses the target. At x12, Q1 takes 6.7 s and Q2 3.5 s; even at the
  default volume Q1 takes 3.5 s and Q2 2.6 s. Q3 and Q4 pass, but a layer where two of four answers
  miss the target is not one Dr Mensah can use mid-meeting. The fact table is kept for new questions.

### Alternative B: materialised views

- **How it would work:** each answer table is a `MATERIALIZED VIEW` refreshed nightly.
- **Why it is attractive:** the query that defines each table lives in one place.
- **Why rejected:** a plain `REFRESH MATERIALIZED VIEW` locks readers out for the whole rebuild;
  `CONCURRENTLY` needs a unique index and is slower. Ordinary tables rebuilt inside the refresh
  transaction let readers keep seeing yesterday's numbers until the new ones commit, and the answer
  tables commit together with the fact table, so they can never disagree with it.

### Alternative C: indexes on the clinical data only (no reporting layer)

- **How it would work:** add indexes to the clinical tables and run the four questions there.
- **Why it is attractive:** no new tables, no refresh.
- **Why rejected:** the clinical schema must not be touched. Tested on a copy (schema `idx_test`), it
  also does not work: at x12 all four questions still take 1.8 to 19.0 s, Q1, Q2 and Q4 get *slower*
  than without indexes, and the indexes take 359 MB.

## Consequences

- **What this buys:** every answer in under 3 ms at both volumes, about 970 to 21,600 times faster
  than the clinical schema at x12; and both readmission rates side by side, because the choice of rule
  changes which specialty looks worst (at x4 Oncology is highest under the literal rule at 27.1% and
  lowest under the strict one at 4.5%; Orthopaedics is highest under the strict rule at 6.3%).
- **What this costs:** a nightly rebuild (x4: 64 to 80 s; x12: 4 min 47 s to 6 min 34 s); numbers are
  as fresh as last night's refresh; two more tables to keep in step with the fact table.
- **What it costs the client if I am wrong:** if the answer tables were built wrongly, every report
  would be wrong at once. Guard: refresh_log reconciles encounters and money against the source on
  every run, and the health check (reporting/03_health_check.sql) turns RED if they do not match.
- **What would make me revisit this:** a question the answer tables do not cover becoming a daily
  need (add a table for it), or the nightly rebuild approaching its overnight window.

## What this survives

Distinct patients are stored per month only, because they cannot be added up: a patient seen in
January and February is one patient in the quarter, not two. Quarterly or yearly distinct patients
must come from the fact table (`queries/reporting_fact/q1_specialty_volume.sql` shows how), which is
slower but still correct.
