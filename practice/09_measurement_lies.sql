-- 09_measurement_lies.sql : Learning Path topic 9 continued, core practice.
-- Shows how count(*) can delete the work you are timing, and how LIMIT changes the plan.
--
--   docker compose exec db psql -U healthtech -d healthtech -f practice/09_measurement_lies.sql

\set ON_ERROR_STOP on
\pset footer off
DROP SCHEMA IF EXISTS practice_lies CASCADE;
CREATE SCHEMA practice_lies;
SET search_path TO practice_lies;

-- 5,000 invented "visits", 200 invented "patients"; NO index on patient_id
CREATE TABLE visits AS
SELECT i AS visit_id, (i % 200) AS patient_id, DATE '2025-01-01' + (i % 365) AS visit_date
  FROM generate_series(1, 5000) AS i;
ANALYZE visits;

-- The "report": every visit, plus how many visits that patient has in total.
-- The second column is a correlated subquery: expensive, it runs once per row.

\echo
\echo ===== LIE 1a: the plan when wrapped in count(*) -- look for a SubPlan line =====
EXPLAIN (COSTS OFF)
SELECT count(*) FROM (
  SELECT v.visit_id,
         (SELECT count(*) FROM visits v2 WHERE v2.patient_id = v.patient_id) AS visits_for_patient
    FROM visits v
) q;

\echo
\echo ===== LIE 1b: the plan of the REAL report -- the SubPlan is back =====
EXPLAIN (COSTS OFF)
SELECT v.visit_id,
       (SELECT count(*) FROM visits v2 WHERE v2.patient_id = v.patient_id) AS visits_for_patient
  FROM visits v;

\echo
\echo ===== TIMINGS: wrapped vs honest (honest run sends output nowhere) =====
\timing on
\echo -- wrapped in count(*):
SELECT count(*) FROM (
  SELECT v.visit_id,
         (SELECT count(*) FROM visits v2 WHERE v2.patient_id = v.patient_id) AS visits_for_patient
    FROM visits v
) q;
\echo -- the real report, output discarded:
\o /dev/null
SELECT v.visit_id,
       (SELECT count(*) FROM visits v2 WHERE v2.patient_id = v.patient_id) AS visits_for_patient
  FROM visits v;
\o
\timing off

\echo
\echo ===== LIE 2: same question, with and without LIMIT -- compare the join types =====
CREATE TABLE patients AS SELECT p AS patient_id, 'P' || p AS name FROM generate_series(1, 200) p;
ALTER TABLE patients ADD PRIMARY KEY (patient_id);
ANALYZE patients;
\echo -- without LIMIT:
EXPLAIN (COSTS OFF)
SELECT p.patient_id, p.name FROM patients p
 WHERE EXISTS (SELECT 1 FROM visits v WHERE v.patient_id = p.patient_id AND v.visit_date > DATE '2025-12-25')
 ORDER BY p.patient_id;
\echo -- with LIMIT 5:
EXPLAIN (COSTS OFF)
SELECT p.patient_id, p.name FROM patients p
 WHERE EXISTS (SELECT 1 FROM visits v WHERE v.patient_id = p.patient_id AND v.visit_date > DATE '2025-12-25')
 ORDER BY p.patient_id LIMIT 5;
