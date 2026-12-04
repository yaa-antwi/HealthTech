
-- HealthTech Analytics
-- Migration 004: Billing specialty integrity
--
-- Enforces that a billing record's specialty matches the specialty
-- recorded on its linked encounter.
--
-- Orphan billing records retain their source encounter_id but must
-- have NULL encounter_key and specialty_key.
--
-- This migration changes reporting schema only.

BEGIN;

-- Make the encounter and specialty pair a valid foreign-key target.
ALTER TABLE reporting.fact_encounter
    ADD CONSTRAINT uq_fact_encounter_encounter_specialty
    UNIQUE (encounter_id, specialty_key);

-- Replace the independent encounter foreign key with a composite
-- foreign key that validates encounter and specialty together.
ALTER TABLE reporting.fact_billing
    DROP CONSTRAINT fact_billing_encounter_key_fkey;

ALTER TABLE reporting.fact_billing
    ADD CONSTRAINT chk_fact_billing_encounter_specialty_pair
    CHECK (
        (
            encounter_key IS NULL
            AND specialty_key IS NULL
        )
        OR
        (
            encounter_key IS NOT NULL
            AND specialty_key IS NOT NULL
            AND encounter_id = encounter_key
        )
    );

ALTER TABLE reporting.fact_billing
    ADD CONSTRAINT fk_fact_billing_encounter_specialty
    FOREIGN KEY (encounter_key, specialty_key)
    REFERENCES reporting.fact_encounter (encounter_id, specialty_key);

COMMIT;