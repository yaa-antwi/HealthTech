-- 004_reporting_alignment.sql
-- Idempotent alignment for the accepted reporting design.
-- Run after reporting_schema.sql and migrations 001-003.
-- Safe to rerun if the previous 004 flags or billing migration was already applied.
-- Changes reporting only. Never writes to clinical.
BEGIN;

ALTER TABLE reporting.fact_encounter
    ADD COLUMN IF NOT EXISTS source_specialty_id INTEGER,
    ADD COLUMN IF NOT EXISTS returned_same_day BOOLEAN,
    ADD COLUMN IF NOT EXISTS next_visit_starts_before_discharge BOOLEAN;

COMMENT ON COLUMN reporting.fact_encounter.specialty_id IS
    'Reporting specialty: the specialty recorded on this encounter, not the provider current specialty.';
COMMENT ON COLUMN reporting.fact_encounter.source_specialty_id IS
    'Copy of the encounter specialty_id retained for source reconciliation.';
COMMENT ON COLUMN reporting.fact_encounter.department_id IS
    'Department recorded directly on the encounter. Provider-version department history is held separately in dim_provider.';
COMMENT ON COLUMN reporting.fact_encounter.returned_same_day IS
    'The next encounter starts on the discharge date; shown separately and not counted as a 1-30 day readmission.';
COMMENT ON COLUMN reporting.fact_encounter.next_visit_starts_before_discharge IS
    'The next encounter starts before this encounter discharge; retained as a data-quality exception.';

CREATE TABLE IF NOT EXISTS reporting.summary_q1_specialty_month (
    admission_month DATE NOT NULL,
    specialty_name TEXT NOT NULL,
    visit_type TEXT NOT NULL,
    encounter_count INTEGER NOT NULL,
    distinct_patient_count INTEGER NOT NULL,
    PRIMARY KEY (admission_month, specialty_name, visit_type)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q1_monthly_total (
    admission_month DATE PRIMARY KEY,
    encounter_count INTEGER NOT NULL,
    distinct_patient_count INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS reporting.summary_q2_pairs (
    diagnosis_key BIGINT NOT NULL REFERENCES reporting.dim_diagnosis(diagnosis_key),
    procedure_key BIGINT NOT NULL REFERENCES reporting.dim_procedure(procedure_key),
    encounters_with_both INTEGER NOT NULL,
    PRIMARY KEY (diagnosis_key, procedure_key)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q3_readmission (
    specialty_name TEXT PRIMARY KEY,
    discharge_count INTEGER NOT NULL,
    readmission_count INTEGER NOT NULL,
    readmission_rate_percent NUMERIC(5,1) NOT NULL,
    same_day_return_count INTEGER NOT NULL,
    next_visit_before_discharge_count INTEGER NOT NULL,
    strict_discharge_count INTEGER NOT NULL,
    strict_readmission_count INTEGER NOT NULL,
    strict_readmission_rate_percent NUMERIC(5,1)
);
CREATE TABLE IF NOT EXISTS reporting.summary_q4_revenue (
    billing_month DATE NOT NULL,
    specialty_name TEXT NOT NULL,
    bill_count INTEGER NOT NULL,
    total_charged NUMERIC(16,2) NOT NULL,
    total_recorded_payments NUMERIC(16,2) NOT NULL,
    PRIMARY KEY (billing_month, specialty_name)
);
CREATE TABLE IF NOT EXISTS reporting.refresh_reconciliation (
    check_name TEXT PRIMARY KEY,
    source_value NUMERIC,
    reporting_value NUMERIC,
    removed_or_excluded NUMERIC,
    note TEXT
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

DO $migration$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'uq_fact_encounter_encounter_specialty'
          AND conrelid = 'reporting.fact_encounter'::regclass
    ) THEN
        ALTER TABLE reporting.fact_encounter
            ADD CONSTRAINT uq_fact_encounter_encounter_specialty UNIQUE (encounter_id, specialty_key);
    END IF;

    IF EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fact_billing_encounter_key_fkey'
          AND conrelid = 'reporting.fact_billing'::regclass
    ) THEN
        ALTER TABLE reporting.fact_billing DROP CONSTRAINT fact_billing_encounter_key_fkey;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_fact_billing_encounter_specialty_pair'
          AND conrelid = 'reporting.fact_billing'::regclass
    ) THEN
        ALTER TABLE reporting.fact_billing
            ADD CONSTRAINT chk_fact_billing_encounter_specialty_pair
            CHECK (
                (encounter_key IS NULL AND specialty_key IS NULL)
                OR
                (encounter_key IS NOT NULL AND specialty_key IS NOT NULL AND encounter_id = encounter_key)
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_fact_billing_encounter_specialty'
          AND conrelid = 'reporting.fact_billing'::regclass
    ) THEN
        ALTER TABLE reporting.fact_billing
            ADD CONSTRAINT fk_fact_billing_encounter_specialty
            FOREIGN KEY (encounter_key, specialty_key)
            REFERENCES reporting.fact_encounter (encounter_id, specialty_key);
    END IF;
END
$migration$;

COMMIT;
