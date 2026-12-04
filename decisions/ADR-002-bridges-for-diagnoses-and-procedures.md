# ADR-002: Diagnoses and procedures attach to encounters through two bridge tables

- **Status:** Accepted
- **Date:** 2026-12-04
- **Decision owner:** Jonathan Tsekpo

## Context

An encounter has zero to many diagnoses and zero to many procedures (distributions in
results/relationship_checks.txt). Joining both to an encounter multiplies rows: an encounter with
4 diagnoses and 3 procedures becomes 12 rows, so any money summed through that join is counted
12 times. The raw diagnosis table also records the same code twice on one encounter 2,100 times,
and its "primary" flag is missing on 2,806 encounters and repeated on 1,515 (data_findings.md F-07).

## Decision

I attach diagnoses and procedures to encounters through two bridge tables
(`bridge_encounter_diagnosis`, `bridge_encounter_procedure`), each holding one row per encounter per
cleaned code, and answer Question 2 as a **count of encounters that have both codes**
(`agg_dx_px_pairs`), never as money. Revenue is always summed from `fact_encounter`, which has one row
per encounter, so the bridges can never multiply it.

## Alternatives considered

### Alternative A: keep only the primary diagnosis

- **How it would work:** one diagnosis column on the fact table, no bridge.
- **Why it is attractive:** no many-to-many join; simpler queries.
- **Why rejected:** Q2 asks which diagnoses and procedures go together, which needs all of them; and
  the primary flag is unreliable (missing on 2,806 encounters, repeated on 1,515), so "the primary
  diagnosis" is not even well defined in this data.

### Alternative B: a finer fact grain (one row per encounter per diagnosis)

- **How it would work:** the fact table repeats each encounter once per diagnosis.
- **Why it is attractive:** Q2 reads straight off the fact table.
- **Why rejected:** the encounter's charge repeats on every row, so revenue is inflated (ADR-001,
  Alternative C).

### Alternative C: a weighted bridge (split each charge across the codes)

- **How it would work:** each bridge row carries a weight (for example 1/number of codes) so money
  can be shared across diagnoses.
- **Why it is attractive:** would allow "revenue by diagnosis".
- **Why rejected:** the weight is a business rule nobody at HealthTech has agreed. A number built on
  an unagreed split should not be quoted to a board.

## Consequences

- **What this buys:** Q2 counts each encounter once per pair even when a code was recorded twice;
  revenue stays correct because it never passes through a bridge.
- **What this costs:** revenue by diagnosis or by procedure is not available without an agreed
  allocation rule; two extra tables to rebuild each night.
- **What it costs the client if I am wrong:** if someone later sums charges through a bridge, revenue
  is overstated. Guard: the documented rule "money only from `fact_encounter`", and the answer table
  for Q2 contains counts only, no money column.
- **What would make me revisit this:** finance agreeing an allocation rule, which would add a weight
  column to the bridges.

## What this survives

Codes are cleaned (upper case, trimmed) before loading, so "I10" and "i10 " would be one code. In
this extract the cleaning changes nothing (37 raw diagnosis codes, 37 after cleaning), but the
schema warns that codes are entered by hand, so the rule protects future loads. Duplicate rows are
removed in the bridge (the 2,100 repeated encounter-code rows in the sample appear once each), so a
code recorded twice cannot count an encounter twice.
