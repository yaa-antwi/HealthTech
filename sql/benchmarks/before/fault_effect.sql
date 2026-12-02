-- Fault effects on the four answers (read-only, clinical schema untouched).
-- Each test shows an answer with the fault left in and with the fault removed.
-- Duplicate rules are the same as audit tests 4A and 4B (keep the lowest id of each copy group).

\echo ' 8A. Q1 effect: encounters counted with and without duplicate encounter copies '
WITH encounters_marked AS (
    SELECT e.visit_type,
           (e.encounter_id = MIN(e.encounter_id) OVER (PARTITION BY e.patient_id, e.provider_id, e.department_id,
                                                                    e.visit_type, e.admission_date, e.discharge_date)) AS is_first_copy
    FROM clinical.encounters e
)
SELECT visit_type,
       COUNT(*)                                       AS encounters_left_in,
       COUNT(*) FILTER (WHERE is_first_copy)          AS encounters_after_removing_duplicates,
       COUNT(*) FILTER (WHERE NOT is_first_copy)      AS extra_copies,
       ROUND(100.0 * COUNT(*) FILTER (WHERE NOT is_first_copy) / COUNT(*), 2) AS extra_copies_percent
FROM encounters_marked
GROUP BY visit_type
ORDER BY visit_type;

\echo ' 8B. Q1 effect: specialty from the provider record versus specialty stored on the encounter '
WITH counts_using_provider_specialty AS (
    SELECT date_trunc('month', e.admission_date)::date AS admission_month,
           COALESCE(s.specialty_name, 'Unknown specialty') AS specialty_name,
           e.visit_type, COUNT(*) AS encounter_count
    FROM clinical.encounters e
    LEFT JOIN clinical.providers   p ON p.provider_id  = e.provider_id
    LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
    GROUP BY 1, 2, 3
),
counts_using_encounter_specialty AS (
    SELECT date_trunc('month', e.admission_date)::date AS admission_month,
           COALESCE(s.specialty_name, 'Unknown specialty') AS specialty_name,
           e.visit_type, COUNT(*) AS encounter_count
    FROM clinical.encounters e
    LEFT JOIN clinical.specialties s ON s.specialty_id = e.specialty_id
    GROUP BY 1, 2, 3
),
compared_cells AS (
    SELECT COALESCE(a.encounter_count, 0) AS provider_based_count,
           COALESCE(b.encounter_count, 0) AS encounter_based_count
    FROM counts_using_provider_specialty a
    FULL JOIN counts_using_encounter_specialty b USING (admission_month, specialty_name, visit_type)
)
SELECT COUNT(*)                                                              AS cells_in_report,
       COUNT(*) FILTER (WHERE provider_based_count <> encounter_based_count) AS cells_that_change,
       (SUM(ABS(provider_based_count - encounter_based_count)) / 2)::bigint AS encounters_moved_between_cells,
       MAX(ABS(provider_based_count - encounter_based_count))                AS largest_change_in_one_cell
FROM compared_cells;

\echo ' 8C. Q3 effect: readmission rate by specialty, three ways '
WITH encounters_marked AS (
    SELECT e.patient_id, e.provider_id, e.encounter_id, e.admission_date, e.discharge_date,
           (e.encounter_id = MIN(e.encounter_id) OVER (PARTITION BY e.patient_id, e.provider_id, e.department_id,
                                                                    e.visit_type, e.admission_date, e.discharge_date)) AS is_first_copy
    FROM clinical.encounters e
),
variant_as_is AS (
    SELECT 'as_is' AS variant, provider_id, discharge_date,
           LEAD(admission_date) OVER (PARTITION BY patient_id ORDER BY admission_date, encounter_id) AS next_admission_date
    FROM encounters_marked
    WHERE discharge_date IS NOT NULL
),
variant_without_duplicates AS (
    SELECT 'without_duplicates' AS variant, provider_id, discharge_date,
           LEAD(admission_date) OVER (PARTITION BY patient_id ORDER BY admission_date, encounter_id) AS next_admission_date
    FROM encounters_marked
    WHERE discharge_date IS NOT NULL AND is_first_copy
),
variant_with_open_visits AS (
    SELECT 'with_open_visits' AS variant, provider_id, discharge_date,
           LEAD(admission_date) OVER (PARTITION BY patient_id ORDER BY admission_date, encounter_id) AS next_admission_date
    FROM encounters_marked
),
all_variants AS (
    SELECT * FROM variant_as_is
    UNION ALL SELECT * FROM variant_without_duplicates
    UNION ALL SELECT * FROM variant_with_open_visits
)
SELECT COALESCE(s.specialty_name, 'Unknown specialty') AS specialty_name,
       COUNT(*) FILTER (WHERE v.variant = 'as_is') AS discharges_as_is,
       ROUND(100.0 * COUNT(*) FILTER (WHERE v.variant = 'as_is'
                                        AND v.next_admission_date - v.discharge_date BETWEEN 0 AND 30)
             / NULLIF(COUNT(*) FILTER (WHERE v.variant = 'as_is'), 0), 1) AS rate_as_is_percent,
       ROUND(100.0 * COUNT(*) FILTER (WHERE v.variant = 'without_duplicates'
                                        AND v.next_admission_date - v.discharge_date BETWEEN 0 AND 30)
             / NULLIF(COUNT(*) FILTER (WHERE v.variant = 'without_duplicates'), 0), 1) AS rate_without_duplicates_percent,
       ROUND(100.0 * COUNT(*) FILTER (WHERE v.variant = 'with_open_visits'
                                        AND v.next_admission_date - v.discharge_date BETWEEN 0 AND 30)
             / NULLIF(COUNT(*) FILTER (WHERE v.variant = 'with_open_visits'
                                         AND v.discharge_date IS NOT NULL), 0), 1) AS rate_with_open_visits_percent
FROM all_variants v
LEFT JOIN clinical.providers   p ON p.provider_id  = v.provider_id
LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
GROUP BY 1
ORDER BY 1;

\echo ' 8D. Q4 effect: charged and paid totals with duplicate billing and billing with no encounter '
WITH billing_marked AS (
    SELECT b.charge_amount, b.paid_amount,
           (b.billing_id = MIN(b.billing_id) OVER (PARTITION BY b.encounter_id, b.charge_amount, b.payer_type,
                                                                b.billed_at, b.paid_amount, b.payment_status)) AS is_first_copy,
           EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = b.encounter_id) AS has_encounter
    FROM clinical.billing b
),
scenarios AS (
    SELECT 'as is' AS scenario, 1 AS sort_order, charge_amount, paid_amount FROM billing_marked
    UNION ALL SELECT 'without duplicate rows', 2, charge_amount, paid_amount FROM billing_marked WHERE is_first_copy
    UNION ALL SELECT 'without rows that have no encounter', 3, charge_amount, paid_amount FROM billing_marked WHERE has_encounter
    UNION ALL SELECT 'without both', 4, charge_amount, paid_amount FROM billing_marked WHERE is_first_copy AND has_encounter
)
SELECT scenario,
       COUNT(*)           AS billing_rows,
       SUM(charge_amount) AS total_charged,
       SUM(paid_amount)   AS total_paid,
       ROUND(100.0 * SUM(paid_amount) / SUM(charge_amount), 1) AS paid_percent_of_charged
FROM scenarios
GROUP BY scenario, sort_order
ORDER BY sort_order;

\echo ' 8E. Q2 effect: counting joined rows versus counting encounters '
SELECT (SELECT COUNT(*) FROM clinical.diagnoses d
        JOIN clinical.procedures pr ON pr.encounter_id = d.encounter_id)            AS joined_rows,
       (SELECT COUNT(*) FROM (SELECT DISTINCT d.encounter_id, d.icd10_code, pr.cpt_code
                              FROM clinical.diagnoses d
                              JOIN clinical.procedures pr ON pr.encounter_id = d.encounter_id) x) AS distinct_encounter_code_pairs;

\echo ' 8F. Q2 effect: code spellings and descriptions that split one code into several groups '
SELECT 'diagnosis (icd10)' AS code_type,
       COUNT(DISTINCT icd10_code)                           AS codes_as_stored,
       COUNT(DISTINCT upper(trim(icd10_code)))              AS codes_after_trim_and_upper_case,
       COUNT(DISTINCT (icd10_code, icd10_description))      AS code_and_description_pairs
FROM clinical.diagnoses
UNION ALL
SELECT 'procedure (cpt)',
       COUNT(DISTINCT cpt_code),
       COUNT(DISTINCT upper(trim(cpt_code))),
       COUNT(DISTINCT (cpt_code, cpt_description))
FROM clinical.procedures;