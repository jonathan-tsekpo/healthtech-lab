# Entity-Relationship Diagrams

Crow's Foot notation. Read each line as a sentence, e.g. "one patient has zero or many encounters".

**Source of truth:** the Mermaid code in this file (version-controlled, rendered by GitHub).
**Images** for reading outside GitHub are generated from that same code, so they cannot drift apart:

- [Source system (clinical schema)](images/erd_source_clinical.png): the eight clinical tables as extracted, with the relationships the data implies (none is declared as a foreign key).
- [Reporting layer (star schema)](images/erd_reporting_star.png): one row per encounter in `fact_encounter`, joined to date, specialty, department, provider (Type 2, one row per version) and patient, with bridges to diagnoses and procedures.

Regenerate after any schema change:
`npx @mermaid-js/mermaid-cli -i <diagram>.mmd -o docs/images/<name>.png -s 2 -b white`

## 1. Source: clinical schema (as extracted)

No foreign keys are declared, so every line below is a **claim tested against the data**.
Measured on the shipped sample (factor 1); orphan = child row whose parent does not exist.

```mermaid
erDiagram
    PATIENTS ||--o{ ENCOUNTERS : "has (95 orphan encounters)"
    PROVIDERS ||--o{ ENCOUNTERS : "sees (240 orphan encounters)"
    DEPARTMENTS |o--o{ ENCOUNTERS : "hosts (57,434 empty: before upgrade)"
    SPECIALTIES ||--o{ ENCOUNTERS : "copy written by front end (0 orphans)"
    SPECIALTIES ||--o{ PROVIDERS : "has (0 orphans)"
    DEPARTMENTS ||--o{ PROVIDERS : "current department only (0 orphans)"
    ENCOUNTERS ||--o{ DIAGNOSES : "has (0 orphans)"
    ENCOUNTERS ||--o{ PROCEDURES : "has (0 orphans)"
    PROVIDERS ||--o{ PROCEDURES : "performs (0 orphans)"
    ENCOUNTERS |o--o{ BILLING : "billed by (311 orphan bills)"

    PATIENTS {
               int patient_id PK
               text first_name
               text last_name
               date date_of_birth
               text sex "free text"
               text city
               text region
               date registered_at
    }
    PROVIDERS {
               int provider_id PK
                text full_name
                int specialty_id
                int department_id "current only"
                text npi
                boolean active
                date hired_at
    }
    SPECIALTIES {
               int specialty_id PK
                  text specialty_name
    }
    DEPARTMENTS {
               int department_id PK
                  text department_name
                  int hospital_id
                  text hospital_name "repeated per row (3NF break)"
    }
    ENCOUNTERS {
               int encounter_id PK
                 int patient_id
                 int provider_id
                 int department_id "empty before upgrade"
                 text visit_type
                 date admission_date
                 date discharge_date "empty if never closed"
                 text admission_source
                 text discharge_disposition
                 int specialty_id "denormalised copy"
    }
    DIAGNOSES {
               int diagnosis_id PK
                int encounter_id
                text icd10_code "hand-entered"
                text icd10_description
                boolean is_primary
                date diagnosed_at
    }
    PROCEDURES {
               int procedure_id PK
                 int encounter_id
                 text cpt_code
                 text cpt_description
                 date performed_at
                 int provider_id
    }
    BILLING {
               int billing_id PK
              int encounter_id
              numeric charge_amount
              text payer_type
              date billed_at
              numeric paid_amount
              text payment_status
    }
```

## 2. Reporting layer: star schema (schema `reporting`)

Grain of the central table: **one row per encounter**.

```mermaid
erDiagram
    DIM_DATE ||--o{ FACT_ENCOUNTER : "admission day"
    DIM_SPECIALTY ||--o{ FACT_ENCOUNTER : "specialty"
    DIM_DEPARTMENT ||--o{ FACT_ENCOUNTER : "where it happened"
    DIM_PROVIDER ||--o{ FACT_ENCOUNTER : "provider version valid that day (Type 2)"
    DIM_PATIENT |o--o{ FACT_ENCOUNTER : "patient (orphans kept, flagged)"
    FACT_ENCOUNTER ||--o{ BRIDGE_ENCOUNTER_DIAGNOSIS : "has"
    DIM_DIAGNOSIS ||--o{ BRIDGE_ENCOUNTER_DIAGNOSIS : "coded as"
    FACT_ENCOUNTER ||--o{ BRIDGE_ENCOUNTER_PROCEDURE : "has"
    DIM_PROCEDURE ||--o{ BRIDGE_ENCOUNTER_PROCEDURE : "coded as"

    FACT_ENCOUNTER {
               int encounter_id PK "one row per encounter"
                     int patient_id
                     boolean patient_known
                     bigint provider_sk FK
                     int specialty_sk FK
                     int department_sk FK
                     date admission_date FK
                     date admission_month
                     date discharge_date
                     text visit_type "cleaned"
                     int length_of_stay_days
                     int bill_count
                     numeric charge_amount "sum of the encounter's bills"
                     numeric paid_amount
                     date next_admission_date
                     boolean readmitted_within_30d "literal brief rule"
                     boolean readmit_same_day
                     date next_inpatient_admission
                     boolean strict_index "in the stricter rate"
                     boolean readmitted_strict "unplanned inpatient return"
    }
    DIM_PROVIDER {
               bigint provider_sk PK "one per version"
                   int provider_id
                   text full_name
                   int specialty_id
                   text specialty_name "denormalised"
                   int department_id
                   text department_name "denormalised"
                   date valid_from
                   date valid_to
                   boolean is_current
                   text history_source
    }
    DIM_SPECIALTY {
               int specialty_sk PK
                    int specialty_id
                    text specialty_name
    }
    DIM_DEPARTMENT {
               int department_sk PK
                     int department_id
                     text department_name
                     int hospital_id
                     text hospital_name "denormalised"
    }
    DIM_PATIENT {
               int patient_id PK
                  text sex "F, M, Unknown"
                  text city
                  text region
                  int birth_year
    }
    DIM_DATE {
               date date_key PK
               date month_start
               int year
               int quarter
               int month
               text month_name
    }
    DIM_DIAGNOSIS {
               text icd10_code PK "upper, trimmed"
                    text icd10_description
    }
    DIM_PROCEDURE {
               text cpt_code PK
                    text cpt_description
    }
    BRIDGE_ENCOUNTER_DIAGNOSIS {
               int encounter_id PK
                                 text icd10_code PK
                                 boolean is_primary
    }
    BRIDGE_ENCOUNTER_PROCEDURE {
               int encounter_id PK
                                 text cpt_code PK
    }
```

Pre-computed tables built from the fact table on every refresh (not drawn as relationships):
`agg_specialty_month` (specialty x month x visit type: encounters, distinct patients, discharges,
readmissions, charged, paid, and the stricter rate's discharges and readmissions) and `agg_dx_px_pairs` (diagnosis x procedure: encounters with both).
`refresh_log` records every refresh run.

### Deliberate denormalisation in the star

| Copied value | What it buys | What keeps it in step | If copies disagree |
|---|---|---|---|
| specialty and department names on `dim_provider` | Reports group by department without extra joins | Rewritten from the clinical tables on every refresh | Clinical system wins; next refresh corrects it |
| hospital name on `dim_department` | One table for "department and hospital" | Upserted from clinical.departments each refresh | Clinical system wins |
| bill totals on `fact_encounter` | Revenue without joining billing | Fact table rebuilt each refresh | Reconciliation in `refresh_log` flags any gap |
| pre-computed monthly / pair tables | Mid-meeting answers | Rebuilt from the fact table in the same transaction | Cannot disagree after a refresh (same transaction) |
