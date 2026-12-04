-- 02_seed_provider_history.sql
-- ONE-TIME seed of dim_provider_version (ADR-005). The refresh calls this only when the table is empty.
-- Why: the source keeps only each provider's CURRENT department. The past can only be rebuilt from the
-- departments written on encounters (filled from Jul 2025). After the seed, history is kept, never rebuilt.
--
-- Rules (ADR-005):
--   * A run of visits in one department is one version, dated by the first visit seen in it. Status: recorded.
--   * Before the first recorded visit:
--       provider is in the provider list AND showed one department only  -> carry back, status: inferred
--       provider moved, or is missing from the provider list              -> department empty, status: unknown
--   * Provider specialty is the current value on every version (no specialty history is known).

CREATE OR REPLACE FUNCTION reporting.seed_provider_history() RETURNS integer
LANGUAGE plpgsql AS $seed$
DECLARE
    extract_start_date date;
    versions_inserted  integer;
BEGIN
    SELECT min(admission_date) INTO extract_start_date FROM clinical.encounters;
    IF extract_start_date IS NULL THEN
        RETURN 0;
    END IF;

    CREATE TEMP TABLE seed_all_providers ON COMMIT DROP AS
    SELECT provider_id FROM clinical.providers
    UNION
    SELECT provider_id FROM clinical.encounters WHERE provider_id IS NOT NULL;

    -- visits with a recorded department, in order, with a flag where the department changes
    CREATE TEMP TABLE seed_department_runs ON COMMIT DROP AS
    WITH ordered_visits AS (
        SELECT provider_id, department_id, admission_date, encounter_id,
               CASE WHEN lag(department_id) OVER visit_order IS DISTINCT FROM department_id THEN 1 ELSE 0 END AS starts_new_run
        FROM clinical.encounters
        WHERE provider_id IS NOT NULL AND department_id IS NOT NULL
        WINDOW visit_order AS (PARTITION BY provider_id ORDER BY admission_date, encounter_id)
    ),
    numbered_visits AS (
        SELECT *, sum(starts_new_run) OVER (PARTITION BY provider_id ORDER BY admission_date, encounter_id
                                            ROWS UNBOUNDED PRECEDING) AS run_number
        FROM ordered_visits
    )
    SELECT provider_id, department_id, run_number, min(admission_date) AS run_start_date
    FROM numbered_visits
    GROUP BY provider_id, department_id, run_number;

    CREATE TEMP TABLE seed_provider_facts ON COMMIT DROP AS
    SELECT a.provider_id,
           (p.provider_id IS NOT NULL)                              AS is_in_provider_list,
           (SELECT count(DISTINCT r.department_id) FROM seed_department_runs r
             WHERE r.provider_id = a.provider_id)                   AS distinct_departments_seen,
           (SELECT r.department_id FROM seed_department_runs r
             WHERE r.provider_id = a.provider_id ORDER BY r.run_start_date LIMIT 1) AS first_department_seen,
           (SELECT min(r.run_start_date) FROM seed_department_runs r
             WHERE r.provider_id = a.provider_id)                   AS first_recorded_date,
           p.full_name, p.specialty_id, p.department_id AS current_department_id
    FROM seed_all_providers a
    LEFT JOIN clinical.providers p ON p.provider_id = a.provider_id;

    -- (1) the part before the first recorded visit
    INSERT INTO reporting.dim_provider_version
        (provider_id, full_name, specialty_id, department_id, valid_from, valid_to, is_current, department_status)
    SELECT f.provider_id, f.full_name, f.specialty_id,
           CASE WHEN f.is_in_provider_list AND f.distinct_departments_seen = 1 THEN f.first_department_seen END,
           extract_start_date,
           f.first_recorded_date - 1,
           false,
           CASE WHEN f.is_in_provider_list AND f.distinct_departments_seen = 1 THEN 'inferred' ELSE 'unknown' END
    FROM seed_provider_facts f
    WHERE f.first_recorded_date IS NOT NULL AND f.first_recorded_date > extract_start_date;

    -- (2) one version per run of recorded visits
    INSERT INTO reporting.dim_provider_version
        (provider_id, full_name, specialty_id, department_id, valid_from, valid_to, is_current, department_status)
    SELECT r.provider_id, f.full_name, f.specialty_id, r.department_id, r.run_start_date,
           COALESCE(lead(r.run_start_date) OVER (PARTITION BY r.provider_id ORDER BY r.run_start_date) - 1,
                    DATE '9999-12-31'),
           (lead(r.run_start_date) OVER (PARTITION BY r.provider_id ORDER BY r.run_start_date) IS NULL),
           'recorded'
    FROM seed_department_runs r
    JOIN seed_provider_facts f ON f.provider_id = r.provider_id;

    -- (3) providers with no recorded visit department at all: one open version from the extract start
    INSERT INTO reporting.dim_provider_version
        (provider_id, full_name, specialty_id, department_id, valid_from, valid_to, is_current, department_status)
    SELECT f.provider_id, f.full_name, f.specialty_id,
           CASE WHEN f.is_in_provider_list THEN f.current_department_id END,
           extract_start_date, DATE '9999-12-31', true,
           CASE WHEN f.is_in_provider_list AND f.current_department_id IS NOT NULL THEN 'inferred' ELSE 'unknown' END
    FROM seed_provider_facts f
    WHERE f.first_recorded_date IS NULL;

    GET DIAGNOSTICS versions_inserted = ROW_COUNT;

    UPDATE reporting.dim_provider_version v
    SET department_name = d.department_name, hospital_id = d.hospital_id, hospital_name = d.hospital_name
    FROM clinical.departments d
    WHERE d.department_id = v.department_id;

    RETURN (SELECT count(*) FROM reporting.dim_provider_version);
END
$seed$;
