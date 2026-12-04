# Query latency report - the four questions
 
## Target
 
**Each of the four questions answers in under 2 seconds (median of warm runs) at the default volume
(x4) and at three times it (x12).**
 
Why 2 seconds: Dr Mensah needs to pull these numbers up during a leadership meeting. A wait longer
than a short pause interrupts the discussion; 2 seconds is a pause nobody notices, and it is the budget
the programme uses in its own worked example. The target was set from that need before comparing
designs; the designs were then measured against it.
 
## Method
 
- **Hardware / container spec:** Docker, postgres:16.15, 1 CPU, 1 GB memory, `shared_buffers=128MB`,
  all other settings default (see docker-compose.yml). Host: a Windows laptop running Docker Desktop.
- **Data sizes:**
 
  | Size | Encounters | Diagnoses | Procedures | Bills | Patients | Load time |
  |---|---|---|---|---|---|---|
  | x4 (default) | 554,752 | 1,022,448 | 505,508 | 546,448 | 162,080 | ~21 s |
  | x12 (3x default) | 1,664,256 | 3,067,344 | 1,516,524 | 1,639,344 | 486,240 | ~61 s |
 
  Default factor 4 was chosen so the scaled data matches the brief's "about half a million encounters"
  (the shipped sample has 138,688). Three times the default is factor 12, roughly six years of 20%
  annual growth. The bundled `scale_up.py` was not provided, so a stand-in was written: it makes N
  copies of whole patients with their encounters, diagnoses, procedures and bills, shifting ids so every
  relationship (and every broken one) is preserved. This keeps the same structure and the same kinds of
  problems at every size and holds rates constant, so differences between sizes reflect volume alone.
  Scaled data were used only for this test; in operation the refresh reads the live clinical data.
- **What was timed:** each query's full statement, from submission to the last row, as reported by
  psql's `\timing` (server round trip), with the output discarded (`\o /dev/null`) so printing does not
  count. Queries were not wrapped in `count(*)` and no `LIMIT` was added (Q2's top-25 is part of the
  report itself).
- **Runs:** for each query, the database container was restarted, the query was run once (cold), then
  five times in one session (warm). Reported: median, p95 and worst of the five warm runs, plus the cold
  run. With five runs, p95 equals the worst run. One `EXPLAIN (ANALYZE, BUFFERS)` plan per query is
  saved in `results/plans/`.
- **Four designs compared, same four questions:**
  1. *Before:* the clinical schema as it is (`queries/source/`).
  2. *Indexes only:* an indexed copy of the clinical tables in schema `idx_test` (`queries/indexes_only/`;
     built by `reporting/04_indexes_only_test.sql`). The clinical schema itself was not altered.
  3. *Fact table only:* the reporting layer's one-row-per-encounter table without the pre-computed
     answer tables (`queries/reporting_fact/`).
  4. *After:* the reporting layer as delivered, reading the pre-computed answer tables (`queries/reporting/`).
- **How to reproduce:**
  `python tools/measure.py --db healthtech_x4 --label "x4 (default)" "queries/<set>/*.sql"` and the same
  with `--db healthtech_x12 --label "x12 (3x)"`. Raw numbers: `results/measurements.csv`.
 
## Results
 
The reporting layer as delivered (pre-computed answers), milliseconds:
 
| Scenario | Runs | Median | p95 | Worst | Cold | Target met? |
|---|---|---|---|---|---|---|
| Q1 specialty volume, x4 | 5 | 2.5 | 8.2 | 8.2 | 4.5 | Yes |
| Q1 specialty volume, x12 | 5 | 2.7 | 3.6 | 3.6 | 8.7 | Yes |
| Q2 diagnosis-procedure pairs, x4 | 5 | 0.3 | 1.7 | 1.7 | 4.2 | Yes |
| Q2 diagnosis-procedure pairs, x12 | 5 | 0.5 | 1.5 | 1.5 | 2.0 | Yes |
| Q3 readmissions (both definitions), x4 | 5 | 1.3 | 18.3 | 18.3 | 4.6 | Yes |
| Q3 readmissions (both definitions), x12 | 5 | 1.3 | 3.3 | 3.3 | 3.2 | Yes |
| Q4 revenue, x4 | 5 | 2.8 | 4.7 | 4.7 | 5.0 | Yes |
| Q4 revenue, x12 | 5 | 2.9 | 3.7 | 3.7 | 3.4 | Yes |
 
Every question answers in under 3 ms (median) at both sizes, and under 20 ms in the worst run: about
100 times inside the 2-second target. Times do not grow with volume, because the answers are computed
during the nightly refresh, not when the question is asked.
 
**The cost of that speed is moved to the refresh:**
 
| Refresh (full rebuild, one transaction) | Run 1 | Run 2 (must match run 1) | Result |
|---|---|---|---|
| x4 | 1 min 04 s | 1 min 20 s | Identical totals; money reconciles exactly; health check GREEN |
| x12 | 4 min 47 s | 6 min 34 s | Identical totals; money reconciles exactly; health check GREEN |
 
Even at three times the default volume, the nightly refresh takes under 7 minutes, well inside an
overnight window. Evidence: `results/refresh_runs.txt`.
 
## Before / after
 
Median of five warm runs, milliseconds. Target: under 2,000 ms.
 
| Query / stage | Before (clinical as-is) | Indexes only (copy) | Fact table only | After (reporting layer) | Change, before to after |
|---|---|---|---|---|---|
| Q1 at x4 | 1,565 | 1,550 | 3,494 ✗ | 2.5 | ~630x faster |
| Q2 at x4 | 2,977 ✗ | 2,425 ✗ | 2,600 ✗ | 0.3 | ~9,900x faster |
| Q3 at x4 | 702 | 473 | 505 | 1.3 | ~540x faster |
| Q4 at x4 | 1,162 | 1,947 | 717 | 2.8 | ~420x faster |
| Q1 at x12 | 4,775 ✗ | 7,316 ✗ | 6,708 ✗ | 2.7 | ~1,770x faster |
| Q2 at x12 | 10,819 ✗ | 19,006 ✗ | 3,485 ✗ | 0.5 | ~21,600x faster |
| Q3 at x12 | 2,329 ✗ | 1,806 | 998 | 1.3 | ~1,790x faster |
| Q4 at x12 | 2,812 ✗ | 6,345 ✗ | 1,496 | 2.9 | ~970x faster |
| Storage added | - | 120 MB (x4), 359 MB (x12) of indexes | - | reporting tables (rebuilt nightly) | |
 
✗ = misses the 2-second target.
 
**Would indexes alone have been enough? No.** On an indexed copy of the clinical tables, three of the
four questions still miss the target at x12, and some are slower than before (Q2: 19.0 s against
10.8 s). Each question builds totals across every encounter, so the database still reads all the rows:
an index helps find a few rows quickly, not add up all of them. The indexes would also cost 359 MB at
x12 and slow every write to the clinical system, which the brief does not allow to be touched in any case.
 
**Would the fact table alone have been enough? No.** One row per encounter removes the joins, but at
x12 Q1 (distinct patients by specialty, month and visit type) still takes 6.7 s, and Q2 takes 3.5 s.
Counting distinct patients over 1.66 million rows is expensive whatever the table looks like; the fact
table is also wider than the clinical encounters table, so it has more to read (plans in
`results/plans/`). This is why the answers are pre-computed (ADR-003): only the pre-computed tables meet
the target for all four questions at both sizes.
 
## Caveats
 
- **Laptop noise.** Timings vary between runs on a shared laptop: cold runs are sometimes faster than
  warm ones, and an earlier run of the same as-is Q2 at x12 (before the databases were rebuilt) took
  26.6 s against 10.8 s here. Median, p95 and worst are reported for that reason; conclusions rest on
  differences of 100 times or more, far larger than the noise.
- **"Cold" is partly warm.** Restarting the container clears PostgreSQL's own cache but not the
  operating system's or Docker's file cache, so cold figures may be optimistic.
- **Scaled data are copies.** No new diagnosis codes, procedures or providers appear at larger sizes,
  and copied patients share names and birth dates; timings reflect volume, not new variety. Data-quality
  findings were measured on the shipped sample only.
- **No concurrent load.** Queries were timed with nothing else running. On HealthTech's server the
  clinical system would be busy during the day, which is why the refresh runs at 02:00.
- **Five warm runs** give a stable median but a p95 that equals the worst run.
 