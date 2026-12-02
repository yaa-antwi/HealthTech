-- 06 What does the schema say about time?

\echo ' 6A. Date ranges '
SELECT 'encounter admission' AS date_column, MIN(admission_date) AS earliest, MAX(admission_date) AS latest FROM clinical.encounters
UNION ALL SELECT 'encounter discharge', MIN(discharge_date), MAX(discharge_date) FROM clinical.encounters
UNION ALL SELECT 'diagnosis', MIN(diagnosed_at), MAX(diagnosed_at) FROM clinical.diagnoses
UNION ALL SELECT 'procedure', MIN(performed_at), MAX(performed_at) FROM clinical.procedures
UNION ALL SELECT 'billing', MIN(billed_at), MAX(billed_at) FROM clinical.billing
UNION ALL SELECT 'patient registered', MIN(registered_at), MAX(registered_at) FROM clinical.patients
UNION ALL SELECT 'provider hired', MIN(hired_at), MAX(hired_at) FROM clinical.providers;

\echo ' 6B. Date problems by visit type '
SELECT visit_type, COUNT(*) AS encounters,
       COUNT(*) FILTER (WHERE discharge_date IS NULL) AS discharge_empty,
       COUNT(*) FILTER (WHERE discharge_date < admission_date) AS discharge_before_admission
FROM clinical.encounters GROUP BY visit_type ORDER BY visit_type;

\echo ' 6C. Empty discharge: still in hospital, or old and never closed? '
SELECT COUNT(*) FILTER (WHERE admission_date >= DATE '2026-08-01') AS empty_discharge_in_last_month_of_data,
       COUNT(*) FILTER (WHERE admission_date < DATE '2026-08-01') AS empty_discharge_older_than_that
FROM clinical.encounters WHERE discharge_date IS NULL;

\echo ' 6D. Records dated outside their encounter '
SELECT 'procedures after 2026-08-31 (end of extract)' AS check_name, COUNT(*) AS rows FROM clinical.procedures WHERE performed_at > DATE '2026-08-31'
UNION ALL SELECT 'procedures before admission', COUNT(*) FROM clinical.procedures p JOIN clinical.encounters e ON e.encounter_id = p.encounter_id WHERE p.performed_at < e.admission_date
UNION ALL SELECT 'procedures after discharge', COUNT(*) FROM clinical.procedures p JOIN clinical.encounters e ON e.encounter_id = p.encounter_id WHERE p.performed_at > e.discharge_date
UNION ALL SELECT 'diagnoses before admission', COUNT(*) FROM clinical.diagnoses d JOIN clinical.encounters e ON e.encounter_id = d.encounter_id WHERE d.diagnosed_at < e.admission_date
UNION ALL SELECT 'billing before admission', COUNT(*) FROM clinical.billing b JOIN clinical.encounters e ON e.encounter_id = b.encounter_id WHERE b.billed_at < e.admission_date;

\echo ' 6E. Readmission holes: who comes back within 30 days, by how they left? '
WITH encounters_with_next_admission AS (
    SELECT encounter_id,
           patient_id,
           discharge_disposition,
           discharge_date,
           LEAD(admission_date) OVER (
               PARTITION BY patient_id
               ORDER BY admission_date, encounter_id
           ) AS next_admission_date
    FROM clinical.encounters
)
SELECT discharge_disposition, COUNT(*) AS discharges,
       COUNT(*) FILTER (WHERE next_admission_date - discharge_date BETWEEN 0 AND 30) AS returned_within_30_days,
       COUNT(*) FILTER (WHERE next_admission_date < discharge_date) AS next_visit_starts_before_discharge
FROM encounters_with_next_admission
WHERE discharge_date IS NOT NULL
GROUP BY discharge_disposition
ORDER BY discharge_disposition;

\echo ' 6F. How many visits cross a month end? =='
SELECT visit_type, COUNT(*) AS visits_crossing_a_month_end
FROM clinical.encounters
WHERE discharge_date >= admission_date
  AND date_trunc('month', discharge_date) <> date_trunc('month', admission_date)
GROUP BY visit_type
ORDER BY visit_type;