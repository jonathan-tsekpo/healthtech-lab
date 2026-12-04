# ADR-004: Provider department history is a Type 2 dimension, with past history partly recovered from encounters

- **Status:** Accepted
- **Date:** 2026-12-04
- **Decision owner:** Jonathan Tsekpo

## Context

Compliance: reports about the past must show the department a provider worked in *at the time*, not
today. `clinical.providers.department_id` holds the current department only, so every past move has
been overwritten. `clinical.encounters.department_id` exists only from the system upgrade on
2025-07-01: it is empty for all 57,434 encounters from 2024-09-01 to 2025-06-30 and filled for every
encounter after (data_findings.md, "Looked wrong, is not wrong").

## Decision

I keep provider department history as a Type 2 dimension (`reporting.dim_provider`, one row per
provider version) and link each encounter to the version valid on its admission date. From now on the
nightly refresh records every change; for the past, the first load rebuilds history from encounters
after the upgrade and labels how each version is known (`history_source`).

### How it works

- Each version has `provider_sk`, `valid_from`, `valid_to` and `is_current`; a change closes the old
  version and opens a new one.
- A partial unique index (`dim_provider_one_current`) guarantees exactly one current row per provider.

## How much history is recoverable (with evidence)

| Period | Recoverable? | How | Confidence |
|---|---|---|---|
| Before the upgrade (2024-09-01 to 2025-06-30, 10 months) | No | The first department seen after the upgrade is stretched back; labelled as an assumption | Low |
| After the upgrade (2025-07-01 to 2026-08-31, 14 months) | Partly | The department recorded on each encounter, the most common one per provider per day, grouped into continuous periods | Medium: an encounter shows where the visit happened, which can differ from where the provider was assigned (cover shifts) |
| Providers with no encounter after the upgrade | Not needed in this extract: all 318 providers have at least one | The code would fall back to the current department only (`current_only_no_history`) | n/a |
| Today | Yes | `clinical.providers` | High |

In short: 14 of the 24 months in the extract can be recovered, with medium confidence; the first 10
cannot.

Evidence (x4, query in the README appendix): the first load produced 492 provider versions for
318 providers, plus the "Unknown provider" placeholder row:

| history_source | Versions | Providers |
|---|---|---|
| recovered_from_encounters; before upgrade assumed same | 318 | 318 |
| recovered_from_encounters | 174 | 29 |
| placeholder | 1 | 1 |

Every provider's first version is recovered and stretched back before the upgrade (318); 29
providers appear in two or more departments after the upgrade (results/findings_counts.txt), and they
account for the 174 later versions, about 6 extra versions each in 14 months. That many changes
suggests some are cover shifts rather than real moves, which is why confidence is medium, not high.
refresh_log records 492 versions after both run 1 and run 2, so a second run adds none.

## Alternatives considered

### Alternative A: Type 1 (overwrite the department)

- **How it would work:** one row per provider, updated in place.
- **Why it is attractive:** simplest; what the clinical system already does.
- **Why rejected:** destroys history, which is exactly what compliance requires us to keep.

### Alternative B: Type 2 from today only, no recovery

- **How it would work:** every provider starts with one version dated today; changes are tracked from
  tonight.
- **Why it is attractive:** every version is certain; no assumptions.
- **Why rejected:** two years of past reports would show today's departments, which is the problem
  compliance raised. Recovering 14 months with a clear label is more useful than recovering none.

### Alternative C: use the encounter's own department instead of provider history

- **How it would work:** report "department at the time" straight from `encounters.department_id`.
- **Why it is attractive:** no reconstruction; it is what was recorded.
- **Why rejected:** not as a replacement for provider history, though it is partly used: the fact table does keep the encounter's own `department_sk`, so the department
  of each visit after the upgrade is available directly. But it is empty for the first 10 months, and
  it answers "where did the visit happen", not "where did the provider belong", so it cannot replace
  provider history.

## Consequences

- **What this buys:** past reports can show the department at the time, for 14 of 24 months; every
  move from tonight is recorded exactly; each version says how it is known (`history_source`), so no
  one mistakes an assumption for a record.
- **What this costs:** more rows (492 versions instead of 318 providers); every report that needs a
  provider's department joins on the version, not the provider id; a reconstruction rule (most common
  department per day) that must be explained.
- **What it costs the client if I am wrong:** a cover shift could be recorded as a move, so a few
  visits may be credited to the department the provider covered rather than the one they belonged to.
  Before July 2025, departments are an assumption and should not be used for compliance evidence.
- **What would make me revisit this:** HR or rota records of past department assignments becoming
  available, which would replace the reconstructed versions with recorded ones.

## What this survives

A provider moving tomorrow: the next refresh closes the old version (`valid_to` = today,
`is_current` = false) and opens a new one; past facts keep pointing at the old version, so last
month's report does not change. The partial unique index makes a second "current" row for the same
provider impossible, even if a refresh were written wrongly. A refresh run twice with no change adds no
versions (results/refresh_runs.txt).
