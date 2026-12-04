-- 01_relationship_checks.sql
-- Tests every relationship line on the source ERD.
-- The clinical schema declares no foreign keys, so each line is a claim.
-- For each one: child rows, rows with an empty id, rows pointing at a parent
-- that does not exist (orphans).
--
-- How the reporting layer handles what this finds (reporting/02_refresh.sql):
--   * unknown provider_id (240 encounters): kept, linked to the "Unknown provider" row (provider_sk -1);
--   * unknown patient_id (95 encounters): kept, flagged patient_known = false, left out of readmission rates;
--   * empty department_id (57,434, all before the 2025-07-01 upgrade): kept, department_sk -1;
--   * bills with no encounter (311): left out of revenue, counted in refresh_log.
--
-- Run on the shipped sample (factor 1):
--   docker compose exec db psql -U healthtech -d healthtech -f diagnosis/01_relationship_checks.sql

SET search_path TO clinical, public;

SELECT 'encounters.patient_id -> patients'        AS relationship,
       count(*)                                    AS child_rows,
       count(*) FILTER (WHERE c.patient_id IS NULL) AS empty_id,
       count(*) FILTER (WHERE c.patient_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM patients p WHERE p.patient_id = c.patient_id)) AS orphans
FROM encounters c
UNION ALL
SELECT 'encounters.provider_id -> providers', count(*),
       count(*) FILTER (WHERE c.provider_id IS NULL),
       count(*) FILTER (WHERE c.provider_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM providers p WHERE p.provider_id = c.provider_id))
FROM encounters c
UNION ALL
SELECT 'encounters.department_id -> departments', count(*),
       count(*) FILTER (WHERE c.department_id IS NULL),
       count(*) FILTER (WHERE c.department_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM departments d WHERE d.department_id = c.department_id))
FROM encounters c
UNION ALL
SELECT 'encounters.specialty_id -> specialties', count(*),
       count(*) FILTER (WHERE c.specialty_id IS NULL),
       count(*) FILTER (WHERE c.specialty_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM specialties s WHERE s.specialty_id = c.specialty_id))
FROM encounters c
UNION ALL
SELECT 'providers.specialty_id -> specialties', count(*),
       count(*) FILTER (WHERE c.specialty_id IS NULL),
       count(*) FILTER (WHERE c.specialty_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM specialties s WHERE s.specialty_id = c.specialty_id))
FROM providers c
UNION ALL
SELECT 'providers.department_id -> departments', count(*),
       count(*) FILTER (WHERE c.department_id IS NULL),
       count(*) FILTER (WHERE c.department_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM departments d WHERE d.department_id = c.department_id))
FROM providers c
UNION ALL
SELECT 'diagnoses.encounter_id -> encounters', count(*),
       count(*) FILTER (WHERE c.encounter_id IS NULL),
       count(*) FILTER (WHERE c.encounter_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM encounters e WHERE e.encounter_id = c.encounter_id))
FROM diagnoses c
UNION ALL
SELECT 'procedures.encounter_id -> encounters', count(*),
       count(*) FILTER (WHERE c.encounter_id IS NULL),
       count(*) FILTER (WHERE c.encounter_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM encounters e WHERE e.encounter_id = c.encounter_id))
FROM procedures c
UNION ALL
SELECT 'procedures.provider_id -> providers', count(*),
       count(*) FILTER (WHERE c.provider_id IS NULL),
       count(*) FILTER (WHERE c.provider_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM providers p WHERE p.provider_id = c.provider_id))
FROM procedures c
UNION ALL
SELECT 'billing.encounter_id -> encounters', count(*),
       count(*) FILTER (WHERE c.encounter_id IS NULL),
       count(*) FILTER (WHERE c.encounter_id IS NOT NULL
                          AND NOT EXISTS (SELECT 1 FROM encounters e WHERE e.encounter_id = c.encounter_id))
FROM billing c;

-- Cardinality check: how many bills does each encounter have?
-- Tests whether the encounters-billing line is "exactly one" or "zero or many".
SELECT bills_per_encounter, count(*) AS encounters
FROM (
    SELECT e.encounter_id, count(b.billing_id) AS bills_per_encounter
    FROM encounters e
    LEFT JOIN billing b ON b.encounter_id = e.encounter_id
    GROUP BY e.encounter_id
) x
GROUP BY bills_per_encounter
ORDER BY bills_per_encounter;

-- Same check for diagnoses and procedures per encounter (distribution only).
SELECT 'diagnoses' AS child, n_per_encounter, count(*) AS encounters
FROM (SELECT e.encounter_id, count(d.diagnosis_id) AS n_per_encounter
      FROM encounters e LEFT JOIN diagnoses d ON d.encounter_id = e.encounter_id
      GROUP BY e.encounter_id) x
GROUP BY n_per_encounter
UNION ALL
SELECT 'procedures', n_per_encounter, count(*)
FROM (SELECT e.encounter_id, count(p.procedure_id) AS n_per_encounter
      FROM encounters e LEFT JOIN procedures p ON p.encounter_id = e.encounter_id
      GROUP BY e.encounter_id) x
GROUP BY n_per_encounter
ORDER BY 1, 2;
