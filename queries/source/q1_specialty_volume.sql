-- Q1 (clinical schema, as-is): How busy is each specialty, month by month?
-- Encounters and distinct patients by specialty, month and visit type.
-- Specialty taken from encounters.specialty_id (the front end's copy): 0 empty ids and 0 orphans
-- in results/relationship_checks.txt (columns empty_id and orphans).
SELECT s.specialty_name,
       date_trunc('month', e.admission_date)::date AS month,
       e.visit_type,
       count(*)                    AS encounters,
       count(DISTINCT e.patient_id) AS distinct_patients
  FROM clinical.encounters e
  LEFT JOIN clinical.specialties s ON s.specialty_id = e.specialty_id
 GROUP BY 1, 2, 3
 ORDER BY 2, 1, 3;
