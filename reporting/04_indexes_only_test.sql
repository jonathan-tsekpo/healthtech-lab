-- 04_indexes_only_test.sql - LO5: "would adding indexes alone have been enough?"
-- Builds a COPY of the clinical tables in schema idx_test and indexes the copy.
-- The clinical schema itself is never altered.
--
--   docker compose exec -T db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f reporting/04_indexes_only_test.sql
--   python tools/measure.py --db healthtech_x4 --label "x4 (default)" "queries/indexes_only/*.sql"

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

-- the indexes a DBA would add for these four reports
CREATE INDEX ON idx_test.encounters (specialty_id, admission_date) INCLUDE (visit_type, patient_id);  -- Q1
CREATE INDEX ON idx_test.encounters (patient_id, admission_date, encounter_id)
       INCLUDE (discharge_date, specialty_id);                                                       -- Q3
CREATE INDEX ON idx_test.diagnoses  (encounter_id) INCLUDE (icd10_code);                             -- Q2
CREATE INDEX ON idx_test.procedures (encounter_id) INCLUDE (cpt_code);                               -- Q2
CREATE INDEX ON idx_test.billing    (encounter_id) INCLUDE (charge_amount, paid_amount);             -- Q4
VACUUM ANALYZE idx_test.encounters;
VACUUM ANALYZE idx_test.diagnoses;
VACUUM ANALYZE idx_test.procedures;
VACUUM ANALYZE idx_test.billing;
ANALYZE idx_test.specialties;

SELECT pg_size_pretty(sum(pg_relation_size(i.indexrelid))) AS index_space_added
  FROM pg_index i JOIN pg_class c ON c.oid = i.indrelid JOIN pg_namespace n ON n.oid = c.relnamespace
 WHERE n.nspname = 'idx_test';
