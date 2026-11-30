-- Investigation 1: Which relationships are declared?

-- Test 1: Check declared foreign keys
SELECT
    conrelid::regclass AS table_name,
    conname AS constraint_name,
    confrelid::regclass AS referenced_table
FROM pg_constraint
WHERE contype = 'f'
  AND connamespace = 'clinical'::regnamespace;

-- Test 2: Check encounters referencing missing patients
SELECT
    COUNT(*) AS encounters_with_no_matching_patient
FROM clinical.encounters e
LEFT JOIN clinical.patients p
    ON e.patient_id = p.patient_id
WHERE p.patient_id IS NULL;