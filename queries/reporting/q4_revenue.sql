-- Q4 (reporting layer): charged and paid by specialty by month.
-- Output column `month` matches the as-is query (queries/source/q4_revenue.sql), so before/after outputs line up.
-- Bills with no matching encounter (311 in the sample) are excluded here too, as in the as-is query;
-- their charge is counted separately in reporting.refresh_log (orphan_bill_charge).
SELECT s.specialty_name, a.admission_month AS month, sum(a.charge_amount) AS charged, sum(a.paid_amount) AS paid
  FROM reporting.agg_specialty_month a
  JOIN reporting.dim_specialty s ON s.specialty_sk = a.specialty_sk
 GROUP BY 1, 2
 ORDER BY 2, 1;
