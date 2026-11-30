-- Follow-up 4: Provider and specialty attribution

-- Test 1: Encounters where provider department
-- differs from encounter department
SELECT
    COUNT(*) AS department_mismatches
FROM clinical.encounters e
JOIN clinical.providers p
    ON e.provider_id = p.provider_id
WHERE e.department_id IS NOT NULL
  AND p.department_id IS NOT NULL
  AND e.department_id <> p.department_id;


-- Test 2: Encounters where provider specialty
-- differs from encounter specialty
SELECT
    COUNT(*) AS specialty_mismatches
FROM clinical.encounters e
JOIN clinical.providers p
    ON e.provider_id = p.provider_id
WHERE e.specialty_id IS NOT NULL
  AND p.specialty_id IS NOT NULL
  AND e.specialty_id <> p.specialty_id;


-- Test 3: Providers with missing department assignments
SELECT
    COUNT(*) AS providers_without_department
FROM clinical.providers
WHERE department_id IS NULL;


-- Test 4: Providers with missing specialty assignments
SELECT
    COUNT(*) AS providers_without_specialty
FROM clinical.providers
WHERE specialty_id IS NULL;


-- Test 5: Provider department and specialty assignments
SELECT
    provider_id,
    department_id,
    specialty_id,
    hired_at,
    active
FROM clinical.providers
ORDER BY provider_id;