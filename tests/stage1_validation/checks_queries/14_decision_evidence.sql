-- Evidence for the open decisions (read-only, clinical schema untouched).
-- 10A and 10B/10C feed the Q1 distinct-patient decision and the Q4 revenue decision.
-- 10D feeds the visit-specialty decision (what to do with the 617 rows that test 4I could not check).

\echo ' 10A. Q1 distinct patients: do the rows of the report add up to the real monthly total? '
WITH visits AS (
    SELECT date_trunc('month', e.admission_date)::date AS admission_month,
           COALESCE(s.specialty_name, 'Unknown specialty') AS specialty_name,
           e.visit_type,
           e.patient_id
    FROM clinical.encounters e
    LEFT JOIN clinical.providers   p ON p.provider_id  = e.provider_id
    LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
),
patients_per_report_row AS (
    SELECT admission_month, specialty_name, visit_type,
           COUNT(DISTINCT patient_id) AS distinct_patients_in_row
    FROM visits
    GROUP BY admission_month, specialty_name, visit_type
),
sum_of_report_rows AS (
    SELECT admission_month, SUM(distinct_patients_in_row) AS sum_of_row_counts
    FROM patients_per_report_row
    GROUP BY admission_month
),
real_monthly_totals AS (
    SELECT admission_month, COUNT(DISTINCT patient_id) AS distinct_patients_in_month
    FROM visits
    GROUP BY admission_month
)
SELECT t.admission_month,
       t.distinct_patients_in_month,
       r.sum_of_row_counts,
       r.sum_of_row_counts - t.distinct_patients_in_month AS counted_more_than_once,
       ROUND(100.0 * (r.sum_of_row_counts - t.distinct_patients_in_month) / t.distinct_patients_in_month, 1) AS overcount_percent
FROM real_monthly_totals t
JOIN sum_of_report_rows r USING (admission_month)
ORDER BY t.admission_month;

\echo ' 10B. Q4 month choice: how far apart are billed_at and the encounter admission month? '
SELECT COUNT(*) AS billing_rows_with_an_encounter,
       COUNT(*) FILTER (WHERE date_trunc('month', b.billed_at) <> date_trunc('month', e.admission_date)) AS rows_in_a_different_month,
       ROUND(100.0 * COUNT(*) FILTER (WHERE date_trunc('month', b.billed_at) <> date_trunc('month', e.admission_date))
             / COUNT(*), 1) AS different_month_percent,
       SUM(b.charge_amount) FILTER (WHERE date_trunc('month', b.billed_at) <> date_trunc('month', e.admission_date)) AS charged_in_a_different_month,
       MIN(b.billed_at - e.admission_date)                                          AS fewest_days_to_bill,
       percentile_cont(0.5)  WITHIN GROUP (ORDER BY b.billed_at - e.admission_date) AS median_days_to_bill,
       percentile_cont(0.95) WITHIN GROUP (ORDER BY b.billed_at - e.admission_date) AS ninety_fifth_percentile_days,
       MAX(b.billed_at - e.admission_date)                                          AS most_days_to_bill
FROM clinical.billing b
JOIN clinical.encounters e ON e.encounter_id = b.encounter_id;

\echo ' 10C. Q4 revenue meaning: charged versus paid, by payment status '
SELECT payment_status,
       COUNT(*)           AS billing_rows,
       SUM(charge_amount) AS total_charged,
       SUM(paid_amount)   AS total_paid,
       ROUND(100.0 * SUM(paid_amount) / NULLIF(SUM(charge_amount), 0), 1) AS paid_percent_of_charged,
       COUNT(*) FILTER (WHERE paid_amount IS NULL)             AS paid_amount_empty,
       COUNT(*) FILTER (WHERE paid_amount = 0)                 AS paid_amount_zero,
       COUNT(*) FILTER (WHERE paid_amount > charge_amount)     AS paid_more_than_charged
FROM clinical.billing
GROUP BY payment_status
ORDER BY payment_status;

\echo ' 10D. Visit specialty: are specialty disagreements spread evenly across months, including the empty-department months? '
SELECT date_trunc('month', e.admission_date)::date AS admission_month,
       COUNT(*) AS encounters,
       COUNT(*) FILTER (WHERE e.specialty_id <> p.specialty_id) AS specialty_differs,
       ROUND(100.0 * COUNT(*) FILTER (WHERE e.specialty_id <> p.specialty_id) / COUNT(*), 2) AS differs_percent,
       COUNT(*) FILTER (WHERE e.specialty_id <> p.specialty_id AND e.department_id IS NULL) AS differs_and_department_empty
FROM clinical.encounters e
JOIN clinical.providers p ON p.provider_id = e.provider_id
GROUP BY 1
ORDER BY 1;