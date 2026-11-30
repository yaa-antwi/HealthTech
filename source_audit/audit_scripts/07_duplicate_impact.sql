-- Follow-up 1: Quantify potential duplicate records

-- Test 1: Duplicate encounter impact
WITH duplicate_groups AS (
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
)
SELECT
    COUNT(*) AS duplicate_groups,
    SUM(occurrences) AS rows_in_duplicate_groups,
    SUM(occurrences - 1) AS excess_rows
FROM duplicate_groups;


-- Test 2: Duplicate billing impact
WITH duplicate_groups AS (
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
)
SELECT
    COUNT(*) AS duplicate_groups,
    SUM(occurrences) AS rows_in_duplicate_groups,
    SUM(occurrences - 1) AS excess_rows,
    SUM(charge_amount * (occurrences - 1)) AS potential_duplicated_charge
FROM duplicate_groups;