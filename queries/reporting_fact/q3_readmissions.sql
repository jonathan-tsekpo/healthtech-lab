-- Q3 (reporting layer, fact table only): readmission flag was computed at load time.
SELECT s.specialty_name,
       count(*) FILTER (WHERE f.discharge_date IS NOT NULL) AS discharges,
       count(*) FILTER (WHERE f.readmitted_within_30d)      AS readmissions,
       round(100.0 * count(*) FILTER (WHERE f.readmitted_within_30d)
             / nullif(count(*) FILTER (WHERE f.discharge_date IS NOT NULL), 0), 2) AS readmission_rate_pct
  FROM reporting.fact_encounter f
  JOIN reporting.dim_specialty s ON s.specialty_sk = f.specialty_sk
 GROUP BY 1
 ORDER BY readmission_rate_pct DESC NULLS LAST;
