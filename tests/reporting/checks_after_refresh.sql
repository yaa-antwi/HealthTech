\pset pager off
\echo '--- reporting/source row counts'
SELECT 'fact_encounter' AS object_name, count(*) AS rows FROM reporting.fact_encounter
UNION ALL SELECT 'fact_billing', count(*) FROM reporting.fact_billing
UNION ALL SELECT 'bridge_diagnosis', count(*) FROM reporting.bridge_diagnosis
UNION ALL SELECT 'diagnosis_lineage', count(*) FROM reporting.diagnosis_lineage
UNION ALL SELECT 'bridge_procedure', count(*) FROM reporting.bridge_procedure;

\echo '--- encounter specialty must match source encounter specialty'
SELECT count(*) AS specialty_mismatches
FROM reporting.fact_encounter f
JOIN clinical.encounters e USING (encounter_id)
WHERE f.specialty_id IS DISTINCT FROM e.specialty_id
   OR f.source_specialty_id IS DISTINCT FROM e.specialty_id;

\echo '--- billing encounter/specialty integrity'
SELECT count(*) AS invalid_billing_links
FROM reporting.fact_billing b
WHERE (b.encounter_key IS NULL) <> (b.specialty_key IS NULL)
   OR (b.encounter_key IS NOT NULL AND b.encounter_id <> b.encounter_key);

\echo '--- provider validity boundaries and overlap'
SELECT provider_id, valid_from, valid_to, is_current, department_evidence
FROM reporting.dim_provider
ORDER BY provider_id, valid_from
LIMIT 20;

\echo '--- refresh reconciliation'
SELECT check_name, source_value, reporting_value, removed_or_excluded, note
FROM reporting.refresh_reconciliation ORDER BY check_name;

\echo '--- four reporting answers'
SELECT * FROM reporting.q1_specialty_workload ORDER BY admission_month, specialty_name, visit_type LIMIT 10;
SELECT * FROM reporting.q2_diagnosis_procedure_pairs ORDER BY encounters_with_both DESC LIMIT 10;
SELECT * FROM reporting.q3_readmission_by_specialty ORDER BY specialty_name;
SELECT * FROM reporting.q4_revenue_by_specialty_month ORDER BY billing_month, specialty_name LIMIT 10;

\echo '--- refresh history'
SELECT run_id, started_at, finished_at, status, left(error_message, 100) AS error_message
FROM reporting.refresh_run ORDER BY run_id DESC LIMIT 10;
SELECT last_started_at, last_finished_at, last_status FROM reporting.refresh_control WHERE control_id = 1;
