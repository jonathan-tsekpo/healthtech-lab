-- Q3 (reporting layer): readmission rate by specialty, two definitions side by side.
--   literal = the brief's rule (discharge, then any new encounter within 30 days)
--   strict  = inpatient stay -> unplanned inpatient return within 30 days, excluding same-day
--             transfers, deaths, transfers out and the last 30 days of the extract (02_refresh.sql)
-- Counts are summed across months first; rates are computed after summing, never averaged.
SELECT s.specialty_name,
       sum(a.discharges)          AS discharges_literal,
       sum(a.readmissions)        AS readmissions_literal,
       round(100.0 * sum(a.readmissions) / nullif(sum(a.discharges), 0), 2)               AS rate_literal_pct,
       sum(a.strict_discharges)   AS discharges_strict,
       sum(a.strict_readmissions) AS readmissions_strict,
       round(100.0 * sum(a.strict_readmissions) / nullif(sum(a.strict_discharges), 0), 2) AS rate_strict_pct
  FROM reporting.agg_specialty_month a
  JOIN reporting.dim_specialty s ON s.specialty_sk = a.specialty_sk
 GROUP BY 1
 ORDER BY rate_strict_pct DESC NULLS LAST;