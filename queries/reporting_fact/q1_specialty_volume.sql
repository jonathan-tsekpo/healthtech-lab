-- Q1 (reporting layer, fact table only - no pre-computed table): for the "what did pre-computing buy" comparison.
SELECT s.specialty_name, f.admission_month AS month, f.visit_type,
       count(*) AS encounters, count(DISTINCT f.patient_id) AS distinct_patients
  FROM reporting.fact_encounter f
  JOIN reporting.dim_specialty s ON s.specialty_sk = f.specialty_sk
 GROUP BY 1, 2, 3
 ORDER BY 2, 1, 3;
