-- 03 Free text: one spelling per meaning?

\echo ' 3A. Values in each category column '
SELECT 'visit_type' AS column_name, visit_type AS value, COUNT(*) AS occurrences FROM clinical.encounters GROUP BY visit_type
UNION ALL SELECT 'admission_source', admission_source, COUNT(*) FROM clinical.encounters GROUP BY admission_source
UNION ALL SELECT 'discharge_disposition', discharge_disposition, COUNT(*) FROM clinical.encounters GROUP BY discharge_disposition
UNION ALL SELECT 'payer_type', payer_type, COUNT(*) FROM clinical.billing GROUP BY payer_type
UNION ALL SELECT 'payment_status', payment_status, COUNT(*) FROM clinical.billing GROUP BY payment_status
UNION ALL SELECT 'sex', sex, COUNT(*) FROM clinical.patients GROUP BY sex
ORDER BY column_name, occurrences DESC;

\echo ' 3B. Money by payment status '
SELECT payment_status, COUNT(*) AS billing_rows, SUM(charge_amount) AS total_charged, SUM(paid_amount) AS total_paid
FROM clinical.billing GROUP BY payment_status ORDER BY payment_status;

\echo ' 3C. Diagnosis codes with more than one description '
SELECT COUNT(*) AS codes_with_many_descriptions
FROM (SELECT icd10_code FROM clinical.diagnoses GROUP BY icd10_code HAVING COUNT(DISTINCT icd10_description) > 1) x;