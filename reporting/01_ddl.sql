-- 01_ddl.sql - HealthTech reporting layer (star schema), PostgreSQL 16.
-- Lives in its own schema, "reporting". It only READS the clinical schema;
-- nothing in clinical is created, altered or indexed.
--
--   docker compose exec -T db psql -U healthtech -d healthtech_x4 -v ON_ERROR_STOP=1 -f reporting/01_ddl.sql
--
-- Grain of the central table: ONE ROW PER ENCOUNTER (see decisions/ADR-001-grain-one-row-per-encounter.md).

DROP SCHEMA IF EXISTS reporting CASCADE;
CREATE SCHEMA reporting;
SET search_path TO reporting;

-- ---------- dimensions ----------
CREATE TABLE dim_date (
  date_key      date PRIMARY KEY,
  month_start   date NOT NULL,
  year          int  NOT NULL,
  quarter       int  NOT NULL,
  month         int  NOT NULL,
  month_name    text NOT NULL
);

CREATE TABLE dim_specialty (
  specialty_sk   serial PRIMARY KEY,
  specialty_id   int UNIQUE,                 -- source key; NULL only for the "Unknown" member
  specialty_name text NOT NULL
);

CREATE TABLE dim_department (
  department_sk   serial PRIMARY KEY,
  department_id   int UNIQUE,
  department_name text NOT NULL,
  hospital_id     int,
  hospital_name   text                        -- deliberately denormalised onto the department
);

-- Type 2: one row per VERSION of a provider (department history)
CREATE TABLE dim_provider (
  provider_sk     bigserial PRIMARY KEY,
  provider_id     int  NOT NULL,
  full_name       text,
  specialty_id    int,
  specialty_name  text,
  department_id   int,
  department_name text,
  valid_from      date NOT NULL,
  valid_to        date NOT NULL DEFAULT DATE '9999-12-31',
  is_current      boolean NOT NULL DEFAULT true,
  history_source  text NOT NULL                -- how this version is known (see ADR-004)
);
CREATE UNIQUE INDEX dim_provider_one_current ON dim_provider (provider_id) WHERE is_current;
CREATE INDEX dim_provider_lookup ON dim_provider (provider_id, valid_from, valid_to);

CREATE TABLE dim_patient (
  patient_id    int PRIMARY KEY,
  sex           text NOT NULL,                 -- cleaned: F / M / Unknown
  city          text,
  region        text,
  birth_year    int
);

CREATE TABLE dim_diagnosis (
  icd10_code        text PRIMARY KEY,          -- cleaned: upper + trimmed
  icd10_description text
);

CREATE TABLE dim_procedure (
  cpt_code        text PRIMARY KEY,            -- cleaned: trimmed
  cpt_description text
);

-- "Unknown" members, so a fact row never loses its place when the source link is broken
INSERT INTO dim_specialty  (specialty_sk, specialty_id, specialty_name)  VALUES (-1, NULL, 'Unknown');
INSERT INTO dim_department (department_sk, department_id, department_name) VALUES (-1, NULL, 'Not recorded');
INSERT INTO dim_provider (provider_sk, provider_id, full_name, valid_from, valid_to, is_current, history_source)
VALUES (-1, -1, 'Unknown provider', DATE '1900-01-01', DATE '9999-12-31', true, 'placeholder');

-- ---------- central fact table: one row per encounter ----------
CREATE TABLE fact_encounter (
  encounter_id            int PRIMARY KEY,
  patient_id              int,
  patient_known           boolean NOT NULL,    -- false = patient id not in the patient table
  provider_sk             bigint NOT NULL REFERENCES dim_provider,
  specialty_sk            int    NOT NULL REFERENCES dim_specialty,
  department_sk           int    NOT NULL REFERENCES dim_department,   -- where the encounter happened
  admission_date          date   NOT NULL REFERENCES dim_date,
  admission_month         date   NOT NULL,
  discharge_date          date,
  visit_type              text   NOT NULL,     -- cleaned: lower + trimmed
  length_of_stay_days     int,
  bill_count              int     NOT NULL,
  charge_amount           numeric(14,2) NOT NULL,
  paid_amount             numeric(14,2) NOT NULL,
  next_admission_date     date,                -- same patient's next encounter
  readmitted_within_30d   boolean NOT NULL,    -- brief's definition, taken literally
  readmit_same_day        boolean NOT NULL,    -- one known hole in that definition
  next_inpatient_admission date,               -- same patient's next INPATIENT admission
  strict_index            boolean NOT NULL,    -- counts as a discharge in the stricter rate (definition in 02_refresh.sql)
  readmitted_strict       boolean NOT NULL     -- unplanned inpatient return within 30 days (stricter rate)
);
CREATE INDEX fact_encounter_spec_month ON fact_encounter (specialty_sk, admission_month);
CREATE INDEX fact_encounter_patient    ON fact_encounter (patient_id, admission_date);

-- ---------- bridges for the many-to-many ----------
CREATE TABLE bridge_encounter_diagnosis (
  encounter_id int  NOT NULL REFERENCES fact_encounter ON DELETE CASCADE,
  icd10_code   text NOT NULL REFERENCES dim_diagnosis,
  is_primary   boolean NOT NULL,
  PRIMARY KEY (encounter_id, icd10_code)
);
CREATE TABLE bridge_encounter_procedure (
  encounter_id int  NOT NULL REFERENCES fact_encounter ON DELETE CASCADE,
  cpt_code     text NOT NULL REFERENCES dim_procedure,
  PRIMARY KEY (encounter_id, cpt_code)
);
CREATE INDEX bridge_proc_code ON bridge_encounter_procedure (cpt_code);

-- ---------- pre-computed answers (built from the fact table on every refresh) ----------
CREATE TABLE agg_specialty_month (
  specialty_sk      int  NOT NULL,
  admission_month   date NOT NULL,
  visit_type        text NOT NULL,
  encounters        int  NOT NULL,
  distinct_patients int  NOT NULL,             -- NOT additive across months
  discharges        int  NOT NULL,
  readmissions      int  NOT NULL,
  charge_amount     numeric(16,2) NOT NULL,
  paid_amount       numeric(16,2) NOT NULL,
  strict_discharges int  NOT NULL,             -- denominator of the stricter readmission rate
  strict_readmissions int NOT NULL,            -- numerator of the stricter readmission rate
  PRIMARY KEY (specialty_sk, admission_month, visit_type)
);

CREATE TABLE agg_dx_px_pairs (
  icd10_code           text NOT NULL,
  cpt_code             text NOT NULL,
  encounters_with_both int  NOT NULL,          -- a COUNT of combinations, never money
  PRIMARY KEY (icd10_code, cpt_code)
);
CREATE INDEX agg_dx_px_pairs_top ON agg_dx_px_pairs (encounters_with_both DESC);

-- ---------- refresh log (improvement beyond the brief) ----------
CREATE TABLE refresh_log (
  run_id                serial PRIMARY KEY,
  started_at            timestamptz NOT NULL DEFAULT now(),
  finished_at           timestamptz,
  status                text NOT NULL,         -- running / succeeded / skipped
  source_encounters     int,
  fact_rows             int,
  source_charge         numeric(16,2),
  fact_charge           numeric(16,2),
  orphan_bills_excluded int,
  orphan_bill_charge    numeric(16,2),
  provider_versions     int,
  message               text
);