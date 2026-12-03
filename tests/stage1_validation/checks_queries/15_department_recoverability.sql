-- Provider department history: how much can be recovered, and how sure can we be? (read-only)
-- Background from the audit: encounters.department_id is empty from Sep 2024 to Jun 2025 and filled from Jul 2025.
-- The back-tests hide department values we KNOW (filled months), guess them with a method, and compare the guess with the truth.
-- You can change the two dates below. The hidden window is the first 10 months of the filled period (same length as the real gap).
\set hidden_window_start '2025-07-01'
\set evidence_start '2026-05-01'

\echo ' 9A. Who sits behind the empty department values? Groups of providers '
WITH departments_seen_per_provider AS (
    SELECT provider_id, COUNT(DISTINCT department_id) AS departments_seen_when_filled
    FROM clinical.encounters
    WHERE department_id IS NOT NULL
    GROUP BY provider_id
),
empty_department_encounters AS (
    SELECT e.provider_id,
           (p.provider_id IS NOT NULL) AS provider_exists,
           COALESCE(d.departments_seen_when_filled, 0) AS departments_seen_when_filled
    FROM clinical.encounters e
    LEFT JOIN clinical.providers p ON p.provider_id = e.provider_id
    LEFT JOIN departments_seen_per_provider d ON d.provider_id = e.provider_id
    WHERE e.department_id IS NULL
)
SELECT CASE WHEN NOT provider_exists                   THEN '1 provider is not in the providers table'
            WHEN departments_seen_when_filled = 0      THEN '2 provider has no filled encounter (current department only)'
            WHEN departments_seen_when_filled = 1      THEN '3 provider stayed in one department when filled'
            ELSE                                            '4 provider moved between departments when filled'
       END AS provider_group,
       COUNT(*)                    AS empty_department_encounters,
       COUNT(DISTINCT provider_id) AS providers,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS percent_of_empty_encounters
FROM empty_department_encounters
GROUP BY 1
ORDER BY 1;

\echo ' 9B. Back-test 1: how often is the provider current department the right guess, month by month? '
SELECT date_trunc('month', e.admission_date)::date AS admission_month,
       COUNT(*) AS filled_encounters,
       COUNT(*) FILTER (WHERE e.department_id = p.department_id) AS current_department_correct,
       ROUND(100.0 * COUNT(*) FILTER (WHERE e.department_id = p.department_id) / COUNT(*), 1) AS correct_percent
FROM clinical.encounters e
JOIN clinical.providers p ON p.provider_id = e.provider_id
WHERE e.department_id IS NOT NULL
GROUP BY 1
ORDER BY 1;

\echo ' 9C. Back-test 2: hide the first months of the filled period, guess two ways, compare with the truth '
WITH departments_seen_per_provider AS (
    SELECT provider_id, COUNT(DISTINCT department_id) AS departments_seen_when_filled
    FROM clinical.encounters
    WHERE department_id IS NOT NULL
    GROUP BY provider_id
),
first_department_in_evidence_period AS (
    SELECT DISTINCT ON (e.provider_id) e.provider_id, e.department_id AS carried_back_department_id
    FROM clinical.encounters e
    WHERE e.department_id IS NOT NULL
      AND e.admission_date >= DATE :'evidence_start'
    ORDER BY e.provider_id, e.admission_date, e.encounter_id
),
hidden_encounters AS (
    SELECT e.department_id AS true_department_id,
           f.carried_back_department_id,
           p.department_id AS current_department_id,
           CASE WHEN COALESCE(s.departments_seen_when_filled, 0) <= 1 THEN 'provider in one department'
                ELSE 'provider moved between departments' END AS provider_group
    FROM clinical.encounters e
    LEFT JOIN clinical.providers p ON p.provider_id = e.provider_id
    LEFT JOIN first_department_in_evidence_period f ON f.provider_id = e.provider_id
    LEFT JOIN departments_seen_per_provider s ON s.provider_id = e.provider_id
    WHERE e.department_id IS NOT NULL
      AND e.admission_date >= DATE :'hidden_window_start'
      AND e.admission_date <  DATE :'evidence_start'
)
SELECT COALESCE(provider_group, 'all hidden encounters') AS provider_group,
       COUNT(*) AS hidden_encounters,
       COUNT(*) FILTER (WHERE carried_back_department_id IS NOT NULL)            AS carry_back_possible,
       COUNT(*) FILTER (WHERE carried_back_department_id = true_department_id)   AS carry_back_correct,
       COUNT(*) FILTER (WHERE current_department_id = true_department_id)        AS current_department_correct
FROM hidden_encounters
GROUP BY ROLLUP (provider_group)
ORDER BY provider_group NULLS LAST;

\echo ' 9D. Back-test 3: infer the department from the provider specialty inside the provider current hospital '
WITH tested_encounters AS (
    SELECT e.department_id AS true_department_id,
           p.department_id AS current_department_id,
           (SELECT COUNT(*) FROM clinical.departments d
             WHERE d.hospital_id = current_department.hospital_id
               AND d.department_name = s.specialty_name)            AS candidate_department_count,
           (SELECT MIN(d.department_id) FROM clinical.departments d
             WHERE d.hospital_id = current_department.hospital_id
               AND d.department_name = s.specialty_name)            AS inferred_department_id
    FROM clinical.encounters e
    JOIN clinical.providers   p                  ON p.provider_id = e.provider_id
    JOIN clinical.departments current_department ON current_department.department_id = p.department_id
    JOIN clinical.specialties s                  ON s.specialty_id = p.specialty_id
    WHERE e.department_id IS NOT NULL
)
SELECT COUNT(*) AS tested_encounters,
       COUNT(*) FILTER (WHERE candidate_department_count = 1) AS exactly_one_candidate,
       COUNT(*) FILTER (WHERE candidate_department_count = 1
                          AND inferred_department_id = true_department_id) AS specialty_rule_correct,
       COUNT(*) FILTER (WHERE candidate_department_count = 1
                          AND current_department_id = true_department_id)  AS current_department_correct_same_rows
FROM tested_encounters;

\echo ' 9E. Where history stops: hire dates against the extract window '
SELECT (SELECT MIN(admission_date) FROM clinical.encounters) AS extract_first_admission,
       COUNT(*)                                              AS providers,
       COUNT(*) FILTER (WHERE p.hired_at IS NULL)            AS hire_date_empty,
       COUNT(*) FILTER (WHERE p.hired_at < (SELECT MIN(admission_date) FROM clinical.encounters)) AS hired_before_extract_start,
       COUNT(*) FILTER (WHERE p.hired_at >= (SELECT MIN(admission_date) FROM clinical.encounters)) AS hired_during_extract,
       (SELECT COUNT(*) FROM clinical.encounters e
         JOIN clinical.providers pp ON pp.provider_id = e.provider_id
        WHERE e.admission_date < pp.hired_at)                AS encounters_before_provider_hire_date
FROM clinical.providers p;