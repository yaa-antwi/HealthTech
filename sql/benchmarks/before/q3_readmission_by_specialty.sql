-- Q3: Which specialties keep readmitting patients?
-- Readmission = a discharge, then the same patient's next encounter starts
-- 0 to 30 days after that discharge (same rule as audit test 6E).
-- Specialty comes from the provider's record of the discharging visit (provisional).
-- Totals should tie to 6E: 138,123 discharges and 33,352 returned within 30 days (full sample).
WITH discharged_visits AS (
    SELECT e.patient_id, e.provider_id, e.admission_date, e.discharge_date, e.encounter_id
    FROM clinical.encounters e
    WHERE e.discharge_date IS NOT NULL
),
visits_with_next_admission AS (
    SELECT provider_id,
           discharge_date,
           LEAD(admission_date) OVER (PARTITION BY patient_id
                                      ORDER BY admission_date, encounter_id) AS next_admission_date
    FROM discharged_visits
)
SELECT COALESCE(s.specialty_name, 'Unknown specialty')                      AS specialty_name,
       COUNT(*)                                                             AS discharge_count,
       COUNT(*) FILTER (WHERE v.next_admission_date - v.discharge_date
                              BETWEEN 0 AND 30)                             AS readmission_count,
       ROUND(100.0 * COUNT(*) FILTER (WHERE v.next_admission_date - v.discharge_date
                                            BETWEEN 0 AND 30) / COUNT(*), 1) AS readmission_rate_percent
FROM visits_with_next_admission v
LEFT JOIN clinical.providers   p ON p.provider_id  = v.provider_id
LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
GROUP BY 1
ORDER BY 1;