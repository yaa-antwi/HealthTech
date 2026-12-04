# Reporting Layer ERD (schema `reporting`, same database as `clinical`)

## 1. Architecture and refresh behaviour

The reporting layer is separate from the clinical schema. Both schemas exist in the same PostgreSQL database, but the reporting process reads from the clinical source and updates the reporting schema without modifying clinical tables.

The reporting layer supports analytical reporting without requiring analysts to run resource-intensive queries directly against the clinical source.

### Refresh behaviour

The refresh function uses a row lock on `reporting.refresh_control` (`control_id = 1`) to prevent two refreshes from running simultaneously. Each refresh attempt is recorded in `refresh_run`.

The refresh process handles the reporting objects differently:

| Object                   | Refresh behaviour                                                     |
| ------------------------ | --------------------------------------------------------------------- |
| `dim_specialty`          | Existing records updated in place; new records inserted               |
| `dim_department`         | Existing records updated in place; new records inserted               |
| `dim_patient`            | Existing records updated in place; new records inserted               |
| `dim_date`               | Missing dates inserted; existing dates retained                       |
| `dim_provider`           | Provider history maintained incrementally                             |
| `dim_diagnosis`          | Existing diagnosis descriptions updated; new canonical codes inserted |
| `dim_procedure`          | Missing procedure code and description combinations inserted          |
| `fact_encounter`         | Rebuilt during refresh                                                |
| `fact_billing`           | Rebuilt during refresh                                                |
| `bridge_diagnosis`       | Rebuilt during refresh                                                |
| `bridge_procedure`       | Rebuilt during refresh                                                |
| `diagnosis_lineage`      | Rebuilt during refresh                                                |
| Five summary tables      | Rebuilt during refresh                                                |
| `refresh_reconciliation` | Rebuilt during refresh                                                |

**Important provider-history distinction:** `dim_provider` uses `provider_version_key` as its primary key. When a provider's specialty or department changes, the previous version is closed and a new version is inserted. This preserves reporting history that cannot be fully reconstructed from the current clinical source.

Provider descriptive attributes such as name, NPI, active status and hire date are updated across the provider's versions. Patient attributes, by contrast, are updated in place. The patient dimension does not preserve historical versions of patient attributes.

## 2. Core reporting model

The following ERD represents the physical reporting tables, their primary keys, foreign keys and declared unique constraints.

### Key notation

- `PK`: Primary key.
- `FK`: Foreign key.
- `UK`: Unique constraint.
- `_sk`: Surrogate key.
- Source identifiers retain their original names and are used to trace reporting records back to clinical source records.

The `_sk` suffix is an ERD naming convention. It does not mean the physical PostgreSQL columns have been renamed.

### 2.1 Physical reporting ERD

```mermaid
erDiagram
    dim_date ||--o{ fact_encounter : "admission date"
    dim_date ||--o{ fact_encounter : "discharge date"
    dim_date ||--o{ fact_billing : "billing date"
    dim_date ||--o{ bridge_diagnosis : "diagnosis date"
    dim_date ||--o{ bridge_procedure : "procedure date"

    dim_patient ||--o{ fact_encounter : "patient_key_sk"
    dim_provider ||--o{ fact_encounter : "provider_version_key_sk"
    dim_specialty ||--o{ fact_encounter : "specialty_key_sk"
    dim_department ||--o{ fact_encounter : "department_key_sk"

    dim_specialty ||--o{ dim_provider : "specialty_key_sk"
    dim_department ||--o{ dim_provider : "department_key_sk"

    dim_specialty ||--o{ fact_billing : "specialty_key_sk"

    fact_encounter ||--o{ fact_billing : "encounter_key and specialty_key_sk"
    fact_encounter ||--o{ bridge_diagnosis : "encounter_key"
    fact_encounter ||--o{ bridge_procedure : "encounter_key"

    dim_diagnosis ||--o{ bridge_diagnosis : "diagnosis_key_sk"
    dim_procedure ||--o{ bridge_procedure : "procedure_key_sk"

    bridge_diagnosis ||--o{ diagnosis_lineage : "bridge_diagnosis_key_sk"

    fact_encounter o|--o{ fact_encounter : "next_encounter_id"

    dim_date {
        int date_key_sk PK
        date full_date UK
        int day
        int month
        int quarter
        int year
        bool is_weekend
    }

    dim_patient {
        bigint patient_key_sk PK
        int patient_id UK
        text first_name
        text last_name
        date date_of_birth
        text sex
        text city
        text region
        timestamp registered_at
    }

    dim_provider {
        bigint provider_version_key_sk PK
        int provider_id
        text full_name
        text npi
        bool active
        timestamp hired_at
        bigint specialty_key_sk FK
        bigint department_key_sk FK
        text department_evidence
        date valid_from
        date valid_to
        bool is_current
    }

    dim_specialty {
        bigint specialty_key_sk PK
        int specialty_id UK
        text specialty_name
    }

    dim_department {
        bigint department_key_sk PK
        int department_id UK
        text department_name
        int hospital_id
        text hospital_name
    }

    dim_diagnosis {
        bigint diagnosis_key_sk PK
        text canonical_icd10_code UK
        text icd10_description
    }

    dim_procedure {
        bigint procedure_key_sk PK
        text cpt_code
        text cpt_description
    }

    fact_encounter {
        int encounter_id PK
        int patient_id
        bigint patient_key_sk FK
        int provider_id
        bigint provider_version_key_sk FK
        int specialty_id
        bigint specialty_key_sk FK
        int department_id
        bigint department_key_sk FK
        text visit_type
        date admission_date
        int admission_date_key_sk FK
        date discharge_date
        int discharge_date_key_sk FK
        text admission_source
        text discharge_disposition
        int next_encounter_id FK
        int days_to_next_encounter
        bool readmitted_30d
        int source_specialty_id
        bool returned_same_day
        bool next_visit_starts_before_discharge
    }

    fact_billing {
        int billing_id PK
        int encounter_id
        int encounter_key FK
        bigint specialty_key_sk FK
        date billed_at
        int billed_date_key_sk FK
        numeric charge_amount
        numeric paid_amount
        text payer_type
        text payment_status
    }

    bridge_diagnosis {
        bigint bridge_diagnosis_key_sk PK
        int encounter_id
        int encounter_key FK
        bigint diagnosis_key_sk FK
        bool is_primary
        date diagnosed_at
        int diagnosed_date_key_sk FK
    }

    bridge_procedure {
        int procedure_id PK
        int encounter_id
        int encounter_key FK
        bigint procedure_key_sk FK
        int provider_id
        date performed_at
        int performed_date_key_sk FK
    }

    diagnosis_lineage {
        int diagnosis_id PK
        bigint bridge_diagnosis_key_sk FK
        int original_encounter_id
        text original_icd10_code
        text original_icd10_description
        bool is_primary
        date diagnosed_at
    }
```
