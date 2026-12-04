-- 005_refresh.sql
-- Load and refresh logic (ADR-004, ADR-005). Creates functions only; reads clinical, writes reporting only.
-- Run through scripts/run_refresh.sh, which opens the transaction, chooses the isolation level
-- and records a failure in a separate transaction after a rollback.
--
-- What one refresh does, in order:
--   1  lock the control row (a second refresh WAITS here), note the previous outcome, open a run row
--   2  update the small dimensions in place (keys stay stable)
--   3  keep provider history up to date (first run seeds it; later runs add versions, never rebuild)
--   4  rebuild the facts, bridges, lineage and pre-computed answers (DELETE then INSERT, not TRUNCATE,
--      so readers are never blocked and keep seeing the last committed version)
--   5  write reconciliation, mark the run succeeded, in the SAME transaction as the data

CREATE OR REPLACE FUNCTION reporting.clean_icd10_code(code_as_stored TEXT) RETURNS TEXT
LANGUAGE sql IMMUTABLE AS $$
    WITH cleaned AS (
        SELECT NULLIF(regexp_replace(upper(trim(code_as_stored)), '[^A-Z0-9]', '', 'g'), '') AS code
    )
    SELECT CASE
        WHEN code IS NULL THEN NULL
        WHEN length(code) > 3 THEN substr(code, 1, 3) || '.' || substr(code, 4)
        ELSE code
    END
    FROM cleaned
$$;

CREATE OR REPLACE FUNCTION reporting.date_key_of(some_date DATE) RETURNS INTEGER
LANGUAGE sql IMMUTABLE AS $$ SELECT to_char(some_date, 'YYYYMMDD')::integer $$;

-- ---------------------------------------------------------------------------------------------
-- One-time seed of provider history (ADR-005). Called by the refresh only while dim_provider is empty.
--   run of visits in one department  -> one version, dated by the first visit seen, evidence recorded
--   before the first recorded visit:
--     in the provider list AND one department only -> carry back, evidence inferred
--     mover, or missing from the provider list     -> department empty, evidence unknown
-- valid_to is exclusive: a version ends on the day the next one starts.
CREATE OR REPLACE FUNCTION reporting.seed_provider_history() RETURNS integer
LANGUAGE plpgsql AS $seed$
DECLARE
    extract_start_date DATE;
BEGIN
    SELECT min(admission_date) INTO extract_start_date FROM clinical.encounters;
    IF extract_start_date IS NULL THEN RETURN 0; END IF;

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
    ),
    runs AS (
        SELECT provider_id, department_id, run_number, min(admission_date) AS run_start_date
        FROM numbered_visits GROUP BY provider_id, department_id, run_number
    )
    -- two runs that start on the same day (a same-day flip): keep the later one
    SELECT DISTINCT ON (provider_id, run_start_date) provider_id, department_id, run_start_date
    FROM runs ORDER BY provider_id, run_start_date, run_number DESC;

    CREATE TEMP TABLE seed_provider_facts ON COMMIT DROP AS
    SELECT a.provider_id,
           (p.provider_id IS NOT NULL) AS is_in_provider_list,
           (SELECT count(DISTINCT r.department_id) FROM seed_department_runs r WHERE r.provider_id = a.provider_id) AS distinct_departments_seen,
           (SELECT r.department_id FROM seed_department_runs r WHERE r.provider_id = a.provider_id ORDER BY r.run_start_date LIMIT 1) AS first_department_seen,
           (SELECT min(r.run_start_date) FROM seed_department_runs r WHERE r.provider_id = a.provider_id) AS first_recorded_date,
           p.full_name, p.npi, p.active, p.hired_at, p.specialty_id, p.department_id AS current_department_id
    FROM (SELECT provider_id FROM clinical.providers
          UNION SELECT provider_id FROM clinical.encounters WHERE provider_id IS NOT NULL) a
    LEFT JOIN clinical.providers p ON p.provider_id = a.provider_id;

    -- (1) the stretch before the first recorded visit
    INSERT INTO reporting.dim_provider
        (provider_id, full_name, npi, active, hired_at, specialty_key, department_key, department_evidence, valid_from, valid_to, is_current)
    SELECT f.provider_id, f.full_name, f.npi, f.active, f.hired_at, sp.specialty_key, dp.department_key,
           CASE WHEN dp.department_key IS NOT NULL THEN 'inferred' ELSE 'unknown' END,
           extract_start_date, f.first_recorded_date, false
    FROM seed_provider_facts f
    LEFT JOIN reporting.dim_specialty sp ON sp.specialty_id = f.specialty_id
    LEFT JOIN reporting.dim_department dp
           ON dp.department_id = CASE WHEN f.is_in_provider_list AND f.distinct_departments_seen = 1 THEN f.first_department_seen END
    WHERE f.first_recorded_date IS NOT NULL AND f.first_recorded_date > extract_start_date;

    -- (2) one version per run of recorded visits
    INSERT INTO reporting.dim_provider
        (provider_id, full_name, npi, active, hired_at, specialty_key, department_key, department_evidence, valid_from, valid_to, is_current)
    SELECT r.provider_id, f.full_name, f.npi, f.active, f.hired_at, sp.specialty_key, dp.department_key,
           CASE WHEN dp.department_key IS NOT NULL THEN 'recorded' ELSE 'unknown' END,
           r.run_start_date,
           lead(r.run_start_date) OVER (PARTITION BY r.provider_id ORDER BY r.run_start_date),
           (lead(r.run_start_date) OVER (PARTITION BY r.provider_id ORDER BY r.run_start_date) IS NULL)
    FROM seed_department_runs r
    JOIN seed_provider_facts f ON f.provider_id = r.provider_id
    LEFT JOIN reporting.dim_specialty sp ON sp.specialty_id = f.specialty_id
    LEFT JOIN reporting.dim_department dp ON dp.department_id = r.department_id;

    -- (3) providers with no recorded visit department: one open version from the extract start
    INSERT INTO reporting.dim_provider
        (provider_id, full_name, npi, active, hired_at, specialty_key, department_key, department_evidence, valid_from, valid_to, is_current)
    SELECT f.provider_id, f.full_name, f.npi, f.active, f.hired_at, sp.specialty_key, dp.department_key,
           CASE WHEN dp.department_key IS NOT NULL THEN 'inferred' ELSE 'unknown' END,
           extract_start_date, NULL, true
    FROM seed_provider_facts f
    LEFT JOIN reporting.dim_specialty sp ON sp.specialty_id = f.specialty_id
    LEFT JOIN reporting.dim_department dp ON dp.department_id = f.current_department_id AND f.is_in_provider_list
    WHERE f.first_recorded_date IS NULL;

    RETURN (SELECT count(*) FROM reporting.dim_provider);
END
$seed$;

-- ---------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION reporting.refresh_reporting() RETURNS INTEGER
LANGUAGE plpgsql AS $refresh$
DECLARE
    run_started_at        TIMESTAMPTZ := clock_timestamp();
    current_run_id        BIGINT;
    previous_status       TEXT;
    encounters_loaded     INTEGER;
    first_date_in_source  DATE;
    last_date_in_source   DATE;
BEGIN
    -- 1. lock: a second refresh waits on this row until the first commits or rolls back
    SELECT last_status INTO previous_status FROM reporting.refresh_control WHERE control_id = 1 FOR UPDATE;
    IF previous_status IS DISTINCT FROM 'succeeded' THEN
        RAISE NOTICE 'Previous refresh status was %; this full rebuild replaces it.', COALESCE(previous_status, 'none');
    END IF;
    INSERT INTO reporting.refresh_run (started_at, status) VALUES (run_started_at, 'running') RETURNING run_id INTO current_run_id;
    UPDATE reporting.refresh_control SET last_started_at = run_started_at, last_status = 'running' WHERE control_id = 1;

    -- 2. small dimensions: updated in place so surrogate keys stay stable
    INSERT INTO reporting.dim_specialty (specialty_id, specialty_name)
    SELECT specialty_id, specialty_name FROM clinical.specialties
    ON CONFLICT (specialty_id) DO UPDATE SET specialty_name = EXCLUDED.specialty_name;

    INSERT INTO reporting.dim_department (department_id, department_name, hospital_id, hospital_name)
    SELECT department_id, department_name, hospital_id, hospital_name FROM clinical.departments
    ON CONFLICT (department_id) DO UPDATE
        SET department_name = EXCLUDED.department_name, hospital_id = EXCLUDED.hospital_id, hospital_name = EXCLUDED.hospital_name;

    INSERT INTO reporting.dim_patient (patient_id, first_name, last_name, date_of_birth, sex, city, region, registered_at)
    SELECT patient_id, first_name, last_name, date_of_birth, sex, city, region, registered_at FROM clinical.patients
    ON CONFLICT (patient_id) DO UPDATE
        SET first_name = EXCLUDED.first_name, last_name = EXCLUDED.last_name, date_of_birth = EXCLUDED.date_of_birth,
            sex = EXCLUDED.sex, city = EXCLUDED.city, region = EXCLUDED.region, registered_at = EXCLUDED.registered_at;

    SELECT LEAST(min(admission_date), min(discharge_date)), GREATEST(max(admission_date), max(discharge_date))
      INTO first_date_in_source, last_date_in_source FROM clinical.encounters;
    INSERT INTO reporting.dim_date (date_key, full_date, day_number, day_name, month_number, month_name, quarter_number, year_number, is_weekend)
    SELECT reporting.date_key_of(d::date), d::date, extract(day FROM d), trim(to_char(d, 'Day')), extract(month FROM d),
           trim(to_char(d, 'Month')), extract(quarter FROM d), extract(year FROM d), extract(isodow FROM d) IN (6, 7)
    FROM generate_series(
            LEAST(first_date_in_source, (SELECT min(performed_at) FROM clinical.procedures), (SELECT min(billed_at) FROM clinical.billing), (SELECT min(diagnosed_at::date) FROM clinical.diagnoses)),
            GREATEST(last_date_in_source, (SELECT max(performed_at) FROM clinical.procedures), (SELECT max(billed_at) FROM clinical.billing), (SELECT max(diagnosed_at::date) FROM clinical.diagnoses), CURRENT_DATE),
            interval '1 day') AS g(d)
    ON CONFLICT (date_key) DO NOTHING;

    -- 3. provider history
    IF NOT EXISTS (SELECT 1 FROM reporting.dim_provider) THEN
        PERFORM reporting.seed_provider_history();
    ELSE
        -- 3a. providers never seen before
        INSERT INTO reporting.dim_provider
            (provider_id, full_name, npi, active, hired_at, specialty_key, department_key, department_evidence, valid_from, is_current)
        SELECT p.provider_id, p.full_name, p.npi, p.active, p.hired_at, sp.specialty_key, dp.department_key,
               CASE WHEN dp.department_key IS NOT NULL THEN 'recorded' ELSE 'unknown' END,
               COALESCE((SELECT min(e.admission_date) FROM clinical.encounters e WHERE e.provider_id = p.provider_id), p.hired_at, CURRENT_DATE),
               true
        FROM clinical.providers p
        LEFT JOIN reporting.dim_specialty sp ON sp.specialty_id = p.specialty_id
        LEFT JOIN reporting.dim_department dp ON dp.department_id = p.department_id
        WHERE NOT EXISTS (SELECT 1 FROM reporting.dim_provider v WHERE v.provider_id = p.provider_id);

        INSERT INTO reporting.dim_provider (provider_id, department_evidence, valid_from, is_current)
        SELECT e.provider_id, 'unknown', min(e.admission_date), true
        FROM clinical.encounters e
        WHERE e.provider_id IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM reporting.dim_provider v WHERE v.provider_id = e.provider_id)
        GROUP BY e.provider_id;

        -- 3b. department or specialty changed: close the current version, open a new one.
        --     The new version starts on the first visit seen in the new department, else today.
        CREATE TEMP TABLE provider_changes ON COMMIT DROP AS
        SELECT v.provider_version_key AS old_version_key,
               v.department_key AS old_department_key,
               v.department_evidence AS old_department_evidence,
               p.provider_id,
               p.full_name, p.npi, p.active, p.hired_at,
               sp.specialty_key, dp.department_key,
               CASE
                   -- A department change can be dated from the first encounter recorded in that department.
                   WHEN v.department_key IS DISTINCT FROM dp.department_key THEN
                       GREATEST(
                           COALESCE((SELECT min(e.admission_date)
                                     FROM clinical.encounters e
                                     WHERE e.provider_id = p.provider_id
                                       AND e.department_id = p.department_id
                                       AND e.admission_date > v.valid_from), CURRENT_DATE),
                           v.valid_from + 1
                       )
                   -- The source has no specialty-change timestamp. Do not invent a historical date.
                   ELSE GREATEST(CURRENT_DATE, v.valid_from + 1)
               END AS new_valid_from
        FROM reporting.dim_provider v
        JOIN clinical.providers p ON p.provider_id = v.provider_id
        LEFT JOIN reporting.dim_specialty sp ON sp.specialty_id = p.specialty_id
        LEFT JOIN reporting.dim_department dp ON dp.department_id = p.department_id
        WHERE v.is_current
          AND (v.department_key IS DISTINCT FROM dp.department_key OR v.specialty_key IS DISTINCT FROM sp.specialty_key);

        UPDATE reporting.dim_provider v
        SET valid_to = c.new_valid_from, is_current = false
        FROM provider_changes c
        WHERE v.provider_version_key = c.old_version_key;

        INSERT INTO reporting.dim_provider
            (provider_id, full_name, npi, active, hired_at, specialty_key, department_key,
             department_evidence, valid_from, is_current)
        SELECT c.provider_id, c.full_name, c.npi, c.active, c.hired_at,
               c.specialty_key, c.department_key,
               CASE
                   WHEN c.department_key IS DISTINCT FROM c.old_department_key THEN
                       CASE WHEN c.department_key IS NULL THEN 'unknown' ELSE 'recorded' END
                   ELSE c.old_department_evidence
               END,
               c.new_valid_from, true
        FROM provider_changes c;
    END IF;

    -- 3c. Type 1 corrections: names and identifiers are corrected on every version
    UPDATE reporting.dim_provider v SET full_name = p.full_name, npi = p.npi, active = p.active, hired_at = p.hired_at
    FROM clinical.providers p
    WHERE p.provider_id = v.provider_id
      AND (v.full_name IS DISTINCT FROM p.full_name OR v.npi IS DISTINCT FROM p.npi
           OR v.active IS DISTINCT FROM p.active OR v.hired_at IS DISTINCT FROM p.hired_at);

    -- 4. clear what is rebuilt, children first
    DELETE FROM reporting.summary_q1_specialty_month;
    DELETE FROM reporting.summary_q1_monthly_total;
    DELETE FROM reporting.summary_q2_pairs;
    DELETE FROM reporting.summary_q3_readmission;
    DELETE FROM reporting.summary_q4_revenue;
    DELETE FROM reporting.diagnosis_lineage;
    DELETE FROM reporting.bridge_diagnosis;
    DELETE FROM reporting.bridge_procedure;
    DELETE FROM reporting.fact_billing;
    DELETE FROM reporting.fact_encounter;
    DELETE FROM reporting.refresh_reconciliation;

    -- 4a. duplicate encounters: keep the lowest encounter_id of each group (audit test 4D)
    CREATE TEMP TABLE encounter_kept_map ON COMMIT DROP AS
    SELECT encounter_id,
           min(encounter_id) OVER (PARTITION BY patient_id, provider_id, department_id, visit_type, admission_date, discharge_date) AS kept_encounter_id
    FROM clinical.encounters;
    CREATE INDEX ON encounter_kept_map (encounter_id);

    -- 4b. the central table, one row per kept encounter
    INSERT INTO reporting.fact_encounter
        (encounter_id, patient_id, patient_key, provider_id, provider_version_key, specialty_id, specialty_key,
         department_id, department_key, visit_type, admission_date, admission_date_key, discharge_date, discharge_date_key,
         admission_source, discharge_disposition, next_encounter_id, days_to_next_encounter, readmitted_30d,
         source_specialty_id, returned_same_day, next_visit_starts_before_discharge)
    SELECT e.encounter_id, e.patient_id, pt.patient_key, e.provider_id, v.provider_version_key,
           e.specialty_id, vs.specialty_key,
           e.department_id, dd.department_key, e.visit_type, e.admission_date, reporting.date_key_of(e.admission_date),
           e.discharge_date, reporting.date_key_of(e.discharge_date),
           e.admission_source, e.discharge_disposition,
           CASE WHEN e.next_admission_date - e.discharge_date >= 1 THEN e.next_encounter_id END,
           CASE WHEN e.next_admission_date - e.discharge_date >= 1 THEN e.next_admission_date - e.discharge_date END,
           CASE WHEN e.discharge_date IS NULL THEN NULL
                ELSE COALESCE(e.next_admission_date - e.discharge_date BETWEEN 1 AND 30, false) END,
           e.specialty_id,
           (e.next_admission_date - e.discharge_date = 0),
           (e.next_admission_date - e.discharge_date < 0)
    FROM (
        SELECT c.*,
               CASE WHEN c.patient_id IS NULL THEN NULL
                    ELSE lead(c.admission_date) OVER by_patient END AS next_admission_date,
               CASE WHEN c.patient_id IS NULL THEN NULL
                    ELSE lead(c.encounter_id) OVER by_patient END AS next_encounter_id
        FROM clinical.encounters c
        WHERE c.encounter_id IN (SELECT kept_encounter_id FROM encounter_kept_map)
        WINDOW by_patient AS (PARTITION BY c.patient_id ORDER BY c.admission_date, c.encounter_id)
    ) e
    LEFT JOIN reporting.dim_patient pt ON pt.patient_id = e.patient_id
    LEFT JOIN reporting.dim_department dd ON dd.department_id = e.department_id
    LEFT JOIN reporting.dim_provider v
           ON v.provider_id = e.provider_id AND e.admission_date >= v.valid_from AND (v.valid_to IS NULL OR e.admission_date < v.valid_to)
    LEFT JOIN reporting.dim_specialty vs ON vs.specialty_id = e.specialty_id;
    GET DIAGNOSTICS encounters_loaded = ROW_COUNT;

    -- 4c. diagnoses: clean code, one bridge row per encounter and code, one lineage row per source row
    INSERT INTO reporting.dim_diagnosis (canonical_icd10_code, icd10_description)
    SELECT reporting.clean_icd10_code(icd10_code), mode() WITHIN GROUP (ORDER BY icd10_description)
    FROM clinical.diagnoses WHERE reporting.clean_icd10_code(icd10_code) IS NOT NULL
    GROUP BY 1
    ON CONFLICT (canonical_icd10_code) DO UPDATE SET icd10_description = EXCLUDED.icd10_description;

    INSERT INTO reporting.bridge_diagnosis (encounter_id, encounter_key, diagnosis_key, is_primary, diagnosed_at, diagnosed_date_key)
    SELECT COALESCE(m.kept_encounter_id, d.encounter_id), f.encounter_id, dx.diagnosis_key,
           bool_or(COALESCE(d.is_primary, false)), min(d.diagnosed_at::date), reporting.date_key_of(min(d.diagnosed_at::date))
    FROM clinical.diagnoses d
    LEFT JOIN encounter_kept_map m ON m.encounter_id = d.encounter_id
    LEFT JOIN reporting.fact_encounter f ON f.encounter_id = m.kept_encounter_id
    JOIN reporting.dim_diagnosis dx ON dx.canonical_icd10_code = reporting.clean_icd10_code(d.icd10_code)
    GROUP BY COALESCE(m.kept_encounter_id, d.encounter_id), f.encounter_id, dx.diagnosis_key;

    INSERT INTO reporting.diagnosis_lineage
        (diagnosis_id, bridge_diagnosis_key, original_encounter_id, original_icd10_code, original_icd10_description, is_primary, diagnosed_at)
    SELECT d.diagnosis_id, b.bridge_diagnosis_key, d.encounter_id, d.icd10_code, d.icd10_description, d.is_primary, d.diagnosed_at::date
    FROM clinical.diagnoses d
    LEFT JOIN encounter_kept_map m ON m.encounter_id = d.encounter_id
    JOIN reporting.dim_diagnosis dx ON dx.canonical_icd10_code = reporting.clean_icd10_code(d.icd10_code)
    JOIN reporting.bridge_diagnosis b
      ON b.encounter_id = COALESCE(m.kept_encounter_id, d.encounter_id) AND b.diagnosis_key = dx.diagnosis_key;

    -- 4d. procedures: one bridge row per source procedure
    INSERT INTO reporting.dim_procedure (cpt_code, cpt_description)
    SELECT DISTINCT cpt_code, cpt_description FROM clinical.procedures
    ON CONFLICT ON CONSTRAINT uq_procedure_code_description DO NOTHING;

    INSERT INTO reporting.bridge_procedure (procedure_id, encounter_id, encounter_key, procedure_key, provider_id, performed_at, performed_date_key)
    SELECT pr.procedure_id, COALESCE(m.kept_encounter_id, pr.encounter_id), f.encounter_id, dp.procedure_key,
           pr.provider_id, pr.performed_at::date, reporting.date_key_of(pr.performed_at::date)
    FROM clinical.procedures pr
    LEFT JOIN encounter_kept_map m ON m.encounter_id = pr.encounter_id
    LEFT JOIN reporting.fact_encounter f ON f.encounter_id = m.kept_encounter_id
    LEFT JOIN reporting.dim_procedure dp
           ON dp.cpt_code IS NOT DISTINCT FROM pr.cpt_code AND dp.cpt_description IS NOT DISTINCT FROM pr.cpt_description;

    -- 4e. billing: one row per bill; exact copies removed (keep the lowest billing_id); bills with no
    --     visit are KEPT with no specialty so they show as Unknown specialty (F-04)
    INSERT INTO reporting.fact_billing
        (billing_id, encounter_id, encounter_key, specialty_key, billed_at, billed_date_key, charge_amount, paid_amount, payer_type, payment_status)
    SELECT b.billing_id, b.encounter_id, f.encounter_id, f.specialty_key, b.billed_at::date, reporting.date_key_of(b.billed_at::date),
           b.charge_amount, b.paid_amount, b.payer_type, b.payment_status
    FROM (SELECT DISTINCT ON (encounter_id, charge_amount, payer_type, billed_at, paid_amount, payment_status) *
          FROM clinical.billing
          ORDER BY encounter_id, charge_amount, payer_type, billed_at, paid_amount, payment_status, billing_id) b
    LEFT JOIN encounter_kept_map m ON m.encounter_id = b.encounter_id
    LEFT JOIN reporting.fact_encounter f ON f.encounter_id = m.kept_encounter_id;

    -- 4f. pre-computed answers
    INSERT INTO reporting.summary_q1_specialty_month
    SELECT f.admission_date - (extract(day FROM f.admission_date)::int - 1), COALESCE(s.specialty_name, 'Unknown specialty'),
           f.visit_type, count(*), count(DISTINCT f.patient_id)
    FROM reporting.fact_encounter f LEFT JOIN reporting.dim_specialty s ON s.specialty_key = f.specialty_key
    WHERE f.visit_type IS NOT NULL
    GROUP BY 1, 2, 3;

    INSERT INTO reporting.summary_q1_monthly_total
    SELECT admission_date - (extract(day FROM admission_date)::int - 1), count(*), count(DISTINCT patient_id)
    FROM reporting.fact_encounter GROUP BY 1;

    INSERT INTO reporting.summary_q2_pairs
    SELECT d.diagnosis_key, p.procedure_key, count(DISTINCT d.encounter_key)
    FROM reporting.bridge_diagnosis d
    JOIN reporting.bridge_procedure p ON p.encounter_key = d.encounter_key
    WHERE d.encounter_key IS NOT NULL
    GROUP BY 1, 2;

    INSERT INTO reporting.summary_q3_readmission
    SELECT COALESCE(s.specialty_name, 'Unknown specialty'),
           count(*),
           count(*) FILTER (WHERE f.readmitted_30d),
           round(100.0 * count(*) FILTER (WHERE f.readmitted_30d) / count(*), 1),
           count(*) FILTER (WHERE f.returned_same_day),
           count(*) FILTER (WHERE f.next_visit_starts_before_discharge),
           count(*) FILTER (WHERE f.discharge_disposition IS DISTINCT FROM 'expired' AND f.discharge_disposition IS DISTINCT FROM 'planned_readmission'),
           count(*) FILTER (WHERE f.readmitted_30d AND f.discharge_disposition IS DISTINCT FROM 'expired' AND f.discharge_disposition IS DISTINCT FROM 'planned_readmission'),
           round(100.0 * count(*) FILTER (WHERE f.readmitted_30d AND f.discharge_disposition IS DISTINCT FROM 'expired' AND f.discharge_disposition IS DISTINCT FROM 'planned_readmission')
                 / NULLIF(count(*) FILTER (WHERE f.discharge_disposition IS DISTINCT FROM 'expired' AND f.discharge_disposition IS DISTINCT FROM 'planned_readmission'), 0), 1)
    FROM reporting.fact_encounter f LEFT JOIN reporting.dim_specialty s ON s.specialty_key = f.specialty_key
    WHERE f.discharge_date IS NOT NULL
    GROUP BY 1;

    INSERT INTO reporting.summary_q4_revenue
    SELECT b.billed_at - (extract(day FROM b.billed_at)::int - 1), COALESCE(s.specialty_name, 'Unknown specialty'),
           count(*), sum(b.charge_amount), sum(COALESCE(b.paid_amount, 0))
    FROM reporting.fact_billing b LEFT JOIN reporting.dim_specialty s ON s.specialty_key = b.specialty_key
    WHERE b.billed_at IS NOT NULL AND b.charge_amount IS NOT NULL
    GROUP BY 1, 2;

    -- 5. reconciliation: every source row is in the layer or listed as removed
    INSERT INTO reporting.refresh_reconciliation VALUES
      ('encounters', (SELECT count(*) FROM clinical.encounters), (SELECT count(*) FROM reporting.fact_encounter),
          (SELECT count(*) FROM encounter_kept_map WHERE encounter_id <> kept_encounter_id), 'removed = duplicate copies (F-08)'),
      ('billing_rows', (SELECT count(*) FROM clinical.billing), (SELECT count(*) FROM reporting.fact_billing),
          (SELECT count(*) FROM clinical.billing) - (SELECT count(*) FROM reporting.fact_billing), 'removed = exact duplicate bills (F-04)'),
      ('billing_charged', (SELECT COALESCE(sum(charge_amount), 0) FROM clinical.billing), (SELECT COALESCE(sum(charge_amount), 0) FROM reporting.fact_billing),
          (SELECT COALESCE(sum(charge_amount), 0) FROM clinical.billing) - (SELECT COALESCE(sum(charge_amount), 0) FROM reporting.fact_billing), 'charged amount removed with the duplicate bills'),
      ('billing_no_visit_rows', NULL, (SELECT count(*) FROM reporting.fact_billing WHERE encounter_key IS NULL), 0, 'kept with NULL encounter_key and specialty_key; summary labels unattributed billing separately (F-04, ADR-006)'),
      ('diagnosis_rows', (SELECT count(*) FROM clinical.diagnoses), (SELECT count(*) FROM reporting.diagnosis_lineage), 0, 'every source row has a lineage row'),
      ('diagnosis_bridge_rows', (SELECT count(*) FROM clinical.diagnoses), (SELECT count(*) FROM reporting.bridge_diagnosis),
          (SELECT count(*) FROM clinical.diagnoses) - (SELECT count(*) FROM reporting.bridge_diagnosis), 'merged = duplicate rows, spelling variants of one code (F-05)'),
      ('procedure_rows', (SELECT count(*) FROM clinical.procedures), (SELECT count(*) FROM reporting.bridge_procedure), 0, 'one bridge row per source procedure');

    UPDATE reporting.refresh_run SET status = 'succeeded', finished_at = clock_timestamp() WHERE run_id = current_run_id;
    UPDATE reporting.refresh_control SET last_finished_at = clock_timestamp(), last_status = 'succeeded' WHERE control_id = 1;
    RETURN encounters_loaded;
END
$refresh$;
