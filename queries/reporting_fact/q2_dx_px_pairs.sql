-- Q2 (reporting layer, bridges only - no pre-computed table).
SELECT d.icd10_code, p.cpt_code, count(*) AS encounters_with_both
  FROM reporting.bridge_encounter_diagnosis d
  JOIN reporting.bridge_encounter_procedure p ON p.encounter_id = d.encounter_id
 GROUP BY 1, 2
 ORDER BY encounters_with_both DESC, 1, 2
 LIMIT 25;
