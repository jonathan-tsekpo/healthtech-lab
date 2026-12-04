-- indexes_only_test.sql - benchmark harness: "would adding indexes alone have been enough?"
-- Not part of the reporting layer. Builds a COPY of the clinical tables in schema idx_test and
-- indexes the copy. The clinical schema itself is never altered.
--
--   docker compose exec -T db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f bench/indexes_only_test.sql
--   python tools/measure.py --db healthtech_x4 --label "x4 (default)" "queries/indexes_only/*.sql"

-- Guard: the script drops and rebuilds schema idx_test, so it runs only on the scaled test databases.
SELECT current_database() IN ('healthtech_x4', 'healthtech_x12') AS is_test_db \gset
\if :is_test_db
\else
  \echo 'Refusing to run: bench/indexes_only_test.sql is for healthtech_x4 or healthtech_x12 only.'
  \quit
\endif

\timing on
DROP SCHEMA IF EXISTS idx_test CASCADE;
CREATE SCHEMA idx_test;
CREATE TABLE idx_test.specialties AS SELECT * FROM clinical.specialties;
CREATE TABLE idx_test.encounters  AS SELECT * FROM clinical.encounters;
CREATE TABLE idx_test.diagnoses   AS SELECT * FROM clinical.diagnoses;
CREATE TABLE idx_test.procedures  AS SELECT * FROM clinical.procedures;
CREATE TABLE idx_test.billing     AS SELECT * FROM clinical.billing;
ALTER TABLE idx_test.specialties ADD PRIMARY KEY (specialty_id);
ALTER TABLE idx_test.encounters  ADD PRIMARY KEY (encounter_id);

-- The indexes a DBA would add for these four reports.

-- Q1: volume by specialty and month
CREATE INDEX ON idx_test.encounters (specialty_id, admission_date) INCLUDE (visit_type, patient_id);

-- Q3: each patient's next admission
CREATE INDEX ON idx_test.encounters (patient_id, admission_date, encounter_id)
       INCLUDE (discharge_date, specialty_id);

-- Q2: diagnoses and procedures per encounter
CREATE INDEX ON idx_test.diagnoses  (encounter_id) INCLUDE (icd10_code);
CREATE INDEX ON idx_test.procedures (encounter_id) INCLUDE (cpt_code);

-- Q4: bills per encounter
CREATE INDEX ON idx_test.billing    (encounter_id) INCLUDE (charge_amount, paid_amount);

VACUUM ANALYZE idx_test.encounters;
VACUUM ANALYZE idx_test.diagnoses;
VACUUM ANALYZE idx_test.procedures;
VACUUM ANALYZE idx_test.billing;
ANALYZE idx_test.specialties;

SELECT pg_size_pretty(sum(pg_relation_size(i.indexrelid))) AS index_space_added
  FROM pg_index i JOIN pg_class c ON c.oid = i.indrelid JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'idx_test';
