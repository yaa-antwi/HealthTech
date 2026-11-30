-- Investigation 4: Is any fact stored twice?

-- Test 1: Potential duplicate encounter records
SELECT
    patient_id,
    provider_id,
    department_id,
    visit_type,
    admission_date,
    discharge_date,
    COUNT(*) AS occurrences
FROM clinical.encounters
GROUP BY
    patient_id,
    provider_id,
    department_id,
    visit_type,
    admission_date,
    discharge_date
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

-- Test 2: Potential duplicate billing records
SELECT
    encounter_id,
    charge_amount,
    payer_type,
    billed_at,
    paid_amount,
    payment_status,
    COUNT(*) AS occurrences
FROM clinical.billing
GROUP BY
    encounter_id,
    charge_amount,
    payer_type,
    billed_at,
    paid_amount,
    payment_status
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

-- Test 3: Potential duplicate diagnosis records
SELECT
    encounter_id,
    icd10_code,
    icd10_description,
    is_primary,
    diagnosed_at,
    COUNT(*) AS occurrences
FROM clinical.diagnoses
GROUP BY
    encounter_id,
    icd10_code,
    icd10_description,
    is_primary,
    diagnosed_at
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;

-- Test 4: Potential duplicate procedure records
SELECT
    encounter_id,
    cpt_code,
    cpt_description,
    performed_at,
    provider_id,
    COUNT(*) AS occurrences
FROM clinical.procedures
GROUP BY
    encounter_id,
    cpt_code,
    cpt_description,
    performed_at,
    provider_id
HAVING COUNT(*) > 1
ORDER BY occurrences DESC;