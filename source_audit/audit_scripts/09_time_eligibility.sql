-- Follow-up 3: Time-based eligibility

-- Test 1: Missing discharge dates by visit type
SELECT
    visit_type,
    COUNT(*) AS encounters,
    COUNT(*) FILTER (
        WHERE discharge_date IS NULL
    ) AS missing_discharge_dates
FROM clinical.encounters
GROUP BY visit_type
ORDER BY visit_type;


-- Test 2: Discharge before admission by visit type
SELECT
    visit_type,
    COUNT(*) AS invalid_date_order
FROM clinical.encounters
WHERE discharge_date < admission_date
GROUP BY visit_type
ORDER BY visit_type;


-- Test 3: Check how many encounters have usable
-- admission and discharge dates
SELECT
    COUNT(*) AS total_encounters,
    COUNT(*) FILTER (
        WHERE admission_date IS NOT NULL
          AND discharge_date IS NOT NULL
          AND discharge_date >= admission_date
    ) AS usable_date_pairs,
    COUNT(*) FILTER (
        WHERE admission_date IS NOT NULL
          AND (
              discharge_date IS NULL
              OR discharge_date < admission_date
          )
    ) AS unusable_date_pairs
FROM clinical.encounters;