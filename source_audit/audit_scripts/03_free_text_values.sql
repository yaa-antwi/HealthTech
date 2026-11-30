-- Investigation 3: Which values are free text?

SELECT 'visit_type' AS column_name, visit_type AS value, COUNT(*) AS occurrences
FROM clinical.encounters
GROUP BY visit_type

UNION ALL

SELECT 'admission_source', admission_source, COUNT(*)
FROM clinical.encounters
GROUP BY admission_source

UNION ALL

SELECT 'discharge_disposition', discharge_disposition, COUNT(*)
FROM clinical.encounters
GROUP BY discharge_disposition

UNION ALL

SELECT 'payer_type', payer_type, COUNT(*)
FROM clinical.billing
GROUP BY payer_type

UNION ALL

SELECT 'payment_status', payment_status, COUNT(*)
FROM clinical.billing
GROUP BY payment_status

UNION ALL

SELECT 'sex', sex, COUNT(*)
FROM clinical.patients
GROUP BY sex

UNION ALL

SELECT 'specialty_name', specialty_name, COUNT(*)
FROM clinical.specialties
GROUP BY specialty_name

UNION ALL

SELECT 'department_name', department_name, COUNT(*)
FROM clinical.departments
GROUP BY department_name

ORDER BY column_name, occurrences DESC;