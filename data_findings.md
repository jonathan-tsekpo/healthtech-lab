# Data findings — HealthTech Analytics

## Summary

The clinical extract loads cleanly, but it declares no foreign keys and contains problems that
change Dr Mensah's numbers without any error appearing. The largest risks are in the two numbers
with money attached: the 30-day readmission rule as written counts outpatient follow-ups, planned
returns and patients who died, giving a literal rate of 24.2%; and revenue may be overstated by
up to GH₵870,114.83 of exact-duplicate bills while GH₵636,177.56 of bills cannot be linked to any visit.
All four questions were answered against the clinical schema as it is; at three times the default
volume the slowest takes 10.8 seconds (median), too slow to pull up mid-meeting.

**Ranking rule:** findings are ranked by how far each problem moves a number Dr Mensah will act on.
Readmissions (a penalty starts next fiscal year) and revenue (board reporting) are weighted above
volume counts; problems that touch none of the four numbers rank last.

Measured size of the shipped sample: specialties 12, departments 33, providers 318, patients 40,520,
encounters 138,688, diagnoses 255,612, procedures 126,377, billing 136,612.
Extract window: 2024-09-01 to 2026-08-31.

### The four questions against the clinical schema as-is

Median of 5 warm runs (plus one cold run each; full method in measurement_report.md).

| Question | Query | x4 default (554,752 encounters) | x12 = 3x default (1,664,256 encounters) |
|---|---|---|---|
| Specialty volume by month | queries/source/q1_specialty_volume.sql | 1.57 s | 4.77 s |
| Diagnosis-procedure pairs | queries/source/q2_dx_px_pairs.sql | 2.98 s | 10.82 s |
| Readmissions by specialty | queries/source/q3_readmissions.sql | 0.70 s | 2.33 s |
| Revenue by specialty by month | queries/source/q4_revenue.sql | 1.16 s | 2.81 s |

## Reconciliation

| Stage | Rows | Delta | Reason |
|---|---|---|---|
| clinical.encounters | 138,688 | | |
| encounters with a known patient | 138,593 | -95 | patient id not in the patient table |
| encounters with a known provider | 138,448 | -240 | provider id not in the provider table |
| clinical.billing | 136,612 | | total charge GH₵265,274,207.01 |
| bills linked to an encounter | 136,301 | -311 | encounter does not exist (GH₵636,177.56, none paid) |
| exact-duplicate bills inside that | 419 extra rows | | GH₵870,114.83 (0.33% of charges); one more duplicate (GH₵2,705.77) is among the 311 bills with no visit, so 420 in all |
| clinical.diagnoses | 255,612 | | |
| distinct encounter + code pairs | 253,512 | -2,100 | same code recorded twice on one encounter |
| reporting.fact_encounter | 138,688 | 0 | every encounter kept; charge GH₵264,638,029.45 = source charge minus the GH₵636,177.56 on bills with no visit |
| reporting.bridge_encounter_diagnosis | 253,512 | 0 against the distinct pairs | each encounter and code once |
| reporting.bridge_encounter_procedure | 126,377 | 0 | no repeated procedure rows found |

Reporting-layer rows: results/review_checks.txt, section 5. The same holds at x4 and x12.

## Findings, ranked by risk

### F-01: The 30-day readmission rule counts visits that are not readmissions — Severity: High

- **What it is:** "a discharge followed by a new encounter for the same patient within 30 days", applied literally, treats any next visit as a readmission and any visit type as a discharge.
- **How I detected it:** diagnosis/02_findings_counts.sql, section "READMISSION DEFINITION HOLES"; dispositions from the free-text section.
- **Scale:** 33,463 readmissions out of 138,123 discharges (24.2%). Of those readmissions, 19,739 (59%) are outpatient follow-ups; 24,744 start from a visit that was not inpatient; 1,451 begin the same day as the discharge (likely transfers). Dispositions include planned_readmission (4,961 encounters), expired (2,690) and transferred (8,206). 5,611 discharges fall in the last 30 days of the extract, so a return cannot yet be seen; 565 encounters were never discharged.
- **Effect on the client's number:** the readmission rate by specialty is overstated by follow-ups, planned returns and transfers, and understated for the final month. A penalty calculated on it would be wrong in both directions.
- **What I did about it:** the reporting layer stores the brief's definition exactly (readmitted_within_30d) plus a same-day flag, so the number is reproducible, and beside it a stricter comparison rate. A discharge counts towards the strict rate when it ends an inpatient stay of a known patient who did not die and was not transferred, at least 30 days before the end of the data. It counts as readmitted when the patient's next inpatient admission starts after the day of discharge and within 30 days. The exception is a discharge marked as a planned readmission: it stays in the count of discharges but can never count as readmitted, because the return was expected. Hospital-wide the literal rate is 24.2% and the strict one 5.4%. Both are reported side by side because the choice changes the ranking. By specialty the literal rate runs from 23.4% to 27.1% and the strict one from 4.5% to 6.3% (the same on the sample, x4 and x12: results/review_checks.txt, sections 3 and 3b). Oncology is highest under the literal rule but lowest under the strict one. I did not choose between them, because which visits count is a clinical and financial decision for Dr Mensah (ADR-003).
- **Residual risk:** until a definition is agreed, neither rate should be used for penalty planning; the strict rate is one reasonable reading, not an agreed one. It has two known gaps. First, it looks only at the patient's next inpatient admission, so if that is a same-day transfer, a later unplanned return within 30 days is missed. Second, the planned-return mark is on the discharge, so it cannot confirm that the next admission was the one that was planned.

### F-02: Exact-duplicate bills may overstate revenue — Severity: High

- **What it is:** bills repeated with the same encounter, amount, date and payer.
- **How I detected it:** "exact-duplicate bills" and "bills per encounter" sections (419 encounters have two bills).
- **Scale:** 420 extra bills in the billing table. 419 of them sit on encounters that exist (GH₵870,114.83, 0.33% of all charges), which matches the 419 encounters with two bills. The other one (GH₵2,705.77) duplicates a bill with no visit, which revenue already leaves out (F-03). Split: results/review_checks.txt, section 1.
- **Effect on the client's number:** revenue by specialty and month may be overstated by up to that amount, in the affected encounters, if the repeats are double billing.
- **What I did about it:** kept in the reporting layer as recorded, because some repeats may be genuine repeat charges; counted and reported here.
- **Residual risk:** revenue includes GH₵870,114.83 that may be double billing until the billing team confirms.

### F-03: Bills that belong to no visit — Severity: High

- **What it is:** bills whose encounter id does not exist in the encounter table.
- **How I detected it:** diagnosis/01_relationship_checks.sql and "orphans with money attached".
- **Scale:** 311 bills, GH₵636,177.56 (0.24% of charges); GH₵0 of it paid.
- **Effect on the client's number:** any report that links bills to visits silently drops this money, so revenue by specialty is understated by it.
- **What I did about it:** these bills cannot be given a specialty or month, so the reporting layer leaves them out of revenue but counts them and their charge on every refresh; the totals reconcile exactly (source charge minus reporting charge equals the charge on these bills).
- **Residual risk:** the money is visible but unattributed until the source of the broken links is fixed.

### F-04: The same person under two patient ids — Severity: Medium

- **What it is:** patient records sharing first name, last name and date of birth.
- **How I detected it:** "same person, two patient ids?" section.
- **Scale:** 462 groups covering 925 patient records.
- **Effect on the client's number:** distinct patients are overcounted; a return visit under the second id is not counted as a readmission.
- **What I did about it:** reported, not merged: deciding that two records are one person is a medical-records decision and name plus birth date is not proof.
- **Residual risk:** small effect on distinct patient counts; readmissions may be slightly understated.

### F-05: Dates that cannot be right — Severity: Medium

- **What it is:** discharges before admission and encounters never discharged.
- **How I detected it:** "dates that cannot be right" section.
- **Scale:** 180 encounters discharged before admission; 565 never discharged (450 inpatient, 115 emergency; every outpatient visit has a discharge).
- **Effect on the client's number:** wrong lengths of stay and wrong 30-day windows; never-discharged visits cannot start a readmission window.
- **What I did about it:** kept as recorded and counted; never-discharged visits are excluded from readmission denominators by definition.
- **Residual risk:** 180 readmission windows start on a date earlier than the admission.

### F-06: Visits whose provider or patient does not exist — Severity: Medium

- **What it is:** encounters pointing at provider or patient ids missing from those tables.
- **How I detected it:** diagnosis/01_relationship_checks.sql.
- **Scale:** 240 encounters (0.17%) with an unknown provider; 95 (0.07%) with an unknown patient.
- **Effect on the client's number:** these visits cannot be placed in a provider's department history; unknown patients cannot be followed for readmission.
- **What I did about it:** every encounter is kept; unknown providers point to an "Unknown provider" row and unknown patients are flagged, so totals still add up.
- **Residual risk:** department-at-the-time is unknown for 240 visits.

### F-07: Duplicate diagnosis rows and an unreliable "primary" flag — Severity: Medium

- **What it is:** the same diagnosis code recorded twice on one encounter, and encounters with more than one diagnosis marked as primary.
- **How I detected it:** diagnosis count vs distinct encounter-code pairs; "primary diagnosis flag" section.
- **Scale:** 2,100 duplicate rows; 1,515 encounters with two or three primary diagnoses. Every encounter that has diagnoses has at least one primary, so the flag is never missing. Separately, 2,806 encounters (2.0%) have no diagnosis and no bill at all (results/review_checks.txt, section 2).
- **Effect on the client's number:** counting diagnosis-procedure pairs from raw rows counts some encounters twice; any "primary diagnosis only" report is unreliable. The 2,806 still count as visits in volume (Q1).
- **What I did about it:** the reporting layer keeps one row per encounter and code, and counts pairs as encounters having both codes; the primary flag is not relied on.
- **Residual risk:** if the 2,806 are not real visits, Q1 volume is overstated by up to 2.0%.

### F-08: The encounter's specialty disagrees with its provider's — Severity: Low

- **What it is:** the specialty is stored on the encounter (written by the front end) and can also be derived from the provider.
- **How I detected it:** "specialty stored twice" section.
- **Scale:** 1,397 encounters (1.01%).
- **Effect on the client's number:** specialty totals shift slightly depending on which source is used.
- **What I did about it:** used the encounter's own specialty, which is complete (no gaps, no broken links), unlike the provider route.
- **Residual risk:** about 1% of visits may sit under a different specialty than their provider's.

### F-09: Negative charges and payments above the charge — Severity: Low

- **What it is:** bills with a charge below zero, and bills where the amount paid is more than the amount charged.
- **How I detected it:** "money oddities" section.
- **Scale:** 141 negative charges; 577 bills where paid exceeds charged.
- **Effect on the client's number:** small; they may be legitimate refunds and adjustments.
- **What I did about it:** kept as recorded; flagged for the billing team.
- **Residual risk:** meaning unconfirmed.

### F-10: Sex recorded ten different ways — Severity: Low

- **What it is:** the patient sex field holds ten different spellings and codes for what should be a few values.
- **How I detected it:** free-text section.
- **Scale:** F, f, Female, M, m, Male, 1, 2, U and blank.
- **Effect on the client's number:** none of the four questions use it; any future split by sex would be wrong.
- **What I did about it:** the reporting layer maps F/f/Female to F and M/m/Male to M; 1, 2, U and blank become Unknown, because the meaning of 1 and 2 is not documented.
- **Residual risk:** about a third of patients have unknown sex in reports.

## Looked wrong, is not wrong

| Apparent problem | Why it looks wrong | Why it is actually fine |
|---|---|---|
| 57,434 encounters (41.4%) have no department | Over four in ten visits have no department | Every empty value falls between 2024-09-01 and 2025-06-30 and every visit from 2025-07-01 has one (0 empty after). The column arrived in a system upgrade on that date. Expected, not data loss. |
| Diagnosis codes "entered by hand in more than one system" | The schema warns the codes are hand-entered | 37 raw codes, 37 after cleaning, 0 rows with case or spacing problems. The codes are clean. |
| Hospital name repeated on every department row | The same fact stored many times (third normal form) | No hospital appears under two names, and the table has 33 rows. It costs nothing. Left as is. |
| Specialty copied onto every encounter by the front end | The same fact stored twice | It is complete (0 empty, 0 broken links) and agrees with the provider's specialty 99% of the time, so it is the more reliable source. |
| 12 inactive providers have encounters | Inactive staff seeing patients | Consistent with encounters recorded before they left; no evidence of a fault. |

## Could not verify

- Whether a new visit on the day of discharge is a transfer or a true readmission (no transfer flag on the visit itself).
- Whether duplicate-looking bills are double billing or genuine repeat charges.
- What negative charges and overpayments represent.
- What the codes 1 and 2 mean in the sex field.
- That the system upgrade happened on 2025-07-01 (inferred from the data, not documented).
- What the 2,806 visits with no diagnosis and no bill are. They are spread across the whole extract and
  almost all ended in a normal discharge (results/review_checks.txt, section 2b), so they are not simply
  recent visits waiting to be coded: they may be unbilled care, or bookings recorded as visits.
