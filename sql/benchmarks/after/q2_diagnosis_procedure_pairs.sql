SELECT *
FROM reporting.q2_diagnosis_procedure_pairs
ORDER BY encounters_with_both DESC, canonical_icd10_code, cpt_code;
