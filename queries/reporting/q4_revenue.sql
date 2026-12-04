-- Q4 (reporting layer): charged and paid by specialty by month.
SELECT s.specialty_name, a.admission_month AS month, sum(a.charge_amount) AS charged, sum(a.paid_amount) AS paid
  FROM reporting.agg_specialty_month a
  JOIN reporting.dim_specialty s ON s.specialty_sk = a.specialty_sk
 GROUP BY 1, 2
 ORDER BY 2, 1;
