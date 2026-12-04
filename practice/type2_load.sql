-- type2_load.sql : the Type 2 load, exactly as Learning Path 6.1 writes it.
-- Expects psql variable as_of (the load date), e.g.  \set as_of 2026-06-01
BEGIN;

-- Step 1: CLOSE the current row where the department actually changed
UPDATE dim_provider d
   SET valid_to   = :'as_of'::date - 1,
       is_current = false
  FROM staging_provider s
 WHERE d.provider_id = s.provider_id
   AND d.is_current
   AND d.department_id IS DISTINCT FROM s.department_id;

-- Step 2: OPEN a new row for every provider with no current row
--         (just-closed ones AND brand-new ones)
INSERT INTO dim_provider (provider_id, full_name, department_id, valid_from)
SELECT s.provider_id, s.full_name, s.department_id, :'as_of'::date
  FROM staging_provider s
  LEFT JOIN dim_provider d ON d.provider_id = s.provider_id AND d.is_current
 WHERE d.provider_sk IS NULL;

COMMIT;
