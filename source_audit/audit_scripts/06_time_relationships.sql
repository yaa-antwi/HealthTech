-- Investigation 6: What does the schema say about time?

-- Test 1: Encounter date ranges and missing dates
SELECT
    MIN(admission_date) AS earliest_admission,
    MAX(admission_date) AS latest_admission,
    COUNT(*) FILTER (WHERE admission_date IS NULL) AS missing_admission_dates,
    COUNT(*) FILTER (WHERE discharge_date IS NULL) AS missing_discharge_dates,
    COUNT(*) FILTER (
        WHERE discharge_date < admission_date
    ) AS discharge_before_admission
FROM clinical.encounters;

-- Test 2: Encounters discharged before admission
SELECT
    encounter_id,
    admission_date,
    discharge_date
FROM clinical.encounters
WHERE discharge_date < admission_date
ORDER BY admission_date;

-- Test 3: Diagnosis date ranges and missing dates
SELECT
    MIN(diagnosed_at) AS earliest_diagnosis,
    MAX(diagnosed_at) AS latest_diagnosis,
    COUNT(*) FILTER (WHERE diagnosed_at IS NULL) AS missing_diagnosis_dates
FROM clinical.diagnoses;

-- Test 4: Procedure date ranges and missing dates
SELECT
    MIN(performed_at) AS earliest_procedure,
    MAX(performed_at) AS latest_procedure,
    COUNT(*) FILTER (WHERE performed_at IS NULL) AS missing_procedure_dates
FROM clinical.procedures;

-- Test 5: Billing date ranges and missing dates
SELECT
    MIN(billed_at) AS earliest_billing,
    MAX(billed_at) AS latest_billing,
    COUNT(*) FILTER (WHERE billed_at IS NULL) AS missing_billing_dates
FROM clinical.billing;

-- Test 6: Patient registration date ranges
SELECT
    MIN(registered_at) AS earliest_registration,
    MAX(registered_at) AS latest_registration,
    COUNT(*) FILTER (WHERE registered_at IS NULL) AS missing_registration_dates
FROM clinical.patients;

-- Test 7: Provider hire date ranges
SELECT
    MIN(hired_at) AS earliest_hire_date,
    MAX(hired_at) AS latest_hire_date,
    COUNT(*) FILTER (WHERE hired_at IS NULL) AS missing_hire_dates
FROM clinical.providers;