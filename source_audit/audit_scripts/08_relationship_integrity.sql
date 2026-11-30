-- Follow-up 2: Missing referenced records

-- Test 1: Encounters referencing missing patients
SELECT COUNT(*) AS missing_patients
FROM clinical.encounters e
LEFT JOIN clinical.patients p
    ON e.patient_id = p.patient_id
WHERE p.patient_id IS NULL;


-- Test 2: Encounters referencing missing providers
SELECT COUNT(*) AS missing_providers
FROM clinical.encounters e
LEFT JOIN clinical.providers p
    ON e.provider_id = p.provider_id
WHERE e.provider_id IS NOT NULL
  AND p.provider_id IS NULL;


-- Test 3: Encounters referencing missing departments
SELECT COUNT(*) AS missing_departments
FROM clinical.encounters e
LEFT JOIN clinical.departments d
    ON e.department_id = d.department_id
WHERE e.department_id IS NOT NULL
  AND d.department_id IS NULL;


-- Test 4: Encounters referencing missing specialties
SELECT COUNT(*) AS missing_specialties
FROM clinical.encounters e
LEFT JOIN clinical.specialties s
    ON e.specialty_id = s.specialty_id
WHERE e.specialty_id IS NOT NULL
  AND s.specialty_id IS NULL;


-- Test 5: Billing referencing missing encounters
SELECT COUNT(*) AS billing_without_encounters
FROM clinical.billing b
LEFT JOIN clinical.encounters e
    ON b.encounter_id = e.encounter_id
WHERE e.encounter_id IS NULL;


-- Test 6: Diagnoses referencing missing encounters
SELECT COUNT(*) AS diagnoses_without_encounters
FROM clinical.diagnoses d
LEFT JOIN clinical.encounters e
    ON d.encounter_id = e.encounter_id
WHERE e.encounter_id IS NULL;


-- Test 7: Procedures referencing missing encounters
SELECT COUNT(*) AS procedures_without_encounters
FROM clinical.procedures p
LEFT JOIN clinical.encounters e
    ON p.encounter_id = e.encounter_id
WHERE e.encounter_id IS NULL;