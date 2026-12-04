-- HealthTech Analytics
-- Self-service analytical view: v_analyst_encounters
-- Source: sql/improvements/01_analyst_views.sql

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
