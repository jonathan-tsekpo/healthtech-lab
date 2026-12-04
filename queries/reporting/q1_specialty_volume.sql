-- Q1 (reporting layer): encounters and distinct patients by specialty, month and visit type.
-- Read straight from the pre-computed monthly table.
SELECT s.specialty_name, a.admission_month AS month, a.visit_type, a.encounters, a.distinct_patients
  FROM reporting.agg_specialty_month a
  JOIN reporting.dim_specialty s ON s.specialty_sk = a.specialty_sk
 ORDER BY 2, 1, 3;
