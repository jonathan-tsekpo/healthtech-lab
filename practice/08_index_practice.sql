-- 08_index_practice.sql : Learning Path topic 8, core practice.
-- 100,000 invented rows; a query filtering on column b only; index tried both ways.
--
--   docker compose exec db psql -U healthtech -d healthtech -f practice/08_index_practice.sql

\set ON_ERROR_STOP on
\pset footer off
DROP SCHEMA IF EXISTS practice_idx CASCADE;
CREATE SCHEMA practice_idx;
SET search_path TO practice_idx;

-- a has 100 different values, b has 5,000; filler makes rows a realistic width
CREATE TABLE t AS
SELECT i AS id, i % 100 AS a, i % 5000 AS b, md5(i::text) AS filler
  FROM generate_series(1, 100000) AS i;
ANALYZE t;

\echo
\echo ===== 1. NO INDEX: filter on b =====
EXPLAIN (ANALYZE, COSTS OFF) SELECT count(*) FROM t WHERE b = 42;

\echo
\echo ===== 2. INDEX ON (a, b): b is SECOND =====
CREATE INDEX t_a_b ON t (a, b);
EXPLAIN (ANALYZE, COSTS OFF) SELECT count(*) FROM t WHERE b = 42;

\echo
\echo ===== 3. INDEX ON (b, a): b is FIRST =====
DROP INDEX t_a_b;
CREATE INDEX t_b_a ON t (b, a);
EXPLAIN (ANALYZE, COSTS OFF) SELECT count(*) FROM t WHERE b = 42;

\echo
\echo ===== What the index cost in disk space =====
SELECT pg_size_pretty(pg_relation_size('t'))     AS table_size,
       pg_size_pretty(pg_relation_size('t_b_a')) AS index_size;
