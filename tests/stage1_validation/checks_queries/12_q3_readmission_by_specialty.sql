-- Q3 corrected baseline: sequence ALL encounters before filtering to discharges.
-- Readmission = the same patient's next encounter starts 0-30 days after discharge.
-- Specialty is provisionally taken from the provider on the discharging encounter.
-- Same-day returns are included here; report them separately if the agreed definition changes.
WITH sequenced_visits AS (
    SELECT e.encounter_id, e.patient_id, e.provider_id,
           e.admission_date, e.discharge_date,
           LEAD(e.admission_date) OVER (
               PARTITION BY e.patient_id
               ORDER BY e.admission_date, e.encounter_id
           ) AS next_admission_date
    FROM clinical.encounters e
),
discharged_visits AS (
    SELECT * FROM sequenced_visits
    WHERE discharge_date IS NOT NULL
)
SELECT COALESCE(s.specialty_name, 'Unknown specialty') AS specialty_name,
       COUNT(*) AS discharge_count,
       COUNT(*) FILTER (
           WHERE next_admission_date - discharge_date BETWEEN 0 AND 30
       ) AS readmission_count,
       ROUND(100.0 * COUNT(*) FILTER (
           WHERE next_admission_date - discharge_date BETWEEN 0 AND 30
       ) / COUNT(*), 1) AS readmission_rate_percent
FROM discharged_visits v
LEFT JOIN clinical.providers p ON p.provider_id = v.provider_id
LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
GROUP BY 1
ORDER BY 1;
