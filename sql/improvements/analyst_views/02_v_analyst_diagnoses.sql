-- HealthTech Analytics
-- Self-service analytical view: v_analyst_diagnoses
-- Source: sql/improvements/01_analyst_views.sql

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
