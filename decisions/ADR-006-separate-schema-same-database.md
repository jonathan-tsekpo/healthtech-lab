# ADR-006: The reporting layer is a separate schema in the same database

- **Status:** Accepted
- **Date:** 2026-12-04
- **Decision owner:** Jonathan Tsekpo

## Context

The brief allows the reporting layer to be "a separate schema or database on existing
infrastructure", with one hard condition: the clinical database is never touched. Both options run
on the same single PostgreSQL server (1 CPU, 1 GB), because no new products or servers can be added
this year.

## Decision

The reporting layer lives in its own schema, `reporting`, inside the same database as the clinical
schema. It only reads the clinical tables; it creates, changes and indexes nothing in the clinical
schema.

## Alternatives considered

### Alternative A: a separate database on the same server

- **How it would work:** a second database holds the reporting tables and copies data from the clinical database.
- **Why it is attractive:** a clearer boundary; reporting code cannot reach the clinical tables by accident.
- **Why rejected:** PostgreSQL cannot query across two databases directly, so the refresh would need an extra step (a database link or an export and import). That is more moving parts for Dr Mensah's team to run and fix, for no gain in protecting bedside systems, because both databases share the same server.

### Alternative B: a separate server

- **How it would work:** the reporting layer runs on its own machine, fed from the clinical system.
- **Why it is attractive:** the only option that truly separates reporting load from bedside systems.
- **Why rejected:** the brief rules it out ("existing infrastructure, no new products").

## Consequences

- **What this buys:** the refresh reads clinical tables directly with ordinary queries; one database to back up and run; nothing in the clinical schema changes (the "indexes only" test was run on a copy in a separate schema, `idx_test`).
- **What this costs:** the boundary is a rule the code follows (read only), not something the database enforces; and the reporting layer shares the server with the clinical system.
- **What it costs the client if I am wrong:** a heavy refresh during the day could still slow bedside systems. Mitigation: the refresh runs at 02:00, outside clinical hours; that schedule, not the schema choice, is what protects patient care.
- **What would make me revisit this:** a replica or second server becoming available (move the reporting layer there), or the DBA requiring that reporting code cannot write to the clinical schema at all (run the refresh under a database user that can only read the clinical schema).

## What this survives

A change request for new reports: new tables or queries are added to `reporting` without touching
`clinical`.

Evidence that the clinical schema is only read:

- no script in `reporting/` writes to it: there is no INSERT, UPDATE, DELETE, ALTER, CREATE INDEX,
  TRUNCATE or DROP aimed at a `clinical.` table;
- after every refresh and test, the clinical schema at x4 and x12 still has only the eight primary-key
  indexes created by `schema.sql`, because the indexes-only test ran on a copy (`idx_test`);
- the encounter count and total charge the refresh read from the source are identical on both runs at
  both sizes, and equal to what was loaded (results/refresh_runs.txt).

These were checked after the refreshes, not by a before-and-after snapshot of each one.
