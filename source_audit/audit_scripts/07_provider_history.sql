-- 07 Provider history: what can we recover, and what is lost?
-- Department is only filled in from 2025-07-01 (see 02), so department evidence covers 14 of 24 months.

\echo ' 7A. How many different departments does each provider appear in? '
SELECT departments_seen, COUNT(*) AS providers
FROM (SELECT provider_id, COUNT(DISTINCT department_id) AS departments_seen
      FROM clinical.encounters
      WHERE department_id IS NOT NULL AND provider_id IN (SELECT provider_id FROM clinical.providers)
      GROUP BY provider_id) per_provider
GROUP BY departments_seen ORDER BY departments_seen;

\echo ' 7B. How many times does a provider change department, in date order? (1 = clean move, many = scattered) '
SELECT department_changes, COUNT(*) AS providers
FROM (SELECT provider_id,
             COUNT(*) FILTER (WHERE department_id <> previous_department_id) AS department_changes
      FROM (SELECT provider_id, department_id,
                   LAG(department_id) OVER (PARTITION BY provider_id ORDER BY admission_date, encounter_id) AS previous_department_id
            FROM clinical.encounters
            WHERE department_id IS NOT NULL AND provider_id IN (SELECT provider_id FROM clinical.providers)) ordered
      GROUP BY provider_id) per_provider
GROUP BY department_changes ORDER BY department_changes;

\echo ' 7C. Does the provider current department match their latest encounter department? '
SELECT COUNT(*) AS providers_compared,
       COUNT(*) FILTER (WHERE latest.department_id = p.department_id) AS current_matches_latest_encounter
FROM clinical.providers p
JOIN (SELECT DISTINCT ON (provider_id) provider_id, department_id
      FROM clinical.encounters
      WHERE department_id IS NOT NULL
      ORDER BY provider_id, admission_date DESC, encounter_id DESC) latest ON latest.provider_id = p.provider_id;

\echo ' 7D. Providers with no department evidence at all '
SELECT COUNT(*) AS providers,
       COUNT(*) FILTER (WHERE NOT EXISTS (SELECT 1 FROM clinical.encounters e
                                          WHERE e.provider_id = p.provider_id AND e.department_id IS NOT NULL)) AS providers_with_no_department_evidence
FROM clinical.providers p;

\echo ' 7E. Specialty is never empty: how many specialties does each provider appear in? '
SELECT specialties_seen, COUNT(*) AS providers
FROM (SELECT provider_id, COUNT(DISTINCT specialty_id) AS specialties_seen
      FROM clinical.encounters
      WHERE provider_id IN (SELECT provider_id FROM clinical.providers)
      GROUP BY provider_id) per_provider
GROUP BY specialties_seen ORDER BY specialties_seen;