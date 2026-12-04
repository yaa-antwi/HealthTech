# Reporting layer ERD (schema `reporting`, same database as `clinical`)

Rebuilt in full on every refresh, except `dim_provider_version` (history the source cannot recreate).

```mermaid
erDiagram
    dim_provider_version ||--o{ fact_encounter : "version valid on admission date"
    fact_encounter ||--o{ bridge_encounter_diagnosis : "one row per encounter and clean code"
    fact_encounter ||--o{ bridge_encounter_procedure : "one row per source procedure"
    dim_diagnosis_code ||--o{ bridge_encounter_diagnosis : "code"
    dim_procedure_code ||--o{ bridge_encounter_procedure : "code"
    dim_patient ||--o{ fact_encounter : "no declared link (F-06)"
    dim_specialty ||--o{ fact_encounter : "visit specialty"
    dim_department ||--o{ dim_provider_version : "copied names"
    dim_date ||--o{ fact_encounter : "admission and billing month"

    fact_encounter {
        int encounter_id PK
        int patient_id
        bigint provider_version_key FK
        date admission_date
        date discharge_date
        int specialty_id "from provider version"
        int source_specialty_id "check column, unused"
        int reported_department_id
        text department_status "recorded inferred unknown"
        int days_to_next_admission
        bool is_readmission "1 to 30 days"
        bool is_same_day_return "0 days, shown apart"
        date billing_month
        numeric charged_amount
        numeric paid_amount
    }
    dim_provider_version {
        bigint provider_version_key PK
        int provider_id
        int specialty_id
        int department_id
        date valid_from
        date valid_to
        bool is_current
        text department_status
    }
    bridge_encounter_diagnosis {
        int encounter_id PK
        text diagnosis_code PK
        bool is_primary
        text codes_as_stored
    }
    bridge_encounter_procedure {
        int procedure_id PK
        int encounter_id FK
        text procedure_code FK
    }
```

Pre-computed answers (built from `fact_encounter` and the bridges each refresh):
`summary_q1_specialty_month`, `summary_q1_monthly_total`, `summary_q2_pairs`, `summary_q3_readmission`, `summary_q4_revenue`.
Control: `refresh_control` (one row, the lock), `refresh_log`, `refresh_reconciliation`.
