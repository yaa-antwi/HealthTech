-- HealthTech Analytics
-- Self-service analytical view: v_analyst_procedures
-- Source: sql/improvements/01_analyst_views.sql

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
