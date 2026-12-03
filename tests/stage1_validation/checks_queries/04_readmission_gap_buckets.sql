-- Sequence all encounters first, then classify each encounter by discharge/next-admission gap.
WITH seq AS (
    SELECT encounter_id, patient_id, admission_date, discharge_date,
           LEAD(admission_date) OVER (
               PARTITION BY patient_id ORDER BY admission_date, encounter_id
           ) AS next_admission
    FROM clinical.encounters
)
SELECT CASE
         WHEN discharge_date IS NULL THEN '1 no discharge date'
         WHEN next_admission IS NULL THEN '2 no later encounter'
         WHEN next_admission - discharge_date < 0 THEN '3 next starts before discharge (overlap)'
         WHEN next_admission - discharge_date = 0 THEN '4 same day (0 days)'
         WHEN next_admission - discharge_date <= 30 THEN '5 within 1-30 days'
         ELSE '6 more than 30 days'
       END AS gap_bucket,
       COUNT(*) AS encounters
FROM seq
GROUP BY 1
ORDER BY 1;
