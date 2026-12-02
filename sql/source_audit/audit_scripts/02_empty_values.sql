-- 02 Empty values: which empty columns matter for the four questions?

\echo ' 2A. Encounters: how many empty values? '
SELECT COUNT(*) AS encounters,
       COUNT(*) FILTER (WHERE patient_id IS NULL) AS patient_empty,
       COUNT(*) FILTER (WHERE provider_id IS NULL) AS provider_empty,
       COUNT(*) FILTER (WHERE specialty_id IS NULL) AS specialty_empty,
       COUNT(*) FILTER (WHERE department_id IS NULL) AS department_empty,
       COUNT(*) FILTER (WHERE discharge_date IS NULL) AS discharge_date_empty
FROM clinical.encounters;

\echo ' 2B. When is the department empty? '
SELECT department_id IS NULL AS department_empty, COUNT(*) AS encounters,
       MIN(admission_date) AS first_admission, MAX(admission_date) AS last_admission
FROM clinical.encounters
GROUP BY 1;

\echo ' 2C. Billing: how many empty values? '
SELECT COUNT(*) AS billing_rows,
       COUNT(*) FILTER (WHERE encounter_id IS NULL) AS encounter_empty,
       COUNT(*) FILTER (WHERE charge_amount IS NULL) AS charge_empty,
       COUNT(*) FILTER (WHERE paid_amount IS NULL) AS paid_empty
FROM clinical.billing;

\echo ' 2D. Other tables: how many empty values? '
SELECT (SELECT COUNT(*) FROM clinical.diagnoses WHERE icd10_code IS NULL) AS diagnosis_code_empty,
       (SELECT COUNT(*) FROM clinical.procedures WHERE cpt_code IS NULL) AS procedure_code_empty,
       (SELECT COUNT(*) FROM clinical.patients WHERE date_of_birth IS NULL) AS birth_date_empty,
       (SELECT COUNT(*) FROM clinical.providers WHERE department_id IS NULL) AS provider_department_empty;