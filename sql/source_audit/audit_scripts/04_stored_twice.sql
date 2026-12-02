-- 04 Is any fact stored twice?

\echo ' 4A. Duplicate encounters (same patient, provider, department, type and dates) '
SELECT COUNT(*) AS duplicate_groups, COALESCE(SUM(copies - 1), 0) AS extra_rows
FROM (SELECT COUNT(*) AS copies FROM clinical.encounters
      GROUP BY patient_id, provider_id, department_id, visit_type, admission_date, discharge_date
      HAVING COUNT(*) > 1) x;

\echo ' 4B. Duplicate billing rows '
SELECT COUNT(*) AS duplicate_groups, COALESCE(SUM(copies - 1), 0) AS extra_rows,
       COALESCE(SUM(charge_amount * (copies - 1)), 0) AS extra_charged
FROM (SELECT charge_amount, COUNT(*) AS copies FROM clinical.billing
      GROUP BY encounter_id, charge_amount, payer_type, billed_at, paid_amount, payment_status
      HAVING COUNT(*) > 1) x;

\echo ' 4C. Duplicate diagnosis and procedure rows '
SELECT 'diagnoses' AS table_name, COUNT(*) AS duplicate_groups, COALESCE(SUM(copies - 1), 0) AS extra_rows
FROM (SELECT COUNT(*) AS copies FROM clinical.diagnoses
      GROUP BY encounter_id, icd10_code, is_primary, diagnosed_at HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'procedures', COUNT(*), COALESCE(SUM(copies - 1), 0)
FROM (SELECT COUNT(*) AS copies FROM clinical.procedures
      GROUP BY encounter_id, cpt_code, performed_at, provider_id HAVING COUNT(*) > 1) x;

\echo ' 4D. Extra encounter copies that also carry billing (would double revenue) '
SELECT COUNT(*) AS extra_copies_with_billing
FROM clinical.encounters e
WHERE EXISTS (SELECT 1 FROM clinical.billing b WHERE b.encounter_id = e.encounter_id)
  AND e.encounter_id NOT IN (SELECT MIN(encounter_id) FROM clinical.encounters
                             GROUP BY patient_id, provider_id, department_id, visit_type, admission_date, discharge_date);

\echo ' 4E. Copies that can disagree: encounter vs the provider current record '
SELECT COUNT(*) AS encounters_compared,
       COUNT(*) FILTER (WHERE e.specialty_id <> p.specialty_id) AS specialty_differs,
       COUNT(*) FILTER (WHERE e.department_id <> p.department_id) AS department_differs
FROM clinical.encounters e JOIN clinical.providers p ON p.provider_id = e.provider_id;

\echo ' 4F. Copies in the same encounter: department name vs specialty name '
SELECT COUNT(*) AS encounters_with_both,
       COUNT(*) FILTER (WHERE d.department_name <> s.specialty_name) AS names_differ
FROM clinical.encounters e
JOIN clinical.departments d ON d.department_id = e.department_id
JOIN clinical.specialties s ON s.specialty_id = e.specialty_id;

\echo ' 4G. Hospital name stored on every department row '
SELECT COUNT(*) AS department_rows, COUNT(DISTINCT hospital_id) AS hospital_ids, COUNT(DISTINCT hospital_name) AS hospital_names
FROM clinical.departments;

\echo ' 4H. Do duplicate billing rows overlap with billing that has no encounter? '
SELECT COUNT(*) AS duplicate_groups_among_orphan_billing, COALESCE(SUM(copies - 1), 0) AS extra_rows
FROM (SELECT COUNT(*) AS copies
      FROM clinical.billing b
      WHERE NOT EXISTS (SELECT 1 FROM clinical.encounters e WHERE e.encounter_id = b.encounter_id)
      GROUP BY encounter_id, charge_amount, payer_type, billed_at, paid_amount, payment_status
      HAVING COUNT(*) > 1) x;

\echo ' 4I. When visit and doctor specialty differ, which one does the department agree with? =='
SELECT COUNT(*) AS disagreeing_visits_with_a_department,
       COUNT(*) FILTER (WHERE d.department_name = doctor_specialty.specialty_name) AS department_agrees_with_doctor,
       COUNT(*) FILTER (WHERE d.department_name = visit_specialty.specialty_name) AS department_agrees_with_visit
FROM clinical.encounters e
JOIN clinical.providers p ON p.provider_id = e.provider_id
JOIN clinical.departments d ON d.department_id = e.department_id
JOIN clinical.specialties visit_specialty ON visit_specialty.specialty_id = e.specialty_id
JOIN clinical.specialties doctor_specialty ON doctor_specialty.specialty_id = p.specialty_id
WHERE e.specialty_id <> p.specialty_id;