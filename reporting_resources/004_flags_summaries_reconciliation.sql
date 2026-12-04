-- 004_flags_summaries_reconciliation.sql
-- Adds what the refresh needs on top of reporting_schema.sql and migrations 001 to 003:
--   * check column for the visit's own specialty copy (F-07, ADR-002 3A)
--   * readmission side flags (same-day return, next visit starts before discharge)
--   * pre-computed answer tables (ADR-004) and report views
--   * a reconciliation table: every source row is in the layer or listed as removed
-- The clinical schema is not touched.
BEGIN;

ALTER TABLE reporting.fact_encounter
    ADD COLUMN IF NOT EXISTS source_specialty_id                 INTEGER,
    ADD COLUMN IF NOT EXISTS returned_same_day                   BOOLEAN,
    ADD COLUMN IF NOT EXISTS next_visit_starts_before_discharge  BOOLEAN;

COMMENT ON COLUMN reporting.fact_encounter.specialty_id IS
    'Visit specialty, taken from the provider version valid on the admission date (decision, F-07).';
COMMENT ON COLUMN reporting.fact_encounter.source_specialty_id IS
    'The specialty copied onto the visit in the source. Kept as a check column. Not used in reports.';
COMMENT ON COLUMN reporting.fact_encounter.department_id IS
    'The visit''s own department as stored in the source. Empty for Sep 2024 to Jun 2025. For reports use the provider version.';
COMMENT ON COLUMN reporting.fact_encounter.returned_same_day IS
    'Next visit starts on the discharge day (0 days). Shown apart, not counted as a readmission.';
COMMENT ON COLUMN reporting.fact_encounter.next_visit_starts_before_discharge IS
    'Next visit starts before this discharge (negative gap). Not counted as a readmission.';

CREATE TABLE IF NOT EXISTS reporting.summary_q1_specialty_month (
    admission_month        DATE NOT NULL,
    specialty_name         TEXT NOT NULL,
    visit_type             TEXT NOT NULL,
    encounter_count        INTEGER NOT NULL,
    distinct_patient_count INTEGER NOT NULL,   -- counted inside this row only: never add rows together
    PRIMARY KEY (admission_month, specialty_name, visit_type)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q1_monthly_total (
    admission_month        DATE PRIMARY KEY,
    encounter_count        INTEGER NOT NULL,
    distinct_patient_count INTEGER NOT NULL    -- the correct monthly patient total
);
CREATE TABLE IF NOT EXISTS reporting.summary_q2_pairs (
    diagnosis_key          BIGINT NOT NULL REFERENCES reporting.dim_diagnosis (diagnosis_key),
    procedure_key          BIGINT NOT NULL REFERENCES reporting.dim_procedure (procedure_key),
    encounters_with_both   INTEGER NOT NULL,   -- co-occurrence in one encounter, not proof of cause
    PRIMARY KEY (diagnosis_key, procedure_key)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q3_readmission (
    specialty_name              TEXT PRIMARY KEY,
    discharge_count             INTEGER NOT NULL,
    readmission_count           INTEGER NOT NULL,   -- next visit 1 to 30 days after discharge
    readmission_rate_percent    NUMERIC(5,1) NOT NULL,
    same_day_return_count       INTEGER NOT NULL,   -- shown apart, not in readmission_count
    next_visit_before_discharge_count INTEGER NOT NULL,
    strict_discharge_count      INTEGER NOT NULL,   -- discharges that did not end in death or a planned return
    strict_readmission_count    INTEGER NOT NULL,
    strict_readmission_rate_percent NUMERIC(5,1)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q4_revenue (
    billing_month          DATE NOT NULL,
    specialty_name         TEXT NOT NULL,
    bill_count             INTEGER NOT NULL,
    total_charged          NUMERIC(16,2) NOT NULL,
    total_recorded_payments NUMERIC(16,2) NOT NULL,   -- "recorded payments": see F-03
    PRIMARY KEY (billing_month, specialty_name)
);
CREATE TABLE IF NOT EXISTS reporting.refresh_reconciliation (
    check_name          TEXT PRIMARY KEY,
    source_value        NUMERIC,
    reporting_value     NUMERIC,
    removed_or_excluded NUMERIC,
    note                TEXT
);

CREATE OR REPLACE VIEW reporting.q1_specialty_workload AS
SELECT admission_month, specialty_name, visit_type, encounter_count, distinct_patient_count
FROM reporting.summary_q1_specialty_month;

CREATE OR REPLACE VIEW reporting.q2_diagnosis_procedure_pairs AS
SELECT d.canonical_icd10_code, d.icd10_description, p.cpt_code, p.cpt_description, s.encounters_with_both
FROM reporting.summary_q2_pairs s
JOIN reporting.dim_diagnosis d ON d.diagnosis_key = s.diagnosis_key
JOIN reporting.dim_procedure p ON p.procedure_key = s.procedure_key;

CREATE OR REPLACE VIEW reporting.q3_readmission_by_specialty AS
SELECT * FROM reporting.summary_q3_readmission;

CREATE OR REPLACE VIEW reporting.q4_revenue_by_specialty_month AS
SELECT * FROM reporting.summary_q4_revenue;

COMMIT;
