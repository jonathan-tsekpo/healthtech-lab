-- Q2 (reporting layer): most common diagnosis + procedure pairs (count of encounters with both).
SELECT p.icd10_code, p.cpt_code, p.encounters_with_both
  FROM reporting.agg_dx_px_pairs p
 ORDER BY p.encounters_with_both DESC, 1, 2
 LIMIT 25;
