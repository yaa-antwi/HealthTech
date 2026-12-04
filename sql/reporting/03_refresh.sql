-- 03_refresh.sql
-- reporting.refresh_reporting(): one full, re-runnable rebuild (ADR-004).
-- Called inside a transaction opened by scripts/run_refresh.sh (the driver chooses the isolation level).
--
-- Order of work:
--   0. take the control-row lock (a second refresh WAITS here)
--   1. keep provider history up to date (Type 2 load, ADR-005); never rebuilt
--   2. rebuild small dimensions
--   3. remove duplicates, rebuild fact_encounter, bridges, summaries
--   4. write reconciliation and the success record
-- Everything is replaced with DELETE + INSERT (not TRUNCATE) so readers are never blocked and
-- see the last committed version until this transaction commits.

CREATE OR REPLACE FUNCTION reporting.clean_diagnosis_code(code_as_stored text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
        WHEN code_as_stored IS NULL THEN NULL
        WHEN length(regexp_replace(upper(code_as_stored), '[\s\.]', '', 'g')) > 3
            THEN substr(regexp_replace(upper(code_as_stored), '[\s\.]', '', 'g'), 1, 3) || '.' ||
                 substr(regexp_replace(upper(code_as_stored), '[\s\.]', '', 'g'), 4)
        ELSE regexp_replace(upper(code_as_stored), '[\s\.]', '', 'g')
    END
$$;

CREATE OR REPLACE FUNCTION reporting.refresh_reporting() RETURNS integer
LANGUAGE plpgsql AS $refresh$
DECLARE
    refresh_started_at     timestamptz := clock_timestamp();
    extract_start_date     date;
    encounters_loaded      integer;
    isolation_in_use       text := current_setting('transaction_isolation');
BEGIN
    -- 0. lock: a second refresh waits on this row until the first commits or rolls back
    PERFORM 1 FROM reporting.refresh_control WHERE control_id = 1 FOR UPDATE;
    UPDATE reporting.refresh_control SET last_started_at = refresh_started_at WHERE control_id = 1;

    SELECT min(admission_date) INTO extract_start_date FROM clinical.encounters;

    -- 1. provider history
    IF NOT EXISTS (SELECT 1 FROM reporting.dim_provider_version) THEN
        PERFORM reporting.seed_provider_history();
    ELSE
        -- 1a. providers never seen before: one open version
        INSERT INTO reporting.dim_provider_version
            (provider_id, full_name, specialty_id, department_id, valid_from, is_current, department_status)
        SELECT p.provider_id, p.full_name, p.specialty_id, p.department_id,
               COALESCE((SELECT min(e.admission_date) FROM clinical.encounters e WHERE e.provider_id = p.provider_id),
                        p.hired_at, CURRENT_DATE),
               true, CASE WHEN p.department_id IS NULL THEN 'unknown' ELSE 'recorded' END
        FROM clinical.providers p
        WHERE NOT EXISTS (SELECT 1 FROM reporting.dim_provider_version v WHERE v.provider_id = p.provider_id);

        INSERT INTO reporting.dim_provider_version
            (provider_id, specialty_id, department_id, valid_from, is_current, department_status)
        SELECT e.provider_id, NULL, NULL, min(e.admission_date), true, 'unknown'
        FROM clinical.encounters e
        WHERE e.provider_id IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM reporting.dim_provider_version v WHERE v.provider_id = e.provider_id)
        GROUP BY e.provider_id;

        -- 1b. department or specialty changed: close the current version, open a new one.
        --     New version starts on the first visit seen in the new department, else today.
        CREATE TEMP TABLE provider_changes ON COMMIT DROP AS
        SELECT v.provider_version_key AS old_version_key, v.provider_id, v.valid_from AS old_valid_from,
               p.full_name, p.specialty_id, p.department_id,
               GREATEST(
                   COALESCE((SELECT min(e.admission_date) FROM clinical.encounters e
                              WHERE e.provider_id = p.provider_id AND e.department_id = p.department_id
                                AND e.admission_date > v.valid_from), CURRENT_DATE),
                   v.valid_from + 1) AS new_valid_from
        FROM reporting.dim_provider_version v
        JOIN clinical.providers p ON p.provider_id = v.provider_id
        WHERE v.is_current
          AND (p.department_id IS DISTINCT FROM v.department_id OR p.specialty_id IS DISTINCT FROM v.specialty_id)
          AND NOT (v.department_status = 'unknown' AND v.department_id IS NULL AND v.specialty_id IS NULL AND p.department_id IS NULL);

        UPDATE reporting.dim_provider_version v
        SET valid_to = c.new_valid_from - 1, is_current = false
        FROM provider_changes c WHERE v.provider_version_key = c.old_version_key;

        INSERT INTO reporting.dim_provider_version
            (provider_id, full_name, specialty_id, department_id, valid_from, is_current, department_status)
        SELECT provider_id, full_name, specialty_id, department_id, new_valid_from, true, 'recorded'
        FROM provider_changes;
    END IF;

    -- 1c. Type 1 corrections: names, and copied department and hospital names
    UPDATE reporting.dim_provider_version v SET full_name = p.full_name
    FROM clinical.providers p
    WHERE p.provider_id = v.provider_id AND v.full_name IS DISTINCT FROM p.full_name;

    UPDATE reporting.dim_provider_version v
    SET department_name = d.department_name, hospital_id = d.hospital_id, hospital_name = d.hospital_name
    FROM clinical.departments d
    WHERE d.department_id = v.department_id
      AND (v.department_name IS DISTINCT FROM d.department_name
           OR v.hospital_id IS DISTINCT FROM d.hospital_id
           OR v.hospital_name IS DISTINCT FROM d.hospital_name);

    -- 2. clear the rebuilt tables, children first
    DELETE FROM reporting.summary_q1_specialty_month;
    DELETE FROM reporting.summary_q1_monthly_total;
    DELETE FROM reporting.summary_q2_pairs;
    DELETE FROM reporting.summary_q3_readmission;
    DELETE FROM reporting.summary_q4_revenue;
    DELETE FROM reporting.bridge_encounter_diagnosis;
    DELETE FROM reporting.bridge_encounter_procedure;
    DELETE FROM reporting.fact_encounter;
    DELETE FROM reporting.dim_diagnosis_code;
    DELETE FROM reporting.dim_procedure_code;
    DELETE FROM reporting.dim_patient;
    DELETE FROM reporting.dim_department;
    DELETE FROM reporting.dim_specialty;
    DELETE FROM reporting.refresh_reconciliation;

    INSERT INTO reporting.dim_specialty    SELECT specialty_id, specialty_name FROM clinical.specialties;
    INSERT INTO reporting.dim_department   SELECT department_id, department_name, hospital_id, hospital_name FROM clinical.departments;
    INSERT INTO reporting.dim_patient      SELECT patient_id, date_of_birth, sex, region FROM clinical.patients;

    INSERT INTO reporting.dim_date (calendar_date, calendar_month, calendar_year, month_number, month_label)
    SELECT d::date, date_trunc('month', d)::date, extract(year FROM d)::int, extract(month FROM d)::int, to_char(d, 'YYYY-MM')
    FROM generate_series(
            (SELECT LEAST(min(admission_date), min(discharge_date)) FROM clinical.encounters),
            (SELECT GREATEST(max(admission_date), max(discharge_date), CURRENT_DATE) FROM clinical.encounters),
            interval '1 day') AS g(d)
    ON CONFLICT DO NOTHING;

    -- 3a. duplicate encounters: keep the lowest encounter_id of each group (audit test 4A)
    CREATE TEMP TABLE encounter_kept_map ON COMMIT DROP AS
    SELECT encounter_id,
           min(encounter_id) OVER (PARTITION BY patient_id, provider_id, department_id, visit_type,
                                                admission_date, discharge_date) AS kept_encounter_id
    FROM clinical.encounters;
    CREATE INDEX ON encounter_kept_map (encounter_id);

    -- 3b. billing: drop rows with no encounter, drop exact copies, then roll up to one row per encounter
    CREATE TEMP TABLE billing_by_encounter ON COMMIT DROP AS
    WITH matched_billing AS (
        SELECT DISTINCT ON (m.kept_encounter_id, b.charge_amount, b.payer_type, b.billed_at, b.paid_amount, b.payment_status)
               m.kept_encounter_id, b.charge_amount, b.billed_at, b.paid_amount
        FROM clinical.billing b
        JOIN encounter_kept_map m ON m.encounter_id = b.encounter_id
        ORDER BY m.kept_encounter_id, b.charge_amount, b.payer_type, b.billed_at, b.paid_amount, b.payment_status, b.billing_id
    )
    SELECT kept_encounter_id AS encounter_id,
           sum(charge_amount) AS charged_amount, sum(paid_amount) AS paid_amount,
           date_trunc('month', min(billed_at))::date AS billing_month
    FROM matched_billing GROUP BY kept_encounter_id;

    CREATE TEMP TABLE encounters_with_diagnosis ON COMMIT DROP AS
    SELECT DISTINCT m.kept_encounter_id AS encounter_id
    FROM clinical.diagnoses d JOIN encounter_kept_map m ON m.encounter_id = d.encounter_id;
    CREATE TEMP TABLE encounters_with_procedure ON COMMIT DROP AS
    SELECT DISTINCT m.kept_encounter_id AS encounter_id
    FROM clinical.procedures pr JOIN encounter_kept_map m ON m.encounter_id = pr.encounter_id;

    -- 3c. the central table
    INSERT INTO reporting.fact_encounter
    SELECT e.encounter_id, e.patient_id, e.provider_id, v.provider_version_key, e.visit_type,
           e.admission_date, date_trunc('month', e.admission_date)::date, e.discharge_date, e.discharge_disposition,
           v.specialty_id, e.specialty_id, e.department_id, v.department_id,
           COALESCE(v.department_status, 'unknown'),
           e.next_admission_date,
           (e.next_admission_date - e.discharge_date),
           (e.discharge_date IS NOT NULL),
           COALESCE(e.next_admission_date - e.discharge_date BETWEEN 1 AND 30, false),
           COALESCE(e.next_admission_date - e.discharge_date = 0, false),
           (b.encounter_id IS NOT NULL), b.billing_month, b.charged_amount, b.paid_amount,
           (xd.encounter_id IS NOT NULL), (xp.encounter_id IS NOT NULL)
    FROM (
        SELECT c.*,
               CASE WHEN c.patient_id IS NULL THEN NULL
                    ELSE lead(c.admission_date) OVER (PARTITION BY c.patient_id ORDER BY c.admission_date, c.encounter_id)
               END AS next_admission_date
        FROM clinical.encounters c
        WHERE c.encounter_id IN (SELECT kept_encounter_id FROM encounter_kept_map)
    ) e
    LEFT JOIN reporting.dim_provider_version v
           ON v.provider_id = e.provider_id AND e.admission_date BETWEEN v.valid_from AND v.valid_to
    LEFT JOIN billing_by_encounter b ON b.encounter_id = e.encounter_id
    LEFT JOIN encounters_with_diagnosis xd ON xd.encounter_id = e.encounter_id
    LEFT JOIN encounters_with_procedure xp ON xp.encounter_id = e.encounter_id;
    GET DIAGNOSTICS encounters_loaded = ROW_COUNT;

    -- 3d. bridges and code tables
    INSERT INTO reporting.dim_diagnosis_code
    SELECT reporting.clean_diagnosis_code(icd10_code), mode() WITHIN GROUP (ORDER BY icd10_description)
    FROM clinical.diagnoses WHERE icd10_code IS NOT NULL GROUP BY 1;

    INSERT INTO reporting.bridge_encounter_diagnosis
    SELECT m.kept_encounter_id, reporting.clean_diagnosis_code(d.icd10_code), bool_or(COALESCE(d.is_primary, false)),
           string_agg(DISTINCT d.icd10_code, ' | ')
    FROM clinical.diagnoses d JOIN encounter_kept_map m ON m.encounter_id = d.encounter_id
    WHERE d.icd10_code IS NOT NULL
    GROUP BY m.kept_encounter_id, reporting.clean_diagnosis_code(d.icd10_code);

    INSERT INTO reporting.dim_procedure_code
    SELECT cpt_code, mode() WITHIN GROUP (ORDER BY cpt_description)
    FROM clinical.procedures WHERE cpt_code IS NOT NULL GROUP BY cpt_code;

    INSERT INTO reporting.bridge_encounter_procedure
    SELECT pr.procedure_id, m.kept_encounter_id, pr.cpt_code, pr.performed_at, pr.provider_id
    FROM clinical.procedures pr JOIN encounter_kept_map m ON m.encounter_id = pr.encounter_id
    WHERE pr.cpt_code IS NOT NULL;

    -- 3e. pre-computed answers
    INSERT INTO reporting.summary_q1_specialty_month
    SELECT f.admission_month, COALESCE(s.specialty_name, 'Unknown specialty'), f.visit_type,
           count(*), count(DISTINCT f.patient_id)
    FROM reporting.fact_encounter f LEFT JOIN reporting.dim_specialty s ON s.specialty_id = f.specialty_id
    GROUP BY 1, 2, 3;

    INSERT INTO reporting.summary_q1_monthly_total
    SELECT admission_month, count(*), count(DISTINCT patient_id) FROM reporting.fact_encounter GROUP BY 1;

    INSERT INTO reporting.summary_q2_pairs
    SELECT d.diagnosis_code, p.procedure_code, count(DISTINCT d.encounter_id)
    FROM reporting.bridge_encounter_diagnosis d
    JOIN reporting.bridge_encounter_procedure p ON p.encounter_id = d.encounter_id
    GROUP BY 1, 2;

    INSERT INTO reporting.summary_q3_readmission
    SELECT COALESCE(s.specialty_name, 'Unknown specialty'), count(*),
           count(*) FILTER (WHERE f.is_readmission), count(*) FILTER (WHERE f.is_same_day_return),
           round(100.0 * count(*) FILTER (WHERE f.is_readmission) / count(*), 1)
    FROM reporting.fact_encounter f LEFT JOIN reporting.dim_specialty s ON s.specialty_id = f.specialty_id
    WHERE f.is_discharged
    GROUP BY 1;

    INSERT INTO reporting.summary_q4_revenue
    SELECT f.billing_month, COALESCE(s.specialty_name, 'Unknown specialty'), count(*),
           sum(f.charged_amount), sum(COALESCE(f.paid_amount, 0))
    FROM reporting.fact_encounter f LEFT JOIN reporting.dim_specialty s ON s.specialty_id = f.specialty_id
    WHERE f.has_billing
    GROUP BY 1, 2;

    -- 4. reconciliation: every source row is either in the layer or listed here as removed
    INSERT INTO reporting.refresh_reconciliation
    SELECT 'encounters', (SELECT count(*) FROM clinical.encounters), (SELECT count(*) FROM reporting.fact_encounter),
           (SELECT count(*) FROM encounter_kept_map WHERE encounter_id <> kept_encounter_id), 'removed = duplicate copies (F-08)';

    INSERT INTO reporting.refresh_reconciliation
    SELECT 'billing_rows', (SELECT count(*) FROM clinical.billing),
           (SELECT count(*) FROM reporting.fact_encounter WHERE has_billing),
           NULL, 'see the next three lines';

    INSERT INTO reporting.refresh_reconciliation
    SELECT 'billing_no_encounter_rows', count(*), 0, count(*), 'excluded from revenue, listed here (F-04)'
    FROM clinical.billing b WHERE NOT EXISTS (SELECT 1 FROM encounter_kept_map m WHERE m.encounter_id = b.encounter_id);

    INSERT INTO reporting.refresh_reconciliation
    SELECT 'billing_no_encounter_charged', COALESCE(sum(charge_amount), 0), 0, COALESCE(sum(charge_amount), 0), 'charged amount excluded'
    FROM clinical.billing b WHERE NOT EXISTS (SELECT 1 FROM encounter_kept_map m WHERE m.encounter_id = b.encounter_id);

    INSERT INTO reporting.refresh_reconciliation
    SELECT 'charged_total', (SELECT COALESCE(sum(charge_amount), 0) FROM clinical.billing),
           (SELECT COALESCE(sum(charged_amount), 0) FROM reporting.fact_encounter),
           (SELECT COALESCE(sum(charge_amount), 0) FROM clinical.billing) - (SELECT COALESCE(sum(charged_amount), 0) FROM reporting.fact_encounter),
           'removed = bills with no encounter + exact duplicate bills';

    INSERT INTO reporting.refresh_reconciliation
    SELECT 'diagnosis_rows', (SELECT count(*) FROM clinical.diagnoses), (SELECT count(*) FROM reporting.bridge_encounter_diagnosis),
           (SELECT count(*) FROM clinical.diagnoses) - (SELECT count(*) FROM reporting.bridge_encounter_diagnosis),
           'removed = duplicate rows, spelling variants of one code, rows of duplicate encounters, rows with no code';

    INSERT INTO reporting.refresh_reconciliation
    SELECT 'procedure_rows', (SELECT count(*) FROM clinical.procedures), (SELECT count(*) FROM reporting.bridge_encounter_procedure),
           (SELECT count(*) FROM clinical.procedures) - (SELECT count(*) FROM reporting.bridge_encounter_procedure),
           'removed = rows with no encounter or no code';

    -- the success record is written in the SAME transaction as the data (ADR-004 step 6)
    UPDATE reporting.refresh_control
       SET last_finished_at = clock_timestamp(), last_status = 'success' WHERE control_id = 1;
    INSERT INTO reporting.refresh_log (started_at, finished_at, status, duration_seconds, isolation_level, encounters_loaded)
    VALUES (refresh_started_at, clock_timestamp(), 'success',
            round(extract(epoch FROM clock_timestamp() - refresh_started_at)::numeric, 2), isolation_in_use, encounters_loaded);

    RETURN encounters_loaded;
END
$refresh$;
