-- HealthTech reporting schema migration
-- Revises diagnosis modelling to match ADR-003.
--
-- Both existing diagnosis tables were verified empty before this migration.
-- Only reporting diagnosis tables are changed.
-- The clinical schema is not modified.

BEGIN;

-- Remove the old bridge first because it references the diagnosis dimension.
DROP TABLE reporting.bridge_diagnosis;

DROP TABLE reporting.dim_diagnosis;

-- One row per canonical ICD-10 code.
CREATE TABLE reporting.dim_diagnosis (
    diagnosis_key          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    canonical_icd10_code   TEXT NOT NULL UNIQUE,
    icd10_description      TEXT
);

-- Grain: one row per encounter per canonical diagnosis.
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

-- Grain: one row per original source diagnosis_id.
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

-- The unique constraint on (encounter_id, diagnosis_key)
-- already provides an index beginning with encounter_id.
CREATE INDEX idx_bridge_diagnosis_code
    ON reporting.bridge_diagnosis(diagnosis_key);

CREATE INDEX idx_diagnosis_lineage_bridge
    ON reporting.diagnosis_lineage(bridge_diagnosis_key);

COMMIT;
