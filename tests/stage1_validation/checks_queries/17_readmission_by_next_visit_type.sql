-- Compare same-day and 1-30 day returns by the type of the next encounter.
-- Sequence all encounters first; only then exclude rows without a discharge date.

WITH seq AS (
    SELECT
        patient_id,
        encounter_id,
        discharge_date,
        LEAD(admission_date) OVER w AS next_admission,
        LEAD(visit_type) OVER w AS next_visit_type
    FROM clinical.encounters
    WINDOW w AS (
        PARTITION BY patient_id
        ORDER BY admission_date, encounter_id
    )
)
SELECT
    next_visit_type,
    count(*) FILTER (
        WHERE next_admission - discharge_date = 0
    ) AS same_day,
    count(*) FILTER (
        WHERE next_admission - discharge_date BETWEEN 1 AND 30
    ) AS days_1_to_30
FROM seq
WHERE discharge_date IS NOT NULL
GROUP BY next_visit_type
ORDER BY next_visit_type;
