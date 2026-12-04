# Improvement beyond the brief: Self-service analytical layer

## The problem it solves

The original HealthTech reporting layer provides four predefined reports (Q1–Q4). However, Dr Efua Mensah's analytics team may need to investigate additional clinical and operational questions that are not covered by those reports.

Without reusable analytical views, the team would need to request new SQL reports for additional questions or work directly with the underlying reporting tables. This could lead to inconsistent calculations, accidental row multiplication when joining tables with different grains, and unnecessary access to underlying data.

The improvement gives the analytics team a controlled way to explore reporting data independently, without modifying or placing additional reporting workloads on the clinical source database.

## What I built

I created four reusable SQL views in the existing `reporting` schema:

| View                   | Grain                        | Purpose                                                                                                             |
| ---------------------- | ---------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `v_analyst_encounters` | One row per encounter        | Provides encounter details, visit specialty, encounter department, provider information and readmission indicators. |
| `v_analyst_diagnoses`  | One row per diagnosis record | Supports analysis by diagnosis, encounter, patient, diagnosis date and primary diagnosis status.                    |
| `v_analyst_procedures` | One row per procedure record | Supports analysis by procedure, encounter, patient, provider and procedure code.                                    |
| `v_analyst_billing`    | One row per billing record   | Provides charges, payments, payer type, payment status and encounter attribution.                                   |

The views preserve their individual grains. Diagnoses and procedures remain separate from the encounter view because one encounter can have multiple diagnoses and procedures. This avoids multiplying encounter rows when analysts combine one-to-many records.

The billing view retains billing records without an encounter reference and labels them as `unattributed`, rather than silently excluding them.

The encounter view also keeps encounter department and provider department separate. This preserves the distinction between the department recorded for an encounter and the department associated with the provider's historical record.

**Read-only analyst access**

I created a PostgreSQL group role named `healthtech_analyst` with `NOLOGIN`.

The role receives:

- `USAGE` on the `reporting` schema.
- `SELECT` on the four analyst views only.
- No direct `SELECT` permission on the underlying reporting fact table tested.
- No direct `SELECT` permission on the clinical source table tested.
- No `UPDATE` permission on the analyst view or underlying fact table tested.

Individual analyst login accounts can be granted membership in this group role when the team is provisioned for access.

**Project implementation**

The implementation is stored in the project directory:

- `sql/improvements/01_analyst_views.sql`
- `sql/improvements/02_analyst_access.sql`
- `sql/improvements/analyst_views/01_v_analyst_encounters.sql`
- `sql/improvements/analyst_views/02_v_analyst_diagnoses.sql`
- `sql/improvements/analyst_views/03_v_analyst_procedures.sql`
- `sql/improvements/analyst_views/04_v_analyst_billing.sql`

The combined SQL file provides the deployment definitions. The individual files make each view independently inspectable.

**Validation evidence**

All four views were queried successfully using the `healthtech_analyst` role.

| View       | Expected rows | Actual rows | Result |
| ---------- | ------------: | ----------: | ------ |
| Encounters |       138,427 |     138,427 | Passed |
| Diagnoses  |       253,512 |     253,512 | Passed |
| Procedures |       126,377 |     126,377 | Passed |
| Billing    |       136,192 |     136,192 | Passed |

Additional permission tests confirmed:

| Test                                    | Result        |
| --------------------------------------- | ------------- |
| Read `reporting.fact_encounter`         | Denied        |
| Read `clinical.encounters`              | Denied        |
| Update `reporting.v_analyst_encounters` | Not permitted |
| Update `reporting.fact_encounter`       | Denied        |

The SQL deployment files were executed successfully, recreating the four views and applying the analyst permissions.

## What it is worth to the analytics team

- The team can investigate additional clinical and operational questions using reusable views instead of requesting a new SQL report for every question.
- Separate data grains reduce the risk of inflated encounter counts when analysing diagnoses and procedures.
- Shared views provide consistent access to encounter, diagnosis, procedure and billing information.
- Read-only permissions allow analysts to explore approved reporting data without directly accessing or modifying the underlying clinical database.
- The team gains greater independence in its analytical work while the clinical source database remains protected.
- The views provide a foundation for future self-service analysis without requiring changes to the existing reporting refresh process.

## What it cost

- Development and validation time to create four views and establish their access permissions.
- Additional SQL files and a Python extraction script to keep the individual view definitions visible in the project directory.
- Ongoing maintenance when the reporting model changes.
- Individual analyst accounts and group membership still need to be provisioned. The group role exists, but individual accounts have not yet been created.
- Concurrent analyst capacity has not been established by this improvement. The separate 100-analyst capacity testing remains necessary.
