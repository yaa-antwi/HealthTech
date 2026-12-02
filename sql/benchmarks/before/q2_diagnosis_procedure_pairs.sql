-- Q2: What conditions and treatments go together, network-wide?
-- A pair is one diagnosis code and one procedure code in the same encounter.
-- Each pair is counted once per encounter (COUNT DISTINCT), because joining
-- diagnoses to procedures multiplies rows when an encounter has several of each.
-- Codes are grouped exactly as stored (no trimming, no case change).
SELECT d.icd10_code                          AS diagnosis_code,
       d.icd10_description                   AS diagnosis_description,
       pr.cpt_code                           AS procedure_code,
       pr.cpt_description                    AS procedure_description,
       COUNT(DISTINCT d.encounter_id)        AS encounter_count
FROM clinical.diagnoses d
JOIN clinical.procedures pr ON pr.encounter_id = d.encounter_id
GROUP BY d.icd10_code, d.icd10_description, pr.cpt_code, pr.cpt_description
ORDER BY encounter_count DESC, diagnosis_code, procedure_code;