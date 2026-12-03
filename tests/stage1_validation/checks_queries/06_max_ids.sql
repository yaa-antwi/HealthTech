-- Maximum IDs across primary-key and corresponding foreign-key columns used by scale_up.py.
SELECT 'patient_id' AS id_type, GREATEST(
    (SELECT MAX(patient_id) FROM clinical.patients),
    (SELECT MAX(patient_id) FROM clinical.encounters)
) AS max_value
UNION ALL
SELECT 'encounter_id', GREATEST(
    (SELECT MAX(encounter_id) FROM clinical.encounters),
    (SELECT MAX(encounter_id) FROM clinical.diagnoses),
    (SELECT MAX(encounter_id) FROM clinical.procedures),
    (SELECT MAX(encounter_id) FROM clinical.billing)
)
UNION ALL SELECT 'diagnosis_id', MAX(diagnosis_id) FROM clinical.diagnoses
UNION ALL SELECT 'procedure_id', MAX(procedure_id) FROM clinical.procedures
UNION ALL SELECT 'billing_id', MAX(billing_id) FROM clinical.billing;
