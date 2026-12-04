-- Q4 (indexes-only test: copy of clinical tables + indexes): Where does the money come from?
-- Revenue (charged and paid) by specialty by month, from billing.
-- Month = the encounter's admission month. Bills with no matching encounter drop out of this join.
SELECT s.specialty_name,
       date_trunc('month', e.admission_date)::date AS month,
       sum(b.charge_amount) AS charged,
       sum(b.paid_amount)   AS paid
  FROM idx_test.billing b
  JOIN idx_test.encounters e ON e.encounter_id = b.encounter_id
  LEFT JOIN idx_test.specialties s ON s.specialty_id = e.specialty_id
 GROUP BY 1, 2
 ORDER BY 2, 1;
