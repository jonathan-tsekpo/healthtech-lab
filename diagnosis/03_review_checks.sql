-- 03_review_checks.sql - evidence for figures added during the final review (4 December 2026).
-- Read-only; returns totals only, never patient rows. Output saved in results/review_checks.txt.
--
--   docker compose exec -T db psql -U healthtech -d <database> -f - < diagnosis/03_review_checks.sql
--
-- Sections 1, 2 and 5 read the clinical schema; sections 3, 4 and 5 need the reporting layer built.

\pset footer off
\echo
\echo '== 1. Exact-duplicate bills: inside revenue (bill has a visit) vs among bills with no visit (F-02)'
WITH d AS (
  SELECT b.encounter_id, b.charge_amount, b.billed_at, b.payer_type, count(*) AS n
    FROM clinical.billing b
   GROUP BY 1, 2, 3, 4 HAVING count(*) > 1)
SELECT CASE WHEN EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = d.encounter_id)
            THEN 'bill has a visit (in revenue)' ELSE 'bill has no visit (left out of revenue)' END AS where_found,
       count(*) AS duplicate_groups, sum(n - 1) AS extra_bills, sum((n - 1) * charge_amount) AS extra_charge
  FROM d GROUP BY 1 ORDER BY 1;

\echo
\echo '== 2. Encounters with no diagnosis, no primary diagnosis, no bill (F-07)'
WITH dx AS (SELECT encounter_id, bool_or(coalesce(is_primary, false)) AS has_primary,
                   count(*) FILTER (WHERE is_primary) AS primaries
              FROM clinical.diagnoses GROUP BY 1),
     bl AS (SELECT DISTINCT encounter_id FROM clinical.billing)
SELECT count(*) FILTER (WHERE dx.encounter_id IS NULL)                         AS no_diagnosis,
       count(*) FILTER (WHERE NOT coalesce(dx.has_primary, false))             AS no_primary,
       count(*) FILTER (WHERE dx.encounter_id IS NOT NULL AND NOT dx.has_primary) AS has_diagnoses_but_no_primary,
       count(*) FILTER (WHERE dx.primaries >= 2)                               AS two_or_more_primaries,
       count(*) FILTER (WHERE bl.encounter_id IS NULL)                         AS no_bill,
       count(*) FILTER (WHERE dx.encounter_id IS NULL AND bl.encounter_id IS NULL) AS no_diagnosis_and_no_bill
  FROM clinical.encounters e
  LEFT JOIN dx ON dx.encounter_id = e.encounter_id
  LEFT JOIN bl ON bl.encounter_id = e.encounter_id;

\echo
\echo '== 2b. What the encounters with no diagnosis look like (visit type, disposition, discharge)'
SELECT coalesce(lower(trim(e.visit_type)), '(blank)') AS visit_type,
       coalesce(e.discharge_disposition, '(blank)') AS disposition,
       count(*) AS encounters,
       count(*) FILTER (WHERE e.discharge_date IS NULL) AS never_discharged,
       min(e.admission_date) AS first_admission, max(e.admission_date) AS last_admission
  FROM clinical.encounters e
 WHERE NOT EXISTS (SELECT 1 FROM clinical.diagnoses d WHERE d.encounter_id = e.encounter_id)
 GROUP BY 1, 2 ORDER BY 3 DESC;

\echo
\echo '== 3. Readmission rates, hospital-wide (F-01, client memo)'
SELECT sum(readmissions) AS literal_readmissions, sum(discharges) AS literal_discharges,
       round(100.0 * sum(readmissions) / sum(discharges), 1) AS literal_pct,
       sum(strict_readmissions) AS strict_readmissions, sum(strict_discharges) AS strict_discharges,
       round(100.0 * sum(strict_readmissions) / sum(strict_discharges), 1) AS strict_pct
  FROM reporting.agg_specialty_month;

\echo
\echo '== 3b. Readmission rates by specialty, highest literal first (F-01, ADR-003)'
SELECT s.specialty_name,
       round(100.0 * sum(a.readmissions) / nullif(sum(a.discharges), 0), 1) AS literal_pct,
       round(100.0 * sum(a.strict_readmissions) / nullif(sum(a.strict_discharges), 0), 1) AS strict_pct
  FROM reporting.agg_specialty_month a
  JOIN reporting.dim_specialty s ON s.specialty_sk = a.specialty_sk
 GROUP BY 1 ORDER BY 2 DESC;

\echo
\echo '== 4. Rebuilt tables: space on disk vs size of the rows they hold (measurement_report.md, ADR-005)'
SELECT 'clinical.encounters' AS table_name, pg_size_pretty(pg_relation_size('clinical.encounters')) AS on_disk,
       pg_size_pretty(sum(pg_column_size(t.*))::bigint) AS rows_hold FROM clinical.encounters t
UNION ALL
SELECT 'reporting.fact_encounter', pg_size_pretty(pg_relation_size('reporting.fact_encounter')),
       pg_size_pretty(sum(pg_column_size(t.*))::bigint) FROM reporting.fact_encounter t
UNION ALL
SELECT 'reporting.bridge_encounter_diagnosis', pg_size_pretty(pg_relation_size('reporting.bridge_encounter_diagnosis')),
       pg_size_pretty(sum(pg_column_size(t.*))::bigint) FROM reporting.bridge_encounter_diagnosis t;
SELECT count(*) AS refreshes_run FROM reporting.refresh_log WHERE status = 'succeeded';

\echo
\echo '== 5. Reconciliation: clinical source vs reporting layer (data_findings.md, Reconciliation)'
SELECT 'encounters' AS item, (SELECT count(*) FROM clinical.encounters)::numeric AS source,
       (SELECT count(*) FROM reporting.fact_encounter)::numeric AS reporting
UNION ALL
SELECT 'total charge', (SELECT sum(charge_amount) FROM clinical.billing),
       (SELECT sum(charge_amount) FROM reporting.fact_encounter)
UNION ALL
SELECT 'charge on bills with no visit', (SELECT sum(charge_amount) FROM clinical.billing b
        WHERE NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = b.encounter_id)), NULL
UNION ALL
SELECT 'distinct encounter + diagnosis code pairs',
       (SELECT count(*) FROM (SELECT DISTINCT encounter_id, upper(trim(icd10_code)) FROM clinical.diagnoses
                               WHERE nullif(trim(icd10_code), '') IS NOT NULL) x),
       (SELECT count(*) FROM reporting.bridge_encounter_diagnosis)
UNION ALL
SELECT 'distinct encounter + procedure code pairs',
       (SELECT count(*) FROM (SELECT DISTINCT encounter_id, trim(cpt_code) FROM clinical.procedures
                               WHERE nullif(trim(cpt_code), '') IS NOT NULL) x),
       (SELECT count(*) FROM reporting.bridge_encounter_procedure);
