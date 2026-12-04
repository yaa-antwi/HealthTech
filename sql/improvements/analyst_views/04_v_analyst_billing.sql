-- HealthTech Analytics
-- Self-service analytical view: v_analyst_billing
-- Source: sql/improvements/01_analyst_views.sql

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
