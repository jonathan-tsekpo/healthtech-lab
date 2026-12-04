# Improvement beyond the brief: a "can I trust today's numbers?" check

## The problem it solves

The reports are updated every night while nobody is watching. If an update fails, stalls, or loses
visits or money on the way, nothing tells Dr Mensah: the reports simply show old or wrong numbers,
and the first person to notice may be a board member. The previous contractor's work was a black box
that only one person could run and check. A reporting layer is only useful if someone other than its
builder can tell, in seconds, whether today's numbers can be trusted.

## What I built

- **`reporting.refresh_log`**: every refresh writes one row: when it started and finished, whether it
  succeeded, encounters in the source and in the reports, total charge in the source and in the
  reports, the bills left out because they belong to no visit (and their charge), and provider
  versions. A run that is skipped because another refresh is already running is logged too.
- **`reporting/03_health_check.sql`**: one query anyone can run before a meeting. It answers in plain
  words, checking in this order:
  - **RED** if there is no successful refresh on record, a refresh started over 2 hours ago and never
    finished, the last refresh lost encounters, or the money does not reconcile (source charge minus
    report charge must equal the charge on bills with no visit, to the cedi);
  - **AMBER** if the numbers are more than 26 hours old (last night's run did not happen);
  - **GREEN** otherwise.

  It also shows how many new encounters have arrived since the last refresh, the excluded bills, and
  how many refreshes were skipped in the last 7 days.

**Demonstrated** (x4, 4 December 2026, after the lock test in ADR-005):

```
status                        | GREEN: numbers are current and reconcile with the clinical system
last_successful_refresh       | 2026-12-03 15:28:36+00
hours_old                     | 22.2
encounters_in_reports         | 554752
new_encounters_since_refresh  | 0
bills_with_no_visit_excluded  | 1244
charge_on_those_bills         | 2544710.24
refreshes_skipped_last_7_days | 1
```

The skipped refresh is the deliberate lock test: the check reported it without being told. With no
refresh tonight, the same query would turn AMBER after 26 hours, at 17:28 on 4 December.

## What it is worth to Dr Mensah

- She learns about a failed or incomplete update before a meeting, not during one.
- Any analyst can check the numbers in seconds; trust no longer depends on one specialist.
- Every number in a report can be traced to a logged, reconciled refresh, which is the evidence a
  compliance or finance review will ask for.
- The excluded unlinked bills stay visible every day instead of disappearing silently.

## What it cost

One small table, a few lines at the end of the refresh to record counts and totals it already
computes, and one read-only query that runs in a fraction of a second. No new product, no change to
the clinical system, and no extra job to schedule: the check can be run by hand or added to the same
2 a.m. schedule after the refresh.

Known limit: a refresh that crashes part-way is reported as "never finished" once it is 2 hours old,
not as "failed"; until then the check stays GREEN, which is correct, because yesterday's numbers are
still intact.
