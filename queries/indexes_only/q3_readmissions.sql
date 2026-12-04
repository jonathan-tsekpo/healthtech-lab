-- Q3 (indexes-only test: copy of clinical tables + indexes): Which specialties keep readmitting patients?
-- Brief's definition taken literally: a discharge followed by a new encounter
-- for the same patient within 30 days. Attributed to the discharging encounter's specialty.
WITH ordered AS (
  SELECT e.encounter_id, e.patient_id, e.specialty_id, e.admission_date, e.discharge_date,
         lead(e.admission_date) OVER (PARTITION BY e.patient_id
                                      ORDER BY e.admission_date, e.encounter_id) AS next_admission
    FROM idx_test.encounters e
)
SELECT s.specialty_name,
       count(*) FILTER (WHERE o.discharge_date IS NOT NULL) AS discharges,
       count(*) FILTER (WHERE o.discharge_date IS NOT NULL
                          AND o.next_admission BETWEEN o.discharge_date AND o.discharge_date + 30) AS readmissions,
       round(100.0 * count(*) FILTER (WHERE o.discharge_date IS NOT NULL
                          AND o.next_admission BETWEEN o.discharge_date AND o.discharge_date + 30)
             / nullif(count(*) FILTER (WHERE o.discharge_date IS NOT NULL), 0), 2) AS readmission_rate_pct
  FROM ordered o
  LEFT JOIN idx_test.specialties s ON s.specialty_id = o.specialty_id
 GROUP BY 1
 ORDER BY readmission_rate_pct DESC NULLS LAST;
