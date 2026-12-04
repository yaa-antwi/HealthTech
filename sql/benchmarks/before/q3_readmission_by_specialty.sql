-- Q3: Which specialties keep readmitting patients?
-- Readmission = a discharge, then the same patient's next encounter starts
-- 1 to 30 days after that discharge (ADR-004). Same-day returns (0 days) are excluded and shown apart.
-- The earlier 0 to 30 version is kept as q3_readmission_by_specialty_old_0_to_30.sql (historical evidence).
-- Specialty comes from the provider's record of the discharging visit (provisional).
-- Build the full encounter sequence before filtering, so non-discharging encounters
-- remain eligible to be the next encounter.
WITH encounters_with_next_admission AS (
    SELECT encounter_id,
           patient_id,
           provider_id,
           admission_date,
           discharge_date,
           LEAD(admission_date) OVER (
               PARTITION BY patient_id
               ORDER BY admission_date, encounter_id
           ) AS next_admission_date
    FROM clinical.encounters
)
SELECT COALESCE(s.specialty_name, 'Unknown specialty')                      AS specialty_name,
       COUNT(*)                                                             AS discharge_count,
       COUNT(*) FILTER (WHERE v.next_admission_date - v.discharge_date
                              BETWEEN 1 AND 30)                             AS readmission_count,
       ROUND(100.0 * COUNT(*) FILTER (WHERE v.next_admission_date - v.discharge_date
                                            BETWEEN 1 AND 30) / COUNT(*), 1) AS readmission_rate_percent,
       COUNT(*) FILTER (WHERE v.next_admission_date - v.discharge_date = 0) AS same_day_return_count
FROM encounters_with_next_admission v
LEFT JOIN clinical.providers   p ON p.provider_id  = v.provider_id
LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
WHERE v.discharge_date IS NOT NULL
GROUP BY 1
ORDER BY 1;