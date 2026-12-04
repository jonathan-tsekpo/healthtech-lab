-- 10_refresh_practice.sql : Learning Path topic 10 continued, core practice (single-window part).
-- Shows a non-idempotent load doubling the totals, then the idempotent delete-and-reload.
-- Also creates the tables used in the two-window race exercise.
--
--   docker compose exec db psql -U healthtech -d healthtech -f practice/10_refresh_practice.sql

\set ON_ERROR_STOP on
\pset footer off
DROP SCHEMA IF EXISTS practice_refresh CASCADE;
CREATE SCHEMA practice_refresh;
SET search_path TO practice_refresh;

-- "source": 100 invented visits in March 2026 (stands in for clinical.encounters)
CREATE TABLE source_visits AS
SELECT i AS visit_id, DATE '2026-03-01' + (i % 31) AS admission_date, 100 AS charge
  FROM generate_series(1, 100) AS i;

-- "reporting layer" fact table (no unique key, on purpose)
CREATE TABLE fact_visits (visit_id int, admission_date date, charge int);

\echo
\echo ===== 1. NOT IDEMPOTENT: plain INSERT, run twice =====
INSERT INTO fact_visits SELECT * FROM source_visits WHERE admission_date >= DATE '2026-03-01';
SELECT count(*) AS rows_after_run_1, sum(charge) AS revenue FROM fact_visits;
INSERT INTO fact_visits SELECT * FROM source_visits WHERE admission_date >= DATE '2026-03-01';
SELECT count(*) AS rows_after_run_2, sum(charge) AS revenue_DOUBLED FROM fact_visits;

\echo
\echo ===== 2. IDEMPOTENT: delete the window and reload it, in one transaction, run 3 times =====
TRUNCATE fact_visits;
BEGIN;
DELETE FROM fact_visits WHERE admission_date >= DATE '2026-03-01' AND admission_date < DATE '2026-04-01';
INSERT INTO fact_visits SELECT * FROM source_visits
 WHERE admission_date >= DATE '2026-03-01' AND admission_date < DATE '2026-04-01';
COMMIT;
SELECT count(*) AS rows_after_run_1, sum(charge) AS revenue FROM fact_visits;
BEGIN;
DELETE FROM fact_visits WHERE admission_date >= DATE '2026-03-01' AND admission_date < DATE '2026-04-01';
INSERT INTO fact_visits SELECT * FROM source_visits
 WHERE admission_date >= DATE '2026-03-01' AND admission_date < DATE '2026-04-01';
COMMIT;
SELECT count(*) AS rows_after_run_2, sum(charge) AS revenue FROM fact_visits;
BEGIN;
DELETE FROM fact_visits WHERE admission_date >= DATE '2026-03-01' AND admission_date < DATE '2026-04-01';
INSERT INTO fact_visits SELECT * FROM source_visits
 WHERE admission_date >= DATE '2026-03-01' AND admission_date < DATE '2026-04-01';
COMMIT;
SELECT count(*) AS rows_after_run_3, sum(charge) AS revenue FROM fact_visits;

\echo
\echo Tables are ready for the two-window race exercise (100 rows in fact_visits now).
