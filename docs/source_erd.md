# HealthTech clinical source ERD

This diagram shows the relationships represented by the extracted data and by the column meanings in `resources/schema.sql`. PostgreSQL declares no foreign keys, so every relationship below is logical and must be verified against the data.

```mermaid
erDiagram
    SPECIALTIES {
        integer specialty_id PK
        text specialty_name
    }

    DEPARTMENTS {
        integer department_id PK
        text department_name
        integer hospital_id
        text hospital_name
    }

    PROVIDERS {
        integer provider_id PK
        text full_name
        integer specialty_id
        integer department_id
        text npi
        boolean active
        date hired_at
    }

    PATIENTS {
        integer patient_id PK
        text first_name
        text last_name
        date date_of_birth
        text sex
        text city
        text region
        date registered_at
    }

    ENCOUNTERS {
        integer encounter_id PK
        integer patient_id
        integer provider_id
        integer department_id
        text visit_type
        date admission_date
        date discharge_date
        text admission_source
        text discharge_disposition
        integer specialty_id
    }

    DIAGNOSES {
        integer diagnosis_id PK
        integer encounter_id
        text icd10_code
        text icd10_description
        boolean is_primary
        date diagnosed_at
    }

    PROCEDURES {
        integer procedure_id PK
        integer encounter_id
        text cpt_code
        text cpt_description
        date performed_at
        integer provider_id
    }

    BILLING {
        integer billing_id PK
        integer encounter_id
        numeric charge_amount
        text payer_type
        date billed_at
        numeric paid_amount
        text payment_status
    }

    PROVIDERS }o--|| SPECIALTIES : "specialty_id"
    PROVIDERS }o--|| DEPARTMENTS : "current department"
    ENCOUNTERS }o--|| PATIENTS : "patient_id"
    ENCOUNTERS }o--|| PROVIDERS : "provider_id"
    ENCOUNTERS }o--|| DEPARTMENTS : "department_id"
    ENCOUNTERS }o--|| SPECIALTIES : "specialty_id"
    DIAGNOSES }o--|| ENCOUNTERS : "encounter_id"
    PROCEDURES }o--|| ENCOUNTERS : "encounter_id"
    PROCEDURES }o--|| PROVIDERS : "provider_id"
    BILLING }o--|| ENCOUNTERS : "encounter_id"
```

The logical relationships are not database constraints:

- 240 encounters reference missing providers.
- 95 encounters reference missing patients.
- 311 billing rows reference missing encounters.
- No procedure or diagnosis row points to an encounter that is missing in the extract.
