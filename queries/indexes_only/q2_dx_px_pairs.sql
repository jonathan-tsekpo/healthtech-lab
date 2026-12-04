-- Q2 (indexes-only test: copy of clinical tables + indexes): What conditions and treatments go together?
-- Most common diagnosis + procedure pairs network-wide, counted as encounters that had both.
-- (The top-25 cut is part of the report itself, not a sampling shortcut.)
SELECT d.icd10_code, p.cpt_code,
       count(DISTINCT d.encounter_id) AS encounters_with_both
  FROM idx_test.diagnoses d
  JOIN idx_test.procedures p ON p.encounter_id = d.encounter_id
 GROUP BY 1, 2
 ORDER BY encounters_with_both DESC, 1, 2
 LIMIT 25;
