BEGIN;

CREATE EXTENSION IF NOT EXISTS btree_gist;

-- Prevent overlapping validity periods for the same provider.
-- Adjacent periods are allowed.
ALTER TABLE reporting.dim_provider
    ADD CONSTRAINT ex_provider_version_no_overlap
    EXCLUDE USING gist (
        provider_id WITH =,
        daterange(valid_from, valid_to, '[)') WITH &&
    );

-- Support a composite foreign key that checks patient identity.
ALTER TABLE reporting.fact_encounter
    ADD CONSTRAINT uq_fact_encounter_encounter_patient
    UNIQUE (encounter_id, patient_id);

-- A next encounter cannot be assigned when the patient is unknown.
ALTER TABLE reporting.fact_encounter
    ADD CONSTRAINT chk_next_encounter_requires_patient
    CHECK (
        next_encounter_id IS NULL
        OR patient_id IS NOT NULL
    );

-- Ensure the next encounter belongs to the same patient.
ALTER TABLE reporting.fact_encounter
    ADD CONSTRAINT fk_next_encounter_same_patient
    FOREIGN KEY (next_encounter_id, patient_id)
    REFERENCES reporting.fact_encounter (encounter_id, patient_id);

COMMIT;
