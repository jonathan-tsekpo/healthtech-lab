-- 02_refresh.sql - load / refresh the reporting layer from the clinical schema.
--
--   docker compose exec -T db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f reporting/02_refresh.sql
--
-- Design (see decisions/ADR-003-what-is-precomputed.md and decisions/ADR-005-refresh-idempotent-locked.md):
--   * Only ONE refresh at a time: an advisory lock is taken first; a second run
--     finds it held, logs "skipped" and exits without touching anything.
--   * Everything that changes report data happens in ONE transaction, so a reader
--     sees the old layer or the new one, never half of each.
--   * Safe to re-run (idempotent): dimensions are upserted, the provider
--     dimension uses the Type 2 load, facts/bridges/aggregates are rebuilt.
--   * Lock order is always: dimensions -> fact -> bridges -> aggregates.
--   * The clinical schema is only read.

\set ON_ERROR_STOP on
\pset footer off
SET search_path TO reporting;

SELECT pg_try_advisory_lock(4201) AS got_lock \gset
\if :got_lock

INSERT INTO refresh_log (status, message) VALUES ('running', 'refresh started') RETURNING run_id \gset

BEGIN;

-- ---------------- 1. dimensions ----------------
-- calendar: every day the data touches, plus a margin
INSERT INTO dim_date (date_key, month_start, year, quarter, month, month_name)
SELECT d::date, date_trunc('month', d)::date, extract(year FROM d)::int, extract(quarter FROM d)::int,
       extract(month FROM d)::int, to_char(d, 'Mon')
  FROM generate_series((SELECT min(admission_date) - 31 FROM clinical.encounters),
                       (SELECT greatest(max(admission_date), max(discharge_date)) + 62 FROM clinical.encounters),
                       interval '1 day') AS d
ON CONFLICT (date_key) DO NOTHING;

-- specialty and department: Type 1 (names are corrected in place)
INSERT INTO dim_specialty (specialty_id, specialty_name)
SELECT specialty_id, coalesce(trim(specialty_name), 'Unnamed') FROM clinical.specialties
ON CONFLICT (specialty_id) DO UPDATE SET specialty_name = EXCLUDED.specialty_name;

INSERT INTO dim_department (department_id, department_name, hospital_id, hospital_name)
SELECT department_id, coalesce(trim(department_name), 'Unnamed'), hospital_id, trim(hospital_name)
  FROM clinical.departments
ON CONFLICT (department_id) DO UPDATE
   SET department_name = EXCLUDED.department_name, hospital_id = EXCLUDED.hospital_id,
       hospital_name = EXCLUDED.hospital_name;

-- patient: cleaned sex codes
INSERT INTO dim_patient (patient_id, sex, city, region, birth_year)
SELECT patient_id,
       CASE WHEN lower(trim(sex)) IN ('f', 'female') THEN 'F'
            WHEN lower(trim(sex)) IN ('m', 'male')   THEN 'M'
            ELSE 'Unknown' END,
       trim(city), trim(region), extract(year FROM date_of_birth)::int
  FROM clinical.patients
ON CONFLICT (patient_id) DO UPDATE
   SET sex = EXCLUDED.sex, city = EXCLUDED.city, region = EXCLUDED.region, birth_year = EXCLUDED.birth_year;

-- diagnosis / procedure codes: cleaned; most common description per code
INSERT INTO dim_diagnosis (icd10_code, icd10_description)
SELECT upper(trim(icd10_code)), mode() WITHIN GROUP (ORDER BY icd10_description)
  FROM clinical.diagnoses WHERE nullif(trim(icd10_code), '') IS NOT NULL
 GROUP BY 1
ON CONFLICT (icd10_code) DO UPDATE SET icd10_description = EXCLUDED.icd10_description;

INSERT INTO dim_procedure (cpt_code, cpt_description)
SELECT trim(cpt_code), mode() WITHIN GROUP (ORDER BY cpt_description)
  FROM clinical.procedures WHERE nullif(trim(cpt_code), '') IS NOT NULL
 GROUP BY 1
ON CONFLICT (cpt_code) DO UPDATE SET cpt_description = EXCLUDED.cpt_description;

-- ---------------- 2. provider dimension (Type 2) ----------------
-- staging: today's provider list from the clinical system, with names attached
CREATE TEMP TABLE staging_provider ON COMMIT DROP AS
SELECT p.provider_id, p.full_name, p.specialty_id, s.specialty_name, p.department_id, d.department_name
  FROM clinical.providers p
  LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
  LEFT JOIN clinical.departments d ON d.department_id = p.department_id;

SELECT NOT EXISTS (SELECT 1 FROM dim_provider WHERE provider_id <> -1) AS first_load \gset

\if :first_load
  -- FIRST LOAD: recover as much past history as the source allows.
  -- encounters.department_id exists only after a system upgrade. For each provider,
  -- take the department they worked in each day (most common that day), group runs
  -- of the same department into periods, and make one version per period.
  -- The first period is stretched back to 1900 (assumption: same department before the
  -- upgrade). If today's department differs from the last one seen, a final version starts
  -- the day after the last sighting. Providers never seen after the upgrade get one version.
  WITH daily AS (
    SELECT e.provider_id, e.admission_date AS d, mode() WITHIN GROUP (ORDER BY e.department_id) AS dept
      FROM clinical.encounters e
     WHERE e.department_id IS NOT NULL
       AND EXISTS (SELECT 1 FROM clinical.providers p WHERE p.provider_id = e.provider_id)
     GROUP BY 1, 2),
  marked AS (
    SELECT *, CASE WHEN dept IS DISTINCT FROM lag(dept) OVER (PARTITION BY provider_id ORDER BY d) THEN 1 ELSE 0 END AS chg
      FROM daily),
  grouped AS (
    SELECT *, sum(chg) OVER (PARTITION BY provider_id ORDER BY d) AS period FROM marked),
  periods AS (
    SELECT provider_id, period, dept, min(d) AS first_seen, max(d) AS last_seen
      FROM grouped GROUP BY 1, 2, 3),
  versions AS (
    SELECT p.*,
           CASE WHEN period = min(period) OVER (PARTITION BY provider_id) THEN DATE '1900-01-01' ELSE first_seen END AS v_from,
           lead(first_seen) OVER (PARTITION BY provider_id ORDER BY period) - 1 AS v_to_next,
           period = max(period) OVER (PARTITION BY provider_id) AS is_last,
           period = min(period) OVER (PARTITION BY provider_id) AS is_first
      FROM periods p)
  INSERT INTO dim_provider (provider_id, full_name, specialty_id, specialty_name, department_id, department_name,
                            valid_from, valid_to, is_current, history_source)
  -- recovered periods
  SELECT v.provider_id, s.full_name, s.specialty_id, s.specialty_name, v.dept, d.department_name,
         v.v_from,
         CASE WHEN NOT v.is_last THEN v.v_to_next
              WHEN v.dept IS NOT DISTINCT FROM s.department_id THEN DATE '9999-12-31'
              ELSE v.last_seen END,
         v.is_last AND v.dept IS NOT DISTINCT FROM s.department_id,
         CASE WHEN v.is_first THEN 'recovered_from_encounters; before upgrade assumed same'
              ELSE 'recovered_from_encounters' END
    FROM versions v
    JOIN staging_provider s ON s.provider_id = v.provider_id
    LEFT JOIN clinical.departments d ON d.department_id = v.dept
  UNION ALL
  -- today's department, where it differs from the last one seen in encounters
  SELECT v.provider_id, s.full_name, s.specialty_id, s.specialty_name, s.department_id, s.department_name,
         v.last_seen + 1, DATE '9999-12-31', true, 'current_from_source; start date unknown, set after last sighting'
    FROM versions v
    JOIN staging_provider s ON s.provider_id = v.provider_id
   WHERE v.is_last AND v.dept IS DISTINCT FROM s.department_id
  UNION ALL
  -- providers with no encounters after the upgrade: no history to recover
  SELECT s.provider_id, s.full_name, s.specialty_id, s.specialty_name, s.department_id, s.department_name,
         DATE '1900-01-01', DATE '9999-12-31', true, 'current_only_no_history'
    FROM staging_provider s
   WHERE NOT EXISTS (SELECT 1 FROM versions v WHERE v.provider_id = s.provider_id);
\else
  -- LATER LOADS: standard Type 2 change (Learning Path 6.1), dated today.
  UPDATE dim_provider d
     SET valid_to = current_date - 1, is_current = false
    FROM staging_provider s
   WHERE d.provider_id = s.provider_id AND d.is_current
     AND d.department_id IS DISTINCT FROM s.department_id;

  INSERT INTO dim_provider (provider_id, full_name, specialty_id, specialty_name, department_id, department_name,
                            valid_from, history_source)
  SELECT s.provider_id, s.full_name, s.specialty_id, s.specialty_name, s.department_id, s.department_name,
         current_date, 'tracked_by_refresh'
    FROM staging_provider s
    LEFT JOIN dim_provider d ON d.provider_id = s.provider_id AND d.is_current
   WHERE d.provider_sk IS NULL;
\endif

-- ---------------- 3. fact table: rebuilt (one row per encounter) ----------------
DELETE FROM bridge_encounter_diagnosis;
DELETE FROM bridge_encounter_procedure;
DELETE FROM fact_encounter;

WITH bills AS (
  SELECT encounter_id, count(*) AS n, coalesce(sum(charge_amount), 0) AS charge, coalesce(sum(paid_amount), 0) AS paid
    FROM clinical.billing GROUP BY 1),
ordered AS (
  SELECT e.*,
         lead(e.admission_date) OVER (PARTITION BY e.patient_id ORDER BY e.admission_date, e.encounter_id) AS next_adm
    FROM clinical.encounters e),
inpatient_next AS (                      -- next INPATIENT admission of the same patient
  SELECT e.encounter_id,
         lead(e.admission_date) OVER (PARTITION BY e.patient_id ORDER BY e.admission_date, e.encounter_id) AS next_ip
    FROM clinical.encounters e
   WHERE lower(trim(e.visit_type)) = 'inpatient'),
extract_end AS (SELECT max(admission_date) AS last_admission FROM clinical.encounters)
INSERT INTO fact_encounter
SELECT o.encounter_id,
       o.patient_id,
       pt.patient_id IS NOT NULL,
       coalesce(dp.provider_sk, -1),
       coalesce(ds.specialty_sk, -1),
       coalesce(dd.department_sk, -1),
       o.admission_date,
       date_trunc('month', o.admission_date)::date,
       o.discharge_date,
       coalesce(nullif(lower(trim(o.visit_type)), ''), 'unknown'),
       o.discharge_date - o.admission_date,
       coalesce(b.n, 0), coalesce(b.charge, 0), coalesce(b.paid, 0),
       o.next_adm,
       coalesce(o.discharge_date IS NOT NULL AND o.next_adm BETWEEN o.discharge_date AND o.discharge_date + 30, false),
       coalesce(o.discharge_date IS NOT NULL AND o.next_adm = o.discharge_date, false),
       ip.next_ip,
       -- STRICTER READMISSION RATE (ADR-003, data_findings.md F-01). Counts as a discharge when: inpatient stay, discharge
       -- not before admission, patient exists, not expired or transferred, and discharged at least
       -- 30 days before the end of the extract (so a return could be observed).
       (lower(trim(o.visit_type)) = 'inpatient'
        AND o.discharge_date IS NOT NULL AND o.discharge_date >= o.admission_date
        AND pt.patient_id IS NOT NULL
        AND coalesce(o.discharge_disposition, '') NOT IN ('expired', 'transferred')
        AND o.discharge_date <= x.last_admission - 30),
       -- Counts as a readmission when: the next INPATIENT admission starts after the discharge day
       -- (same-day transfers excluded) and within 30 days, and the stay was not a planned readmission.
       coalesce(lower(trim(o.visit_type)) = 'inpatient'
        AND o.discharge_date IS NOT NULL AND o.discharge_date >= o.admission_date
        AND pt.patient_id IS NOT NULL
        AND coalesce(o.discharge_disposition, '') NOT IN ('expired', 'transferred', 'planned_readmission')
        AND o.discharge_date <= x.last_admission - 30
        AND ip.next_ip > o.discharge_date AND ip.next_ip <= o.discharge_date + 30, false)
  FROM ordered o
  CROSS JOIN extract_end x
  LEFT JOIN clinical.patients pt ON pt.patient_id = o.patient_id
  LEFT JOIN inpatient_next ip    ON ip.encounter_id = o.encounter_id
  LEFT JOIN bills b           ON b.encounter_id = o.encounter_id
  LEFT JOIN dim_specialty ds  ON ds.specialty_id = o.specialty_id
  LEFT JOIN dim_department dd ON dd.department_id = o.department_id
  LEFT JOIN dim_provider dp   ON dp.provider_id = o.provider_id
                             AND o.admission_date BETWEEN dp.valid_from AND dp.valid_to;   -- the version valid THAT day

-- ---------------- 4. bridges ----------------
INSERT INTO bridge_encounter_diagnosis (encounter_id, icd10_code, is_primary)
SELECT d.encounter_id, upper(trim(d.icd10_code)), bool_or(coalesce(d.is_primary, false))
  FROM clinical.diagnoses d
 WHERE nullif(trim(d.icd10_code), '') IS NOT NULL
   AND EXISTS (SELECT 1 FROM fact_encounter f WHERE f.encounter_id = d.encounter_id)
 GROUP BY 1, 2;

INSERT INTO bridge_encounter_procedure (encounter_id, cpt_code)
SELECT DISTINCT p.encounter_id, trim(p.cpt_code)
  FROM clinical.procedures p
 WHERE nullif(trim(p.cpt_code), '') IS NOT NULL
   AND EXISTS (SELECT 1 FROM fact_encounter f WHERE f.encounter_id = p.encounter_id);

-- ---------------- 5. pre-computed answers ----------------
DELETE FROM agg_specialty_month;
INSERT INTO agg_specialty_month
SELECT specialty_sk, admission_month, visit_type,
       count(*), count(DISTINCT patient_id),
       count(*) FILTER (WHERE discharge_date IS NOT NULL),
       count(*) FILTER (WHERE readmitted_within_30d),
       sum(charge_amount), sum(paid_amount),
       count(*) FILTER (WHERE strict_index),
       count(*) FILTER (WHERE readmitted_strict)
  FROM fact_encounter
 GROUP BY 1, 2, 3;

DELETE FROM agg_dx_px_pairs;
INSERT INTO agg_dx_px_pairs
SELECT d.icd10_code, p.cpt_code, count(*)          -- bridges are distinct per encounter, so count(*) = encounters
  FROM bridge_encounter_diagnosis d
  JOIN bridge_encounter_procedure p ON p.encounter_id = d.encounter_id
 GROUP BY 1, 2;

-- ---------------- 6. reconcile and log ----------------
UPDATE refresh_log SET
  finished_at           = clock_timestamp(),
  status                = 'succeeded',
  source_encounters     = (SELECT count(*) FROM clinical.encounters),
  fact_rows             = (SELECT count(*) FROM fact_encounter),
  source_charge         = (SELECT sum(charge_amount) FROM clinical.billing),
  fact_charge           = (SELECT sum(charge_amount) FROM fact_encounter),
  orphan_bills_excluded = (SELECT count(*) FROM clinical.billing b
                            WHERE NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = b.encounter_id)),
  orphan_bill_charge    = (SELECT coalesce(sum(charge_amount), 0) FROM clinical.billing b
                            WHERE NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = b.encounter_id)),
  provider_versions     = (SELECT count(*) FROM dim_provider WHERE provider_id <> -1),
  message               = 'refresh completed'
 WHERE run_id = :run_id;

COMMIT;

SELECT pg_advisory_unlock(4201) AS lock_released \gset
-- Clean-up after the rebuild (see ADR-005). The rebuild leaves every old fact row behind as a dead
-- row, so VACUUM is needed every night. PARALLEL 0: a parallel vacuum keeps its list of dead rows in
-- shared memory sized by maintenance_work_mem (64 MB), which does not fit Docker's default 64 MB
-- /dev/shm and failed at x12 ("could not resize shared memory segment"). On a 1-CPU server parallel
-- workers gain little, so they are switched off here rather than raising the container's limits.
VACUUM (PARALLEL 0, ANALYZE) reporting.fact_encounter;
VACUUM (PARALLEL 0, ANALYZE) reporting.bridge_encounter_diagnosis;
VACUUM (PARALLEL 0, ANALYZE) reporting.bridge_encounter_procedure;
ANALYZE reporting.agg_specialty_month;
ANALYZE reporting.agg_dx_px_pairs;
ANALYZE reporting.dim_provider;

SELECT run_id, status, source_encounters, fact_rows, source_charge, fact_charge,
       orphan_bills_excluded, orphan_bill_charge, provider_versions,
       finished_at - started_at AS duration
  FROM refresh_log WHERE run_id = :run_id;

\else
\echo 'Another refresh is already running. This run exits without changing anything.'
INSERT INTO reporting.refresh_log (status, finished_at, message)
VALUES ('skipped', now(), 'another refresh held the lock');
\endif