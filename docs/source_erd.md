# HealthTech clinical source ERD

This diagram shows logical relationships suggested by the columns in `resources/schema.sql`. All eight tables have primary keys, but PostgreSQL declares no foreign keys. The relationship columns are nullable, so the schema permits each child row to reference zero or one parent row, and each parent row to be referenced by zero or many child rows.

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

    PROVIDERS }o--o| SPECIALTIES : "specialty_id"
    PROVIDERS }o--o| DEPARTMENTS : "current department"
    ENCOUNTERS }o--o| PATIENTS : "patient_id"
    ENCOUNTERS }o--o| PROVIDERS : "provider_id"
    ENCOUNTERS }o--o| DEPARTMENTS : "department_id"
    ENCOUNTERS }o--o| SPECIALTIES : "specialty_id"
    DIAGNOSES }o--o| ENCOUNTERS : "encounter_id"
    PROCEDURES }o--o| ENCOUNTERS : "encounter_id"
    PROCEDURES }o--o| PROVIDERS : "provider_id"
    BILLING }o--o| ENCOUNTERS : "encounter_id"
```

## Data-audit exceptions

The relationship audit was executed against the original PostgreSQL clinical database and found 646 unmatched, non-NULL references:

- 240 encounters reference missing providers.
- 95 encounters reference missing patients.
- 311 billing rows reference missing encounters.
- No unmatched non-NULL references were found for the other seven audited relationships.

These are data-audit results, not constraints declared by the schema. NULL references are not counted as unmatched, so the audit counts do not show whether every row has a populated reference.

## Relationship trace

| Relationship | Cardinality | Join key | Relationship note |
|---|---:|---|---|
| Providers to specialties | Many-to-zero-or-one | `providers.specialty_id` | A provider can reference zero or one specialty; a specialty can be referenced by many providers. No unmatched non-NULL references were found. |
| Providers to departments | Many-to-zero-or-one | `providers.department_id` | A provider can reference zero or one department; a department can be referenced by many providers. This records the provider's current department, not historical assignments. |
| Encounters to patients | Many-to-zero-or-one | `encounters.patient_id` | An encounter can reference zero or one patient; a patient can have many encounters. 95 unmatched references were found. |
| Encounters to providers | Many-to-zero-or-one | `encounters.provider_id` | An encounter can reference zero or one provider; a provider can be referenced by many encounters. 240 unmatched references were found. |
| Encounters to departments | Many-to-zero-or-one | `encounters.department_id` | An encounter can reference zero or one department; a department can be referenced by many encounters. This column was added partway through the extract window and is empty before then. No unmatched non-NULL references were found. |
| Encounters to specialties | Many-to-zero-or-one | `encounters.specialty_id` | An encounter can reference zero or one specialty; a specialty can be referenced by many encounters. This copied value may differ from the provider's recorded specialty. No unmatched non-NULL references were found. |
| Diagnoses to encounters | Many-to-zero-or-one | `diagnoses.encounter_id` | A diagnosis can reference zero or one encounter; an encounter can have multiple diagnoses. No unmatched non-NULL references were found. |
| Procedures to encounters | Many-to-zero-or-one | `procedures.encounter_id` | A procedure can reference zero or one encounter; an encounter can have multiple procedures. No unmatched non-NULL references were found. |
| Procedures to providers | Many-to-zero-or-one | `procedures.provider_id` | A procedure can reference zero or one provider; a provider can be associated with many procedures. The procedure provider need not be the encounter provider. No unmatched non-NULL references were found. |
| Billing to encounters | Many-to-zero-or-one | `billing.encounter_id` | A billing row can reference zero or one encounter; an encounter can have multiple billing rows. 311 unmatched references were found. |

The `encounters.discharge_date` column is empty where an encounter was never closed, so it cannot alone establish a discharge date for every encounter.

## Line and model legend

- **PK:** primary-key field.
- **FK:** a logical join field in the source extract; not a declared database foreign key.
- **`}o--o|`:** zero or many rows on the left may reference zero or one row on the right.

Field names in the schema are the source of truth: [`schema.sql`](../resources/schema.sql).
