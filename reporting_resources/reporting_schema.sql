
-- HealthTech Analytics reporting layer
-- Target database: healthtech
-- Target schema: reporting
--
-- This file creates reporting structures only.
-- It does not alter, drop, or write to the clinical schema.
--
-- Apply from the HealthTech project root:
-- sudo docker compose exec -T db psql -X -U healthtech -d healthtech \
--   -v ON_ERROR_STOP=1 < reporting_resources/reporting_schema.sql
--
-- PostgreSQL 16 is required for UNIQUE NULLS NOT DISTINCT.

BEGIN;

CREATE SCHEMA IF NOT EXISTS reporting;

-- 1. DIMENSIONS

-- One row per calendar date. The same dimension is used in
-- separate roles: admission, discharge, diagnosis, procedure and billing.
CREATE TABLE reporting.dim_date (
    date_key        INTEGER PRIMARY KEY,
    full_date       DATE NOT NULL UNIQUE,
    day_number      SMALLINT NOT NULL,
    day_name        VARCHAR(10) NOT NULL,
    month_number    SMALLINT NOT NULL,
    month_name      VARCHAR(15) NOT NULL,
    quarter_number  SMALLINT NOT NULL,
    year_number     SMALLINT NOT NULL,
    is_weekend      BOOLEAN NOT NULL,

    CONSTRAINT chk_date_key
        CHECK (date_key = TO_CHAR(full_date, 'YYYYMMDD')::INTEGER),
    CONSTRAINT chk_date_day
        CHECK (day_number BETWEEN 1 AND 31),
    CONSTRAINT chk_date_month
        CHECK (month_number BETWEEN 1 AND 12),
    CONSTRAINT chk_date_quarter
        CHECK (quarter_number BETWEEN 1 AND 4)
);

-- One row per source patient.
CREATE TABLE reporting.dim_patient (
    patient_key     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id      INTEGER NOT NULL UNIQUE,
    first_name      TEXT,
    last_name       TEXT,
    date_of_birth   DATE,
    sex             TEXT,
    city            TEXT,
    region          TEXT,
    registered_at   DATE
);

-- Encounter specialty in reports comes from the specialty recorded on the encounter.
-- Provider specialty remains a separate provider attribute and is not substituted for visit specialty.
-- The source specialty copy is retained in fact_encounter.source_specialty_id by the alignment migration.
CREATE TABLE reporting.dim_specialty (
    specialty_key   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    specialty_id    INTEGER NOT NULL UNIQUE,
    specialty_name  TEXT
);

CREATE TABLE reporting.dim_department (
    department_key   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    department_id    INTEGER NOT NULL UNIQUE,
    department_name  TEXT,
    hospital_id      INTEGER,
    hospital_name    TEXT
);

-- Type 2 provider dimension. The source only contains a current snapshot.
-- Earlier versions must only be retained when previously captured evidence
-- exists; the load must not invent historical department changes.
CREATE TABLE reporting.dim_provider (
    provider_version_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    provider_id           INTEGER NOT NULL,
    full_name             TEXT,
    npi                   TEXT,
    active                BOOLEAN,
    hired_at              DATE,

    specialty_key         BIGINT
        REFERENCES reporting.dim_specialty(specialty_key),
    department_key        BIGINT
        REFERENCES reporting.dim_department(department_key),

    department_evidence   TEXT NOT NULL
        CHECK (department_evidence IN ('recorded', 'inferred', 'unknown')),

    valid_from            DATE NOT NULL,
    valid_to              DATE,
    is_current            BOOLEAN NOT NULL,

    CONSTRAINT uq_provider_version_start
        UNIQUE (provider_id, valid_from),

    CONSTRAINT chk_provider_version_dates
        CHECK (valid_to IS NULL OR valid_to > valid_from),

    CONSTRAINT chk_provider_current_version
        CHECK (
            (is_current = TRUE AND valid_to IS NULL)
            OR
            (is_current = FALSE AND valid_to IS NOT NULL)
        ),

    CONSTRAINT chk_provider_department_evidence
        CHECK (
            (department_evidence = 'unknown' AND department_key IS NULL)
            OR
            (department_evidence IN ('recorded', 'inferred')
                AND department_key IS NOT NULL)
        )
);

-- A provider can have only one current version.
CREATE UNIQUE INDEX uq_provider_one_current_version
    ON reporting.dim_provider (provider_id)
    WHERE is_current = TRUE;

-- One row per canonical ICD-10 code.
-- The canonical code identifies the diagnosis; description is an attribute.
CREATE TABLE reporting.dim_diagnosis (
    diagnosis_key         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    canonical_icd10_code  TEXT NOT NULL UNIQUE,
    icd10_description     TEXT
);

-- Individual procedure events remain separate in bridge_procedure,
-- even when they share a CPT code and description.
CREATE TABLE reporting.dim_procedure (
    procedure_key      BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cpt_code           TEXT,
    cpt_description    TEXT,
    CONSTRAINT uq_procedure_code_description
        UNIQUE NULLS NOT DISTINCT (cpt_code, cpt_description)
);

-- 2. CENTRAL ENCOUNTER FACT

-- Grain: exactly one row per source encounter_id.
-- Source IDs are retained even when a dimension lookup is unavailable.
-- specialty_id / specialty_key: visit specialty recorded on the encounter (ADR-002, F-07).
CREATE TABLE reporting.fact_encounter (
    encounter_id           INTEGER PRIMARY KEY,

    patient_id             INTEGER,
    patient_key            BIGINT
        REFERENCES reporting.dim_patient(patient_key),

    provider_id            INTEGER,
    provider_version_key   BIGINT
        REFERENCES reporting.dim_provider(provider_version_key),

    specialty_id           INTEGER,
    specialty_key          BIGINT
        REFERENCES reporting.dim_specialty(specialty_key),

    department_id          INTEGER,
    department_key         BIGINT
        REFERENCES reporting.dim_department(department_key),

    visit_type             TEXT,

    admission_date         DATE,
    admission_date_key     INTEGER
        REFERENCES reporting.dim_date(date_key),

    discharge_date         DATE,
    discharge_date_key     INTEGER
        REFERENCES reporting.dim_date(date_key),

    admission_source       TEXT,
    discharge_disposition  TEXT,

    next_encounter_id      INTEGER
        REFERENCES reporting.fact_encounter(encounter_id),
    days_to_next_encounter INTEGER,
    readmitted_30d         BOOLEAN,

    CONSTRAINT chk_readmission_days
        CHECK (
            days_to_next_encounter IS NULL
            OR days_to_next_encounter >= 1
        ),

    CONSTRAINT chk_readmitted_30d_true
        CHECK (
            readmitted_30d IS DISTINCT FROM TRUE
            OR days_to_next_encounter BETWEEN 1 AND 30
        ),

    CONSTRAINT chk_readmitted_30d_false
        CHECK (
            readmitted_30d IS DISTINCT FROM FALSE
            OR days_to_next_encounter IS NULL
            OR days_to_next_encounter > 30
        )
);

-- 3. DIAGNOSIS BRIDGE

-- Grain: one row per encounter per canonical diagnosis.
-- The natural encounter_id is retained if its parent encounter is missing.
CREATE TABLE reporting.bridge_diagnosis (
    bridge_diagnosis_key BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    encounter_id         INTEGER NOT NULL,
    encounter_key        INTEGER
        REFERENCES reporting.fact_encounter(encounter_id),
    diagnosis_key        BIGINT NOT NULL
        REFERENCES reporting.dim_diagnosis(diagnosis_key),
    is_primary           BOOLEAN,
    diagnosed_at         DATE,
    diagnosed_date_key   INTEGER
        REFERENCES reporting.dim_date(date_key),

    CONSTRAINT uq_encounter_diagnosis
        UNIQUE (encounter_id, diagnosis_key)
);

-- 4. DIAGNOSIS LINEAGE

-- Grain: one row per original source diagnosis_id.
-- Preserves source records consolidated into diagnosis bridge associations.
CREATE TABLE reporting.diagnosis_lineage (
    diagnosis_id               INTEGER PRIMARY KEY,
    bridge_diagnosis_key       BIGINT NOT NULL
        REFERENCES reporting.bridge_diagnosis(bridge_diagnosis_key),
    original_encounter_id      INTEGER NOT NULL,
    original_icd10_code        TEXT,
    original_icd10_description TEXT,
    is_primary                 BOOLEAN,
    diagnosed_at               DATE
);

-- 5. PROCEDURE BRIDGE

-- Grain: one row per source procedure_id. Repeated CPT codes do not
-- collapse separate source procedure events.
CREATE TABLE reporting.bridge_procedure (
    procedure_id        INTEGER PRIMARY KEY,
    encounter_id        INTEGER,
    encounter_key       INTEGER
        REFERENCES reporting.fact_encounter(encounter_id),
    procedure_key       BIGINT
        REFERENCES reporting.dim_procedure(procedure_key),
    provider_id         INTEGER,
    performed_at        DATE,
    performed_date_key  INTEGER
        REFERENCES reporting.dim_date(date_key)
);

-- 6. BILLING FACT

-- Grain: one row per source billing_id.
-- Kept separate from encounter grain to prevent multiplying amounts
-- when an encounter has multiple diagnoses or procedures.
-- Orphan encounter_id values remain visible; encounter_key stays NULL.
CREATE TABLE reporting.fact_billing (
    billing_id       INTEGER PRIMARY KEY,
    encounter_id     INTEGER,
    encounter_key    INTEGER
        REFERENCES reporting.fact_encounter(encounter_id),
    specialty_key    BIGINT
        REFERENCES reporting.dim_specialty(specialty_key),
    billed_at        DATE,
    billed_date_key  INTEGER
        REFERENCES reporting.dim_date(date_key),
    charge_amount    NUMERIC(12,2),
    paid_amount      NUMERIC(12,2),
    payer_type       TEXT,
    payment_status   TEXT
);

-- 7. REFRESH CONTROL AND RUN LOG

-- The refresh process locks this single row to serialize refresh attempts.
CREATE TABLE reporting.refresh_control (
    control_id        SMALLINT PRIMARY KEY DEFAULT 1,
    last_started_at   TIMESTAMPTZ,
    last_finished_at  TIMESTAMPTZ,
    last_status       TEXT
        CHECK (
            last_status IS NULL
            OR last_status IN ('running', 'succeeded', 'failed')
        ),
    CONSTRAINT chk_single_control_row
        CHECK (control_id = 1)
);

INSERT INTO reporting.refresh_control (control_id)
VALUES (1)
ON CONFLICT (control_id) DO NOTHING;

CREATE TABLE reporting.refresh_run (
    run_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    started_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    finished_at     TIMESTAMPTZ,
    status          TEXT NOT NULL
        CHECK (status IN ('running', 'succeeded', 'failed')),
    error_message   TEXT,
    CONSTRAINT chk_refresh_run_times
        CHECK (finished_at IS NULL OR finished_at >= started_at)
);

-- 8. INDEXES FOR REPORTING FILTERS AND JOINS

CREATE INDEX idx_fact_encounter_patient
    ON reporting.fact_encounter(patient_id);

CREATE INDEX idx_fact_encounter_specialty_admission
    ON reporting.fact_encounter(specialty_key, admission_date_key);

CREATE INDEX idx_fact_encounter_provider
    ON reporting.fact_encounter(provider_version_key);

CREATE INDEX idx_fact_encounter_discharge
    ON reporting.fact_encounter(discharge_date, patient_id);

-- The unique constraint on (encounter_id, diagnosis_key) already
-- provides an index beginning with encounter_id.
CREATE INDEX idx_bridge_diagnosis_code
    ON reporting.bridge_diagnosis(diagnosis_key);

CREATE INDEX idx_diagnosis_lineage_bridge
    ON reporting.diagnosis_lineage(bridge_diagnosis_key);

CREATE INDEX idx_bridge_procedure_encounter
    ON reporting.bridge_procedure(encounter_id);

CREATE INDEX idx_bridge_procedure_code
    ON reporting.bridge_procedure(procedure_key);

CREATE INDEX idx_fact_billing_date_specialty
    ON reporting.fact_billing(billed_date_key, specialty_key);

CREATE INDEX idx_fact_billing_encounter
    ON reporting.fact_billing(encounter_id);

COMMIT;
