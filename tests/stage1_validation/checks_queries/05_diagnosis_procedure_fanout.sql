-- Distinct diagnosis/procedure co-occurrence pairs. This is not proof of causation.
WITH pairs AS (
    SELECT d.icd10_code, pr.cpt_code,
           COUNT(DISTINCT d.encounter_id) AS n
    FROM clinical.diagnoses d
    JOIN clinical.procedures pr ON pr.encounter_id = d.encounter_id
    GROUP BY d.icd10_code, pr.cpt_code
)
SELECT COUNT(*) AS pair_count,
       COUNT(DISTINCT icd10_code) AS diagnosis_codes,
       COUNT(DISTINCT cpt_code) AS procedure_codes,
       MIN(n) AS min_encounters,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY n) AS median_encounters,
       MAX(n) AS max_encounters
FROM pairs;

-- Encounter fan-out without multiplying the encounter rows in the final count.
WITH dx AS (
    SELECT encounter_id, COUNT(*) AS c
    FROM clinical.diagnoses GROUP BY encounter_id
),
px AS (
    SELECT encounter_id, COUNT(*) AS c
    FROM clinical.procedures GROUP BY encounter_id
)
SELECT COUNT(*) AS encounters,
       COUNT(dx.c) AS with_diagnoses,
       COUNT(px.c) AS with_procedures,
       COUNT(*) FILTER (WHERE dx.c IS NOT NULL AND px.c IS NOT NULL) AS with_both,
       ROUND(AVG(dx.c), 2) AS avg_diagnoses_per_encounter,
       ROUND(AVG(px.c), 2) AS avg_procedures_per_encounter,
       MAX(dx.c) AS max_diagnoses,
       MAX(px.c) AS max_procedures
FROM clinical.encounters e
LEFT JOIN dx ON dx.encounter_id = e.encounter_id
LEFT JOIN px ON px.encounter_id = e.encounter_id;
