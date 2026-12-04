# Reporting layer ERD (schema `reporting`, same database as `clinical`)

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
| `fact_encounter`         | Cleared and rebuilt                                                   |
| `fact_billing`           | Cleared and rebuilt                                                   |
| `bridge_diagnosis`       | Cleared and rebuilt                                                   |
| `bridge_procedure`       | Cleared and rebuilt                                                   |
| `diagnosis_lineage`      | Cleared and rebuilt                                                   |
| Five summary tables      | Cleared and rebuilt                                                   |
| `refresh_reconciliation` | Cleared and rebuilt                                                   |

**Important provider-history distinction:** `dim_provider` uses `provider_version_key` as its primary key. When a provider's specialty or department changes, the previous version is closed and a new version is inserted. This preserves reporting history that cannot be fully reconstructed from the current clinical source.

Provider descriptive attributes such as name, NPI, active status and hire date are updated across the provider's versions. Patient attributes, by contrast, are updated in place. The patient dimension does not preserve historical versions of patient attributes.

## 2. Core reporting model

The following ERD represents the physical reporting tables and their declared foreign-key relationships.

```mermaid
erDiagram
    dim_date ||--o{ fact_encounter : "admission date"
    dim_date ||--o{ fact_encounter : "discharge date"
    dim_date ||--o{ fact_billing : "billing date"
    dim_date ||--o{ bridge_diagnosis : "diagnosis date"
    dim_date ||--o{ bridge_procedure : "procedure date"

    dim_patient ||--o{ fact_encounter : "patient_key"
    dim_provider ||--o{ fact_encounter : "provider_version_key"
    dim_specialty ||--o{ fact_encounter : "specialty_key"
    dim_department ||--o{ fact_encounter : "department_key"

    dim_specialty ||--o{ dim_provider : "specialty_key"
    dim_department ||--o{ dim_provider : "department_key"

    dim_specialty ||--o{ fact_billing : "specialty_key"

    fact_encounter ||--o{ fact_billing : "encounter_key"
    fact_encounter ||--o{ bridge_diagnosis : "encounter_key"
    fact_encounter ||--o{ bridge_procedure : "encounter_key"

    dim_diagnosis ||--o{ bridge_diagnosis : "diagnosis_key"
    dim_procedure ||--o{ bridge_procedure : "procedure_key"

    bridge_diagnosis ||--o{ diagnosis_lineage : "bridge_diagnosis_key"

    fact_encounter ||--o{ fact_encounter : "next_encounter_id"

    dim_date {
        int date_key PK
        date full_date
        int day
        int month
        int quarter
        int year
        bool is_weekend
    }

    dim_patient {
        int patient_key PK
        int patient_id
        text first_name
        text last_name
        date date_of_birth
        text sex
        text city
        text region
        timestamp registered_at
    }

    dim_provider {
        bigint provider_version_key PK
        int provider_id
        text full_name
        text npi
        bool active
        timestamp hired_at
        int specialty_key FK
        int department_key FK
        text department_evidence
        date valid_from
        date valid_to
        bool is_current
    }

    dim_specialty {
        int specialty_key PK
        int specialty_id
        text specialty_name
    }

    dim_department {
        int department_key PK
        int department_id
        text department_name
        int hospital_id
        text hospital_name
    }

    dim_diagnosis {
        int diagnosis_key PK
        text canonical_icd10_code
        text icd10_description
    }

    dim_procedure {
        int procedure_key PK
        text cpt_code
        text cpt_description
    }

    fact_encounter {
        int encounter_id PK
        int patient_id
        int patient_key FK
        int provider_id
        bigint provider_version_key FK
        int specialty_id
        int specialty_key FK
        int department_id
        int department_key FK
        text visit_type
        date admission_date
        int admission_date_key FK
        date discharge_date
        int discharge_date_key FK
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
        int specialty_key FK
        timestamp billed_at
        int billed_date_key FK
        numeric charge_amount
        numeric paid_amount
        text payer_type
        text payment_status
    }

    bridge_diagnosis {
        int bridge_diagnosis_key PK
        int encounter_id
        int encounter_key FK
        int diagnosis_key FK
        bool is_primary
        timestamp diagnosed_at
        int diagnosed_date_key FK
    }

    bridge_procedure {
        int procedure_id PK
        int encounter_id
        int encounter_key FK
        int procedure_key FK
        int provider_id
        timestamp performed_at
        int performed_date_key FK
    }

    diagnosis_lineage {
        int diagnosis_id PK
        int bridge_diagnosis_key FK
        int original_encounter_id
        text original_icd10_code
        text original_icd10_description
        bool is_primary
        timestamp diagnosed_at
    }
```
