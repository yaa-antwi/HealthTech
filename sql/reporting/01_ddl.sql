-- 01_ddl.sql
-- Reporting layer: tables, constraints, indexes, report views.
-- Lives in schema "reporting" of the same database as "clinical" (decision: same database, own schema).
-- Re-runnable: it never drops dim_provider_version (that table holds history the source cannot recreate).
-- Run: docker compose exec -T db psql -X -v ON_ERROR_STOP=1 -P pager=off -U healthtech -d DBNAME -f /work/sql/reporting/01_ddl.sql

CREATE EXTENSION IF NOT EXISTS btree_gist;   -- lets the database refuse overlapping provider versions
CREATE SCHEMA IF NOT EXISTS reporting;

-- ---------------------------------------------------------------- refresh control and log (ADR-004)
CREATE TABLE IF NOT EXISTS reporting.refresh_control (
    control_id            integer PRIMARY KEY CHECK (control_id = 1),   -- exactly one row
    last_started_at       timestamptz,
    last_finished_at      timestamptz,
    last_status           text
);
INSERT INTO reporting.refresh_control (control_id) VALUES (1) ON CONFLICT DO NOTHING;

CREATE TABLE IF NOT EXISTS reporting.refresh_log (
    refresh_log_id        bigserial PRIMARY KEY,
    started_at            timestamptz NOT NULL,
    finished_at           timestamptz,
    status                text NOT NULL CHECK (status IN ('success', 'failed')),
    duration_seconds      numeric(10,2),
    isolation_level       text,
    error_message         text,
    encounters_loaded     integer
);

-- ---------------------------------------------------------------- dimensions
CREATE TABLE IF NOT EXISTS reporting.dim_date (
    calendar_date         date PRIMARY KEY,
    calendar_month        date NOT NULL,            -- first day of the month
    calendar_year         integer NOT NULL,
    month_number          integer NOT NULL,
    month_label           text NOT NULL             -- for example 2025-03
);

CREATE TABLE IF NOT EXISTS reporting.dim_specialty (
    specialty_id          integer PRIMARY KEY,
    specialty_name        text NOT NULL
);

CREATE TABLE IF NOT EXISTS reporting.dim_department (
    department_id         integer PRIMARY KEY,
    department_name       text,
    hospital_id           integer,
    hospital_name         text
);

CREATE TABLE IF NOT EXISTS reporting.dim_patient (
    patient_id            integer PRIMARY KEY,
    date_of_birth         date,
    sex_as_stored         text,                     -- 10 spellings in the source, kept as stored (finding F-10)
    region                text
);

-- ADR-005: Type 2 provider history. NEVER truncated: the source keeps only the current department.
CREATE TABLE IF NOT EXISTS reporting.dim_provider_version (
    provider_version_key  bigserial PRIMARY KEY,
    provider_id           integer NOT NULL,
    full_name             text,                     -- Type 1: corrected in place
    specialty_id          integer,
    department_id         integer,
    department_name       text,                     -- copied for easy reporting, refreshed each run
    hospital_id           integer,
    hospital_name         text,
    valid_from            date NOT NULL,
    valid_to              date NOT NULL DEFAULT DATE '9999-12-31',
    is_current            boolean NOT NULL,
    department_status     text NOT NULL CHECK (department_status IN ('recorded', 'inferred', 'unknown')),
    CHECK (valid_from <= valid_to),
    -- two versions of one provider may never cover the same day
    EXCLUDE USING gist (provider_id WITH =, daterange(valid_from, valid_to, '[]') WITH &&)
);
CREATE UNIQUE INDEX IF NOT EXISTS one_current_version_per_provider
    ON reporting.dim_provider_version (provider_id) WHERE is_current;

CREATE TABLE IF NOT EXISTS reporting.dim_diagnosis_code (
    diagnosis_code        text PRIMARY KEY,         -- cleaned: dot after the third character
    diagnosis_description text
);

CREATE TABLE IF NOT EXISTS reporting.dim_procedure_code (
    procedure_code        text PRIMARY KEY,
    procedure_description text
);

-- ---------------------------------------------------------------- central fact: one row per encounter (ADR-001)
CREATE TABLE IF NOT EXISTS reporting.fact_encounter (
    encounter_id               integer PRIMARY KEY,
    patient_id                 integer,              -- no foreign key: 95 source encounters have no patient (F-06)
    provider_id                integer,
    provider_version_key       bigint REFERENCES reporting.dim_provider_version (provider_version_key),
    visit_type                 text,
    admission_date             date NOT NULL,
    admission_month            date NOT NULL,
    discharge_date             date,
    discharge_disposition      text,
    specialty_id               integer,              -- visit specialty, from the provider version (decision)
    source_specialty_id        integer,              -- ADR-002 3A: the source's own copy, kept as an unused check column
    source_department_id       integer,              -- the encounter's own department, empty Sep 2024 to Jun 2025
    reported_department_id     integer,              -- from the provider version valid on the admission date
    department_status          text NOT NULL,        -- recorded / inferred / unknown (ADR-005)
    next_admission_date        date,
    days_to_next_admission     integer,              -- next admission minus this discharge
    is_discharged              boolean NOT NULL,
    is_readmission             boolean NOT NULL,     -- next admission 1 to 30 days after discharge
    is_same_day_return         boolean NOT NULL,     -- 0 days: reported separately, not counted
    has_billing                boolean NOT NULL,
    billing_month              date,
    charged_amount             numeric(14,2),
    paid_amount                numeric(14,2),
    has_diagnosis              boolean NOT NULL,
    has_procedure              boolean NOT NULL
);
CREATE INDEX IF NOT EXISTS fact_encounter_admission_month ON reporting.fact_encounter (admission_month);
CREATE INDEX IF NOT EXISTS fact_encounter_patient         ON reporting.fact_encounter (patient_id);

-- ---------------------------------------------------------------- bridges (ADR-003)
CREATE TABLE IF NOT EXISTS reporting.bridge_encounter_diagnosis (
    encounter_id          integer NOT NULL REFERENCES reporting.fact_encounter (encounter_id),
    diagnosis_code        text    NOT NULL REFERENCES reporting.dim_diagnosis_code (diagnosis_code),
    is_primary            boolean NOT NULL,
    codes_as_stored       text NOT NULL,            -- original spelling(s), for traceability
    PRIMARY KEY (encounter_id, diagnosis_code)
);
CREATE INDEX IF NOT EXISTS bridge_dx_code ON reporting.bridge_encounter_diagnosis (diagnosis_code);

CREATE TABLE IF NOT EXISTS reporting.bridge_encounter_procedure (
    procedure_id          integer PRIMARY KEY,      -- one row per source procedure record
    encounter_id          integer NOT NULL REFERENCES reporting.fact_encounter (encounter_id),
    procedure_code        text    NOT NULL REFERENCES reporting.dim_procedure_code (procedure_code),
    performed_at          date,
    performing_provider_id integer
);
CREATE INDEX IF NOT EXISTS bridge_px_encounter ON reporting.bridge_encounter_procedure (encounter_id);
CREATE INDEX IF NOT EXISTS bridge_px_code      ON reporting.bridge_encounter_procedure (procedure_code);

-- ---------------------------------------------------------------- pre-computed answers (ADR-004)
CREATE TABLE IF NOT EXISTS reporting.summary_q1_specialty_month (
    admission_month       date NOT NULL,
    specialty_name        text NOT NULL,
    visit_type            text NOT NULL,
    encounter_count       integer NOT NULL,
    distinct_patient_count integer NOT NULL,        -- counted inside this row only, never add rows together
    PRIMARY KEY (admission_month, specialty_name, visit_type)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q1_monthly_total (
    admission_month       date PRIMARY KEY,
    encounter_count       integer NOT NULL,
    distinct_patient_count integer NOT NULL         -- the correct monthly patient total
);
CREATE TABLE IF NOT EXISTS reporting.summary_q2_pairs (
    diagnosis_code        text NOT NULL,
    procedure_code        text NOT NULL,
    encounters_with_both  integer NOT NULL,         -- co-occurrence in one encounter, not proof of cause
    PRIMARY KEY (diagnosis_code, procedure_code)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q3_readmission (
    specialty_name        text PRIMARY KEY,
    discharge_count       integer NOT NULL,
    readmission_count     integer NOT NULL,         -- 1 to 30 days after discharge
    same_day_return_count integer NOT NULL,         -- shown separately, not in readmission_count
    readmission_rate_percent numeric(5,1) NOT NULL
);
CREATE TABLE IF NOT EXISTS reporting.summary_q4_revenue (
    billing_month         date NOT NULL,
    specialty_name        text NOT NULL,
    billed_encounter_count integer NOT NULL,
    total_charged         numeric(16,2) NOT NULL,
    total_recorded_payments numeric(16,2) NOT NULL, -- "recorded payments": see finding F-03
    PRIMARY KEY (billing_month, specialty_name)
);

-- what was left out of the layer, so every source row is accounted for
CREATE TABLE IF NOT EXISTS reporting.refresh_reconciliation (
    check_name            text PRIMARY KEY,
    source_value          numeric,
    reporting_value       numeric,
    removed_or_excluded   numeric,
    note                  text
);

-- ---------------------------------------------------------------- report views (what a reader queries)
CREATE OR REPLACE VIEW reporting.q1_specialty_workload AS
SELECT admission_month, specialty_name, visit_type, encounter_count, distinct_patient_count
FROM reporting.summary_q1_specialty_month;

CREATE OR REPLACE VIEW reporting.q2_diagnosis_procedure_pairs AS
SELECT s.diagnosis_code, dc.diagnosis_description, s.procedure_code, pc.procedure_description, s.encounters_with_both
FROM reporting.summary_q2_pairs s
LEFT JOIN reporting.dim_diagnosis_code dc ON dc.diagnosis_code = s.diagnosis_code
LEFT JOIN reporting.dim_procedure_code pc ON pc.procedure_code = s.procedure_code;

CREATE OR REPLACE VIEW reporting.q3_readmission_by_specialty AS
SELECT specialty_name, discharge_count, readmission_count, same_day_return_count, readmission_rate_percent
FROM reporting.summary_q3_readmission;

CREATE OR REPLACE VIEW reporting.q4_revenue_by_specialty_month AS
SELECT billing_month, specialty_name, billed_encounter_count, total_charged, total_recorded_payments
FROM reporting.summary_q4_revenue;
