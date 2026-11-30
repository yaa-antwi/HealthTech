-- Investigation 5: What is unique, and what only looks unique?

-- Test 1: Duplicate primary identifiers
SELECT 'patients' AS table_name, patient_id AS identifier, COUNT(*) AS occurrences
FROM clinical.patients
GROUP BY patient_id
HAVING COUNT(*) > 1

UNION ALL

SELECT 'encounters', encounter_id, COUNT(*)
FROM clinical.encounters
GROUP BY encounter_id
HAVING COUNT(*) > 1

UNION ALL

SELECT 'billing', billing_id, COUNT(*)
FROM clinical.billing
GROUP BY billing_id
HAVING COUNT(*) > 1

UNION ALL

SELECT 'diagnoses', diagnosis_id, COUNT(*)
FROM clinical.diagnoses
GROUP BY diagnosis_id
HAVING COUNT(*) > 1

UNION ALL

SELECT 'procedures', procedure_id, COUNT(*)
FROM clinical.procedures
GROUP BY procedure_id
HAVING COUNT(*) > 1

UNION ALL

SELECT 'providers', provider_id, COUNT(*)
FROM clinical.providers
GROUP BY provider_id
HAVING COUNT(*) > 1

UNION ALL

SELECT 'departments', department_id, COUNT(*)
FROM clinical.departments
GROUP BY department_id
HAVING COUNT(*) > 1

UNION ALL

SELECT 'specialties', specialty_id, COUNT(*)
FROM clinical.specialties
GROUP BY specialty_id
HAVING COUNT(*) > 1;

-- Test 2: Repeated provider NPI values
SELECT
    npi,
    COUNT(*) AS occurrences
FROM clinical.providers
WHERE npi IS NOT NULL
GROUP BY npi
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

-- Test 3: Repeated department names
SELECT
    department_name,
    COUNT(*) AS occurrences
FROM clinical.departments
WHERE department_name IS NOT NULL
GROUP BY department_name
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

-- Test 4: Repeated specialty names
SELECT
    specialty_name,
    COUNT(*) AS occurrences
FROM clinical.specialties
WHERE specialty_name IS NOT NULL
GROUP BY specialty_name
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;