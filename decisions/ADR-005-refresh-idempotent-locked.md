# ADR-005: The refresh is idempotent, runs in one transaction, and only one copy can run at a time

- **Status:** Accepted
- **Date:** 2026-12-04
- **Decision owner:** Jonathan Tsekpo

## Context

The reporting layer is refreshed nightly at 02:00 while someone may be reading it. A run can fail
halfway, and a manual run can overlap the scheduled one. A practice test showed what overlap does:
two delete-and-reload refreshes running at the same time doubled the totals (practice/10_refresh_practice.sql: 100 rows
became 200, revenue 10,000 became 20,000), even though each refresh alone was idempotent.

## Decision

I make the refresh safe to run twice or to overlap: it runs only if it gets a lock (a second copy logs
`skipped` and exits), makes every change to report data in one transaction, and records a
reconciliation of encounters and money before it commits.

### How it works

`reporting/02_refresh.sql`:

1. takes advisory lock 4201 with `pg_try_advisory_lock`; if another refresh holds it, logs `skipped`
   in `refresh_log` and exits without changing anything;
2. makes all report-data changes in **one transaction** at the default isolation level (Read
   Committed): dimensions upserted, provider Type 2 load, fact table, bridges and answer tables
   deleted and rebuilt;
3. always touches tables in the same order (dimensions, then fact, then bridges, then answer tables),
   so two writers cannot wait on each other in a circle;
4. records counts and a money reconciliation in `refresh_log`, then commits;
5. after the commit, releases the lock and runs `VACUUM (PARALLEL 0, ANALYZE)` on the rebuilt tables, so
   the space of the deleted rows can be reused and the planner has fresh statistics.

## Alternatives considered

### Alternative A: Serializable isolation with retry on SQLSTATE 40001

- **How it would work:** the refresh runs at Serializable and is retried whenever the database cancels
  it for a conflict.
- **Why it is attractive:** the database itself guarantees overlapping runs behave as if one ran after
  the other.
- **Why rejected:** the lock already guarantees only one refresh writes at a time, so there is nothing
  for Serializable to protect against; a cancelled run would repeat up to 6.5 minutes of work at x12.
  Readers are already safe under Read Committed: they see yesterday's numbers until the commit, then
  today's, never a half-built table.

### Alternative B: a unique key with INSERT ... ON CONFLICT DO UPDATE

- **How it would work:** upsert rows instead of deleting and reloading.
- **Why it is attractive:** a duplicate row can never be inserted.
- **Why rejected:** a full rebuild is simpler and also removes rows deleted at the source,
  which an upsert would leave behind. The idea is kept as a second line of defence: `fact_encounter`
  has a primary key on `encounter_id`, so a duplicate insert fails instead of doubling a total.

### Alternative C: incremental load by a "created after the last run" watermark

- **How it would work:** load only rows newer than the last refresh.
- **Why it is attractive:** much faster than a full rebuild as data grows.
- **Why rejected:** a row committed late, with a timestamp before the watermark, is skipped silently and
  never loaded; and the clinical tables have no reliable "last changed" column. A full rebuild cannot
  miss rows, and at 3x volume it still takes under 7 minutes.

### Alternative D: empty the tables with TRUNCATE instead of DELETE

- **How it would work:** each rebuilt table is emptied in one step with `TRUNCATE` before it is
  reloaded, inside the same transaction.
- **Why it is attractive:** much faster than deleting rows one by one, and it leaves no dead rows
  behind, so the tables would not grow to twice their size and the nightly VACUUM would have little to do.
- **Why rejected:** `TRUNCATE` takes a lock that blocks every reader of the table until the transaction
  commits. Anyone opening a report during the 1 to 7 minute rebuild would wait for it to finish instead
  of seeing yesterday's numbers. That breaks this decision's promise that readers always see a complete
  set of numbers without waiting. `DELETE` costs disk space and a nightly VACUUM, but readers are never
  blocked.

## Consequences

- **What this buys:** a failed run leaves yesterday's numbers in place, unchanged; a second run produces
  identical numbers; two runs can never double the totals; every run is logged and reconciled.
- **What this costs:** a skipped or failed run means numbers one day older (a late number rather than a
  wrong one); the full rebuild takes 64 to 80 s at x4 and 4 min 47 s to 6 min 34 s at x12, and grows
  with the data. Because every row is deleted and reloaded in one transaction, the fact and bridge
  tables take up about twice the space of the rows they hold (x12: 395 MB for 186 MB of rows;
  results/review_checks.txt), which slows any query that reads them directly (measurement_report.md). The pre-computed answer tables are
  small and are not affected.
- **What it costs the client if I am wrong:** if the refresh silently stopped running, reports would go
  stale without anyone noticing. Guard: the health check (reporting/03_health_check.sql, the
  improvement) turns AMBER when numbers are older than 26 hours and RED when a refresh is stuck or the
  money does not reconcile.
- **What would make me revisit this:** the rebuild approaching its overnight window (move to an
  incremental load with a safety overlap), or the layer moving to a second server.

## What this survives

- **Run twice:** identical encounter counts, charges and reconciliation on both runs, at x4 and x12
  (results/refresh_runs.txt).
- **Run while another refresh holds the lock:** tested at x4 by holding lock 4201 in a second session
  and starting a refresh. The refresh logged run 3 as `skipped` ("another refresh held the lock") and
  changed nothing; runs 1 and 2 stay identical (554,752 encounters, GH₵1,058,552,117.80 in the fact
  table, 492 provider versions).
- **Failure after the data was committed:** at x12 the clean-up step once failed after the commit
  (parallel vacuum ran out of the container's 64 MB shared memory). The report data was already
  committed and correct, so readers were not affected. Fixed by `VACUUM (PARALLEL 0, ANALYZE)`, which on
  a 1-CPU server loses nothing; no server setting was changed. The rebuild was then rerun cleanly.
