-- Q2 (reporting layer): most common diagnosis + procedure pairs (count of encounters with both).
SELECT icd10_code, cpt_code, encounters_with_both
  FROM reporting.agg_dx_px_pairs
 ORDER BY encounters_with_both DESC, 1, 2
 LIMIT 25;
