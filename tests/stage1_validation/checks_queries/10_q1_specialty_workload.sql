-- Q1: How busy is each specialty, month by month?
-- Encounters and distinct patients, by visit type, per month.
-- Choices in this version (all provisional, all open decisions):
--   month comes from admission_date (decided)
--   specialty comes from the provider's record (leaning, supported by test 4I)
--   distinct patients are counted inside each row (month, specialty, visit type)
-- Nothing is removed or cleaned. Encounters with no provider show as 'Unknown specialty'.
SELECT date_trunc('month', e.admission_date)::date          AS admission_month,
       COALESCE(s.specialty_name, 'Unknown specialty')      AS specialty_name,
       e.visit_type                                         AS visit_type,
       COUNT(*)                                             AS encounter_count,
       COUNT(DISTINCT e.patient_id)                         AS distinct_patient_count
FROM clinical.encounters e
LEFT JOIN clinical.providers   p ON p.provider_id  = e.provider_id
LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;