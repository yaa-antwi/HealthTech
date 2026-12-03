-- 01 Relationships: are any links declared, and do they hold?

\echo ' 1A. Declared foreign keys (expect none) '
SELECT COUNT(*) AS declared_foreign_keys
FROM pg_constraint
WHERE contype = 'f' AND connamespace = 'clinical'::regnamespace;

\echo ' 1B. Rows that point at a record that does not exist '
SELECT 'encounters -> patients' AS link, COUNT(*) AS rows_pointing_at_nothing
FROM clinical.encounters c WHERE c.patient_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.patients p WHERE p.patient_id = c.patient_id)
UNION ALL
SELECT 'encounters -> providers', COUNT(*)
FROM clinical.encounters c WHERE c.provider_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.providers p WHERE p.provider_id = c.provider_id)
UNION ALL
SELECT 'encounters -> departments', COUNT(*)
FROM clinical.encounters c WHERE c.department_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.departments d WHERE d.department_id = c.department_id)
UNION ALL
SELECT 'encounters -> specialties', COUNT(*)
FROM clinical.encounters c WHERE c.specialty_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.specialties s WHERE s.specialty_id = c.specialty_id)
UNION ALL
SELECT 'billing -> encounters', COUNT(*)
FROM clinical.billing c WHERE c.encounter_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = c.encounter_id)
UNION ALL
SELECT 'diagnoses -> encounters', COUNT(*)
FROM clinical.diagnoses c WHERE c.encounter_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = c.encounter_id)
UNION ALL
SELECT 'procedures -> encounters', COUNT(*)
FROM clinical.procedures c WHERE c.encounter_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = c.encounter_id)
UNION ALL
SELECT 'procedures -> providers', COUNT(*)
FROM clinical.procedures c WHERE c.provider_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.providers p WHERE p.provider_id = c.provider_id)
UNION ALL
SELECT 'providers -> departments', COUNT(*)
FROM clinical.providers c WHERE c.department_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.departments d WHERE d.department_id = c.department_id)
UNION ALL
SELECT 'providers -> specialties', COUNT(*)
FROM clinical.providers c WHERE c.specialty_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM clinical.specialties s WHERE s.specialty_id = c.specialty_id);

\echo ' 1C. Money on billing rows with no encounter '
SELECT COUNT(*) AS billing_rows, SUM(charge_amount) AS total_charged, SUM(paid_amount) AS total_paid
FROM clinical.billing b WHERE NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = b.encounter_id);