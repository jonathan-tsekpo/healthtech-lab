# ADR-001: The central table holds one row per encounter

- **Status:** Accepted
- **Date:** 2026-12-04
- **Decision owner:** Jonathan Tsekpo

## Context

Four questions must be answered quickly: volume by specialty, month and visit type (with distinct
patients); which diagnoses and procedures go together; readmissions within 30 days by specialty;
and revenue by specialty by month. The finest thing each question is about is a single encounter:

- Q1 needs individual encounters, because distinct patients cannot be added up from monthly totals.
- Q2 pairs only exist inside one encounter (a diagnosis and a procedure recorded on the same visit).
- Q3 compares one encounter with the same patient's next one.
- Q4 money is recorded per bill, but bills and encounters are not one-to-one: some encounters
  have no bill, 419 have two or more (results/findings_counts.txt), and 311 bills point at no
  encounter at all (data_findings.md F-03).

## Decision

I set the grain of `reporting.fact_encounter` at one row per clinical encounter, with that encounter's bills summed
onto it (`charge_amount`, `paid_amount`), the provider version valid on the admission date, and
pre-computed readmission flags.

## Alternatives considered

### Alternative A: one row per specialty per month (a summary table only)

- **How it would work:** store totals per specialty, month and visit type, and nothing finer.
- **Why it is attractive:** tiny and very fast.
- **Why rejected:** it cannot answer Q2 (pairs need individual encounters) or Q3 (a readmission
  links two encounters of one patient). Distinct patients for a quarter cannot be re-added from three
  monthly figures. Every new question would mean a rebuild. Summaries are still kept, but on top of
  the encounter table, not instead of it (ADR-003).

### Alternative B: one row per bill

- **How it would work:** grain = billing line; an encounter's details repeat on each of its bills.
- **Why it is attractive:** the finest level for money; repeated bills stay visible as separate rows.
- **Why rejected:** encounters with no bill would vanish from volume and readmission counts, and every
  encounter count would need `DISTINCT` to avoid counting a twice-billed visit twice. Q1 and Q3 are
  about visits, not bills.

### Alternative C: one row per encounter per diagnosis

- **How it would work:** grain = encounter x diagnosis code.
- **Why it is attractive:** Q2 could be read straight off the fact table.
- **Why rejected:** an encounter's charge would repeat once per diagnosis, so revenue summed from it
  is inflated (the double-counting trap). Diagnoses are attached through a bridge instead (ADR-002).

## Consequences

- **What this buys:** one table answers all four questions with no row multiplication; volume,
  readmission and revenue totals all come from the same rows, so they agree with each other.
  Totals reconcile to the source: encounters in = encounters in the fact table, and source charge
  minus fact charge equals exactly the charge on the 311 bills that belong to no visit, at x4 and x12.
- **What this costs:** the detail of individual bills is lost on the fact table (duplicates are
  summed in, not shown); bills belonging to no visit cannot be placed and are counted separately in
  `refresh_log`; every report aggregates at read time unless pre-computed (ADR-003).
- **What it costs the client if I am wrong:** if a future question is about bill lines (which line
  was disputed, payment timing per bill), it cannot be answered from this table and a bill-level fact
  table would need to be added beside it. Nothing already built would have to change.
- **What would make me revisit this:** a question about individual bill lines or payments; or finance
  deciding that the 419 duplicate bills inside revenue must be removed, in which case the sum would be taken over
  de-duplicated bills.

## What this survives

A change request such as "readmissions by department" or "revenue by visit type" is a new query on
this table, not a rebuild: department, visit type, readmission flags and money are already on the
encounter row. What it cannot answer: anything below one encounter, such as which bill line was
disputed.
