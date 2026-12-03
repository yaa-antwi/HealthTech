-- Read-only check of ANALYZE timestamps for the eight clinical tables.
-- load.sql should run ANALYZE after COPY. A recent last_analyze is expected.
SELECT schemaname, relname AS table_name,
       last_analyze, last_autoanalyze,
       n_live_tup AS estimated_live_rows
FROM pg_stat_user_tables
WHERE schemaname = 'clinical'
  AND relname IN ('specialties','departments','providers','patients',
                  'encounters','diagnoses','procedures','billing')
ORDER BY relname;
