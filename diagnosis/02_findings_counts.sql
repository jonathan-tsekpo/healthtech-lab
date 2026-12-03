-- 02_findings_counts.sql
-- Turns each "what this schema permits" hypothesis into a count.
-- Run on the SHIPPED SAMPLE (the scaled copies duplicate patients on purpose):
--   docker compose exec db psql -U healthtech -d healthtech -f diagnosis/02_findings_counts.sql > results/findings_counts.txt
-- Output is counts only (no patient-level rows), safe to share.

\pset footer off
SET search_path TO clinical, public;

\echo '== F: extract date range =='
SELECT min(admission_date) AS first_admission, max(admission_date) AS last_admission,
       max(discharge_date) AS last_discharge FROM encounters;

\echo '== F: encounters.department_id empty - is it all BEFORE one date (the upgrade)? =='
SELECT department_id IS NULL AS dept_empty, count(*) AS encounters,
       min(admission_date) AS earliest, max(admission_date) AS latest
  FROM encounters GROUP BY 1 ORDER BY 1;
SELECT count(*) AS empty_after_first_filled
  FROM encounters
 WHERE department_id IS NULL
   AND admission_date > (SELECT min(admission_date) FROM encounters WHERE department_id IS NOT NULL);

\echo '== F: specialty stored twice - encounter copy vs provider (where provider exists) =='
SELECT count(*) AS encounters_with_known_provider,
       count(*) FILTER (WHERE e.specialty_id IS DISTINCT FROM p.specialty_id) AS specialty_disagrees,
       round(100.0 * count(*) FILTER (WHERE e.specialty_id IS DISTINCT FROM p.specialty_id) / count(*), 2) AS pct
  FROM encounters e JOIN providers p ON p.provider_id = e.provider_id;

\echo '== F: orphans with money attached =='
SELECT count(*) AS orphan_bills, sum(charge_amount) AS orphan_charge, sum(paid_amount) AS orphan_paid,
       round(100.0 * sum(charge_amount) / (SELECT sum(charge_amount) FROM billing), 2) AS pct_of_all_charges
  FROM billing b
 WHERE NOT EXISTS (SELECT 1 FROM encounters e WHERE e.encounter_id = b.encounter_id);

\echo '== F: bills per encounter =='
SELECT bills, count(*) AS encounters FROM (
  SELECT e.encounter_id, count(b.billing_id) AS bills
    FROM encounters e LEFT JOIN billing b ON b.encounter_id = e.encounter_id GROUP BY 1) x
 GROUP BY 1 ORDER BY 1;

\echo '== F: exact-duplicate bills (same encounter, amount, date, payer) =='
SELECT count(*) AS duplicate_groups, sum(n - 1) AS extra_rows, sum((n - 1) * charge_amount) AS extra_charge
  FROM (SELECT encounter_id, charge_amount, billed_at, payer_type, count(*) AS n
          FROM billing GROUP BY 1, 2, 3, 4 HAVING count(*) > 1) d;

\echo '== F: money oddities =='
SELECT count(*) FILTER (WHERE charge_amount < 0)            AS negative_charges,
       count(*) FILTER (WHERE charge_amount IS NULL)        AS empty_charges,
       count(*) FILTER (WHERE paid_amount > charge_amount)  AS paid_more_than_charged,
       count(*) FILTER (WHERE paid_amount IS NULL)          AS empty_paid
  FROM billing;
SELECT payment_status, payer_type, count(*) FROM billing GROUP BY 1, 2 ORDER BY 3 DESC;

\echo '== F: dates that cannot be right =='
SELECT count(*) FILTER (WHERE discharge_date < admission_date)  AS discharge_before_admission,
       count(*) FILTER (WHERE admission_date > current_date)    AS admission_in_future,
       count(*) FILTER (WHERE discharge_date IS NULL)           AS never_discharged
  FROM encounters;
SELECT visit_type, count(*) AS encounters,
       count(*) FILTER (WHERE discharge_date IS NULL) AS no_discharge
  FROM encounters GROUP BY 1 ORDER BY 2 DESC;

\echo '== F: free text - spellings that split groups =='
SELECT 'visit_type' AS col, visit_type AS value, count(*) FROM encounters GROUP BY 2
UNION ALL SELECT 'sex', sex, count(*) FROM patients GROUP BY 2
UNION ALL SELECT 'discharge_disposition', discharge_disposition, count(*) FROM encounters GROUP BY 2
UNION ALL SELECT 'admission_source', admission_source, count(*) FROM encounters GROUP BY 2
ORDER BY 1, 3 DESC;
SELECT count(*) AS icd_codes_needing_trim_or_case,
       count(DISTINCT icd10_code) AS distinct_raw_codes,
       count(DISTINCT upper(trim(icd10_code))) AS distinct_clean_codes
  FROM diagnoses WHERE icd10_code IS NOT NULL;
SELECT count(*) FILTER (WHERE icd10_code <> upper(trim(icd10_code))) AS icd_rows_messy,
       count(*) AS icd_rows FROM diagnoses;
SELECT count(*) FILTER (WHERE cpt_code <> trim(cpt_code)) AS cpt_rows_messy, count(*) AS cpt_rows FROM procedures;

\echo '== F: one code, several descriptions =='
SELECT count(*) AS icd_codes_with_more_than_one_description FROM (
  SELECT upper(trim(icd10_code)) FROM diagnoses GROUP BY 1 HAVING count(DISTINCT icd10_description) > 1) x;

\echo '== F: primary diagnosis flag =='
SELECT primaries, count(*) AS encounters FROM (
  SELECT e.encounter_id, count(d.diagnosis_id) FILTER (WHERE d.is_primary) AS primaries
    FROM encounters e LEFT JOIN diagnoses d ON d.encounter_id = e.encounter_id GROUP BY 1) x
 GROUP BY 1 ORDER BY 1;

\echo '== F: same person, two patient ids? (same first, last, date of birth) =='
SELECT count(*) AS name_dob_groups_with_2plus_ids, sum(n) AS patient_rows_involved FROM (
  SELECT lower(trim(first_name)), lower(trim(last_name)), date_of_birth, count(*) AS n
    FROM patients WHERE date_of_birth IS NOT NULL GROUP BY 1, 2, 3 HAVING count(*) > 1) x;

\echo '== F: hospital name repeated on departments - does any hospital have two names? =='
SELECT count(*) AS hospitals_with_more_than_one_name FROM (
  SELECT hospital_id FROM departments GROUP BY 1 HAVING count(DISTINCT hospital_name) > 1) x;

\echo '== F: providers - npi duplicates, inactive providers with encounters =='
SELECT count(*) AS npi_values_shared_by_2plus_providers FROM (
  SELECT npi FROM providers WHERE npi IS NOT NULL GROUP BY 1 HAVING count(*) > 1) x;
SELECT count(DISTINCT p.provider_id) AS inactive_providers_with_encounters
  FROM providers p JOIN encounters e ON e.provider_id = p.provider_id WHERE NOT p.active;

\echo '== READMISSION DEFINITION HOLES (brief: discharge then new encounter within 30 days) =='
WITH o AS (
  SELECT e.*, lead(e.admission_date) OVER w AS next_adm, lead(e.visit_type) OVER w AS next_type
    FROM encounters e
  WINDOW w AS (PARTITION BY patient_id ORDER BY admission_date, encounter_id))
SELECT count(*) FILTER (WHERE discharge_date IS NOT NULL)                                          AS discharges,
       count(*) FILTER (WHERE next_adm BETWEEN discharge_date AND discharge_date + 30)            AS readmits_literal,
       count(*) FILTER (WHERE next_adm = discharge_date)                                          AS readmit_same_day_maybe_transfer,
       count(*) FILTER (WHERE next_adm BETWEEN discharge_date AND discharge_date + 30
                          AND lower(trim(next_type)) = 'outpatient')                              AS readmit_is_outpatient_followup,
       count(*) FILTER (WHERE next_adm BETWEEN discharge_date AND discharge_date + 30
                          AND lower(trim(visit_type)) <> 'inpatient')                             AS index_visit_not_inpatient,
       count(*) FILTER (WHERE discharge_date IS NOT NULL
                          AND discharge_date > (SELECT max(admission_date) FROM encounters) - 30) AS discharged_last_30_days_unobservable,
       count(*) FILTER (WHERE discharge_date IS NULL)                                             AS no_discharge_cannot_be_index
  FROM o;

\echo '== PROVIDER DEPARTMENT HISTORY - what the encounters reveal (after the upgrade only) =='
WITH seen AS (
  SELECT e.provider_id, e.department_id, min(e.admission_date) AS first_seen, max(e.admission_date) AS last_seen, count(*) AS n
    FROM encounters e WHERE e.department_id IS NOT NULL GROUP BY 1, 2)
SELECT (SELECT count(*) FROM providers)                                          AS providers_total,
       count(DISTINCT s.provider_id)                                             AS providers_seen_after_upgrade,
       count(DISTINCT s.provider_id) FILTER (WHERE s.provider_id IN
             (SELECT provider_id FROM seen GROUP BY 1 HAVING count(*) > 1))      AS providers_seen_in_2plus_departments,
       (SELECT count(*) FROM providers p WHERE NOT EXISTS
             (SELECT 1 FROM seen s2 WHERE s2.provider_id = p.provider_id))       AS providers_never_seen_after_upgrade
  FROM seen s JOIN providers p ON p.provider_id = s.provider_id;
SELECT count(*) AS providers_whose_latest_seen_dept_differs_from_current
  FROM providers p
  JOIN LATERAL (SELECT e.department_id FROM encounters e
                 WHERE e.provider_id = p.provider_id AND e.department_id IS NOT NULL
                 ORDER BY e.admission_date DESC, e.encounter_id DESC LIMIT 1) last ON true
 WHERE last.department_id IS DISTINCT FROM p.department_id;
