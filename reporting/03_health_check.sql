-- 03_health_check.sql - IMPROVEMENT BEYOND THE BRIEF: "can I trust this morning's numbers?"
-- One query an analyst (or a scheduled job) runs before a meeting. It answers in plain words:
-- did the last refresh finish, how old are the numbers, do the totals reconcile with the
-- clinical system, and is a refresh stuck.
--
--   docker compose exec -T db psql -U healthtech -d healthtech_x4 -f reporting/03_health_check.sql

\pset footer off
WITH last_ok AS (
  SELECT * FROM reporting.refresh_log WHERE status = 'succeeded' ORDER BY run_id DESC LIMIT 1),
stuck AS (
  SELECT count(*) AS n FROM reporting.refresh_log
   WHERE status = 'running' AND started_at < now() - interval '2 hours'),
live AS (
  SELECT (SELECT count(*) FROM clinical.encounters)   AS source_encounters_now,
         (SELECT count(*) FROM reporting.fact_encounter) AS report_encounters)
SELECT
  CASE
    WHEN (SELECT count(*) FROM last_ok) = 0                         THEN 'RED: no successful refresh on record'
    WHEN (SELECT n FROM stuck) > 0                                  THEN 'RED: a refresh started over 2 hours ago and never finished'
    WHEN (SELECT fact_rows FROM last_ok) <> (SELECT source_encounters FROM last_ok) THEN 'RED: last refresh lost encounters'
    WHEN abs((SELECT source_charge - fact_charge - orphan_bill_charge FROM last_ok)) > 0.01 THEN 'RED: money does not reconcile'
    -- AMBER comes after every RED check, so stale numbers that also fail to reconcile show RED
    WHEN (SELECT finished_at FROM last_ok) < now() - interval '26 hours' THEN 'AMBER: numbers are more than a day old'
    ELSE 'GREEN: numbers are current and reconcile with the clinical system'
  END                                                                 AS status,
  (SELECT finished_at FROM last_ok)                                   AS last_successful_refresh,
  round(extract(epoch FROM now() - (SELECT finished_at FROM last_ok)) / 3600, 1) AS hours_old,
  (SELECT fact_rows FROM last_ok)                                     AS encounters_in_reports,
  (SELECT source_encounters_now - report_encounters FROM live)        AS new_encounters_since_refresh,
  (SELECT orphan_bills_excluded FROM last_ok)                         AS bills_with_no_visit_excluded,
  (SELECT orphan_bill_charge FROM last_ok)                            AS charge_on_those_bills,
  (SELECT count(*) FROM reporting.refresh_log WHERE status = 'skipped'
      AND started_at > now() - interval '7 days')                     AS refreshes_skipped_last_7_days;

SELECT run_id, status, started_at, finished_at - started_at AS duration, fact_rows, message
  FROM reporting.refresh_log ORDER BY run_id DESC LIMIT 5;
