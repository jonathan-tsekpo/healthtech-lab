-- 06_type2_practice.sql : Learning Path topic 6 continued, core practice.
-- Runs in its own "practice" schema. Your clinical data is not touched.
--
--   docker compose exec db psql -U healthtech -d healthtech -f practice/06_type2_practice.sql

\set ON_ERROR_STOP on
\pset footer off
DROP SCHEMA IF EXISTS practice CASCADE;
CREATE SCHEMA practice;
SET search_path TO practice;

CREATE TABLE dim_provider (
  provider_sk   bigserial PRIMARY KEY,
  provider_id   integer NOT NULL,
  full_name     text,
  department_id integer,
  valid_from    date NOT NULL,
  valid_to      date NOT NULL DEFAULT DATE '9999-12-31',
  is_current    boolean NOT NULL DEFAULT true
);
CREATE UNIQUE INDEX one_current_row ON dim_provider (provider_id) WHERE is_current;

CREATE TABLE staging_provider (provider_id integer, full_name text, department_id integer);

\echo
\echo ===== RUN 1 (1 Jan): first load, 4 invented providers =====
INSERT INTO staging_provider VALUES
  (7, 'Dr Asante', 10), (8, 'Dr Owusu', 10), (9, 'Dr Boateng', 20), (10, 'Dr Quaye', NULL);
\set as_of 2026-01-01
\ir type2_load.sql
SELECT * FROM dim_provider ORDER BY provider_id, valid_from;

\echo
\echo ===== RUN 2 (1 Jun): Dr Asante moves 10 -> 30, Dr Quaye gets a department, Dr Mensah is new =====
UPDATE staging_provider SET department_id = 30 WHERE provider_id = 7;
UPDATE staging_provider SET department_id = 20 WHERE provider_id = 10;   -- NULL -> 20: <> would miss this
INSERT INTO staging_provider VALUES (11, 'Dr Mensah', 30);
\set as_of 2026-06-01
\ir type2_load.sql
SELECT * FROM dim_provider ORDER BY provider_id, valid_from;

\echo
\echo ===== RUN 3 (2 Jun): nothing changed. Idempotence test: row count must not move =====
SELECT count(*) AS rows_before FROM dim_provider;
\set as_of 2026-06-02
\ir type2_load.sql
SELECT count(*) AS rows_after FROM dim_provider;

\echo
\echo ===== CHECK: versions meet with no gap and no overlap =====
SELECT provider_id, full_name, valid_to AS old_version_ends,
       lead(valid_from) OVER (PARTITION BY provider_id ORDER BY valid_from) AS next_version_starts,
       lead(valid_from) OVER (PARTITION BY provider_id ORDER BY valid_from) = valid_to + 1 AS meets_cleanly
  FROM dim_provider
 ORDER BY provider_id, valid_from;

\echo
\echo ===== POINT-IN-TIME LOOKUP: which Dr Asante version does a visit point at? =====
SELECT '2026-03-15' AS visit_date, provider_sk, department_id
  FROM dim_provider WHERE provider_id = 7 AND DATE '2026-03-15' BETWEEN valid_from AND valid_to
UNION ALL
SELECT '2026-07-15', provider_sk, department_id
  FROM dim_provider WHERE provider_id = 7 AND DATE '2026-07-15' BETWEEN valid_from AND valid_to;

\echo
\echo ===== BREAK IT 1: the safety lock refuses a second current row =====
\set ON_ERROR_STOP off
INSERT INTO dim_provider (provider_id, full_name, department_id, valid_from)
VALUES (7, 'Dr Asante', 40, DATE '2026-08-01');
\set ON_ERROR_STOP on

\echo
\echo ===== BREAK IT 2: remove the lock, make the same mistake, watch the count go wrong =====
SELECT department_id, count(*) AS current_providers_BEFORE
  FROM dim_provider WHERE is_current GROUP BY department_id ORDER BY department_id;
DROP INDEX one_current_row;
INSERT INTO dim_provider (provider_id, full_name, department_id, valid_from)
VALUES (7, 'Dr Asante', 40, DATE '2026-08-01');   -- new version added WITHOUT closing the old one
SELECT department_id, count(*) AS current_providers_AFTER
  FROM dim_provider WHERE is_current GROUP BY department_id ORDER BY department_id;
SELECT count(*) AS providers_counted, count(DISTINCT provider_id) AS real_providers
  FROM dim_provider WHERE is_current;
