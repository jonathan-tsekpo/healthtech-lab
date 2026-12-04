-- Q4 (reporting layer, fact table only).
-- Bills with no matching encounter (311 in the sample) are excluded here too, as in the as-is query;
-- their charge is counted separately in reporting.refresh_log (orphan_bill_charge).
SELECT s.specialty_name, f.admission_month AS month, sum(f.charge_amount) AS charged, sum(f.paid_amount) AS paid
  FROM reporting.fact_encounter f
  JOIN reporting.dim_specialty s ON s.specialty_sk = f.specialty_sk
 GROUP BY 1, 2
 ORDER BY 2, 1;
