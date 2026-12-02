-- Evidence used to rank the findings (read-only, clinical schema untouched).

\echo ' 11A. Readmission rate by specialty: as is, and leaving out discharges that ended in death or a planned readmission '
WITH discharged_visits AS (
    SELECT encounter_id, patient_id, provider_id, admission_date, discharge_date, discharge_disposition
    FROM clinical.encounters
    WHERE discharge_date IS NOT NULL
),
visits_with_next_admission AS (
    SELECT provider_id, discharge_date, discharge_disposition,
           LEAD(admission_date) OVER (PARTITION BY patient_id ORDER BY admission_date, encounter_id) AS next_admission_date
    FROM discharged_visits
)
SELECT COALESCE(s.specialty_name, 'Unknown specialty') AS specialty_name,
       ROUND(100.0 * COUNT(*) FILTER (WHERE v.next_admission_date - v.discharge_date BETWEEN 0 AND 30)
             / COUNT(*), 1) AS rate_as_is_percent,
       ROUND(100.0 * COUNT(*) FILTER (WHERE v.next_admission_date - v.discharge_date BETWEEN 0 AND 30
                                        AND v.discharge_disposition NOT IN ('expired', 'planned_readmission'))
             / NULLIF(COUNT(*) FILTER (WHERE v.discharge_disposition NOT IN ('expired', 'planned_readmission')), 0), 1)
             AS rate_without_death_and_planned_percent
FROM visits_with_next_admission v
LEFT JOIN clinical.providers   p ON p.provider_id  = v.provider_id
LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
GROUP BY 1
ORDER BY rate_as_is_percent DESC;

\echo ' 11B. Revenue rank by specialty: charged versus paid '
WITH revenue_by_specialty AS (
    SELECT COALESCE(s.specialty_name, 'Unknown specialty') AS specialty_name,
           SUM(b.charge_amount) AS total_charged,
           SUM(b.paid_amount)   AS total_paid
    FROM clinical.billing b
    LEFT JOIN clinical.encounters  e ON e.encounter_id = b.encounter_id
    LEFT JOIN clinical.providers   p ON p.provider_id  = e.provider_id
    LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
    GROUP BY 1
)
SELECT specialty_name,
       total_charged, RANK() OVER (ORDER BY total_charged DESC) AS rank_by_charged,
       total_paid,    RANK() OVER (ORDER BY total_paid DESC)    AS rank_by_paid
FROM revenue_by_specialty
ORDER BY total_charged DESC;

\echo ' 11C. How many encounters have billing, a diagnosis, a procedure, or a pair '
SELECT (SELECT COUNT(*) FROM clinical.encounters) AS encounters,
       (SELECT COUNT(DISTINCT b.encounter_id) FROM clinical.billing b
          JOIN clinical.encounters e ON e.encounter_id = b.encounter_id)    AS encounters_with_billing,
       (SELECT COUNT(DISTINCT d.encounter_id) FROM clinical.diagnoses d
          JOIN clinical.encounters e ON e.encounter_id = d.encounter_id)    AS encounters_with_diagnosis,
       (SELECT COUNT(DISTINCT p.encounter_id) FROM clinical.procedures p
          JOIN clinical.encounters e ON e.encounter_id = p.encounter_id)    AS encounters_with_procedure;

\echo ' 11D. Does an encounter ever involve more than one provider? Procedure provider against encounter provider '
SELECT COUNT(*) AS procedures,
       COUNT(*) FILTER (WHERE pr.provider_id = e.provider_id)  AS same_provider,
       COUNT(*) FILTER (WHERE pr.provider_id <> e.provider_id) AS different_provider,
       COUNT(*) FILTER (WHERE pr.provider_id <> e.provider_id AND ep.provider_id IS NULL) AS different_and_encounter_provider_unknown,
       COUNT(DISTINCT e.encounter_id) FILTER (WHERE pr.provider_id <> e.provider_id AND ep.provider_id IS NULL) AS encounters_where_procedure_provider_could_fill_the_gap
FROM clinical.procedures pr
JOIN clinical.encounters e ON e.encounter_id = pr.encounter_id
LEFT JOIN clinical.providers ep ON ep.provider_id = e.provider_id;

\echo ' 11E. Diagnosis codes: spellings as stored, and after putting the dot after the third character '
SELECT COUNT(DISTINCT icd10_code) AS codes_as_stored,
       COUNT(DISTINCT CASE WHEN icd10_code LIKE '%.%' OR length(icd10_code) <= 3 THEN icd10_code
                           ELSE substr(icd10_code, 1, 3) || '.' || substr(icd10_code, 4) END) AS codes_after_dot_rule,
       COUNT(*) FILTER (WHERE icd10_code NOT LIKE '%.%' AND length(icd10_code) > 3) AS rows_missing_the_dot,
       COUNT(*) AS diagnosis_rows
FROM clinical.diagnoses;