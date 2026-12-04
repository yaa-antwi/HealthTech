-- HealthTech Analytics
-- Improvement: Self-service analytical layer
--
-- Purpose:
-- Provide reusable, business-friendly views for analysts.
--
-- Design:
-- Each view preserves its own record grain.
-- Diagnoses and procedures are kept separate from encounters
-- to avoid multiplying encounter rows.
-- Unattributed billing records remain visible.

-- 1. One row per encounter
CREATE OR REPLACE VIEW reporting.v_analyst_encounters AS
SELECT
    f.encounter_id,
    f.patient_key,
    f.visit_type,
    f.admission_date,
    f.discharge_date,
    visit_spec.specialty_name AS visit_specialty,
    encounter_dept.department_id AS encounter_department_id,
    encounter_dept.department_name AS encounter_department,
    encounter_dept.hospital_name AS encounter_hospital,
    p.provider_id,
    p.full_name AS provider_name,
    p.specialty_key AS provider_specialty_key,
    provider_spec.specialty_name AS provider_specialty,
    provider_dept.department_id AS provider_department_id,
    provider_dept.department_name AS provider_department,
    provider_dept.hospital_name AS provider_hospital,
    p.department_evidence AS provider_department_evidence,
    p.valid_from AS provider_valid_from,
    p.valid_to AS provider_valid_to,
    f.next_encounter_id,
    f.days_to_next_encounter,
    f.readmitted_30d,
    f.returned_same_day,
    f.next_visit_starts_before_discharge
FROM reporting.fact_encounter f
LEFT JOIN reporting.dim_patient patient
    ON f.patient_key = patient.patient_key
LEFT JOIN reporting.dim_specialty visit_spec
    ON f.specialty_key = visit_spec.specialty_key
LEFT JOIN reporting.dim_department encounter_dept
    ON f.department_key = encounter_dept.department_key
LEFT JOIN reporting.dim_provider p
    ON f.provider_version_key = p.provider_version_key
LEFT JOIN reporting.dim_specialty provider_spec
    ON p.specialty_key = provider_spec.specialty_key
LEFT JOIN reporting.dim_department provider_dept
    ON p.department_key = provider_dept.department_key;


-- 2. One row per diagnosis record
CREATE OR REPLACE VIEW reporting.v_analyst_diagnoses AS
SELECT
    d.bridge_diagnosis_key,
    d.encounter_key AS encounter_id,
    f.patient_key,
    d.diagnosed_at,
    d.is_primary,
    dx.canonical_icd10_code,
    dx.icd10_description
FROM reporting.bridge_diagnosis d
LEFT JOIN reporting.fact_encounter f
    ON d.encounter_key = f.encounter_id
LEFT JOIN reporting.dim_diagnosis dx
    ON d.diagnosis_key = dx.diagnosis_key;


-- 3. One row per procedure record
CREATE OR REPLACE VIEW reporting.v_analyst_procedures AS
SELECT
    p.procedure_id,
    p.encounter_key AS encounter_id,
    f.patient_key,
    p.performed_at,
    p.provider_id,
    px.cpt_code,
    px.cpt_description
FROM reporting.bridge_procedure p
LEFT JOIN reporting.fact_encounter f
    ON p.encounter_key = f.encounter_id
LEFT JOIN reporting.dim_procedure px
    ON p.procedure_key = px.procedure_key;


-- 4. One row per billing record
CREATE OR REPLACE VIEW reporting.v_analyst_billing AS
SELECT
    b.billing_id,
    b.encounter_key AS encounter_id,
    f.patient_key,
    b.specialty_key,
    s.specialty_name,
    b.billed_at,
    b.charge_amount,
    b.paid_amount,
    b.payer_type,
    b.payment_status,
    CASE
        WHEN b.encounter_key IS NULL THEN 'unattributed'
        ELSE 'encounter-linked'
    END AS encounter_attribution
FROM reporting.fact_billing b
LEFT JOIN reporting.fact_encounter f
    ON b.encounter_key = f.encounter_id
LEFT JOIN reporting.dim_specialty s
    ON b.specialty_key = s.specialty_key;
