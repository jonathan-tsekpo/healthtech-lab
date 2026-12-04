-- Q4 (reporting layer, fact table only).
SELECT s.specialty_name, f.admission_month AS month, sum(f.charge_amount) AS charged, sum(f.paid_amount) AS paid
  FROM reporting.fact_encounter f
  JOIN reporting.dim_specialty s ON s.specialty_sk = f.specialty_sk
 GROUP BY 1, 2
 ORDER BY 2, 1;
