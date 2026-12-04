-- 006_roles.sql
-- Run once after the reporting schema, alignment migration, and refresh functions exist.
-- The refresh role can read clinical but write only to reporting.
DO $role$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'reporting_refresh') THEN
        CREATE ROLE reporting_refresh NOLOGIN;
    END IF;
END
$role$;

GRANT USAGE ON SCHEMA clinical TO reporting_refresh;
GRANT SELECT ON ALL TABLES IN SCHEMA clinical TO reporting_refresh;
GRANT USAGE, CREATE ON SCHEMA reporting TO reporting_refresh;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA reporting TO reporting_refresh;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA reporting TO reporting_refresh;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA reporting TO reporting_refresh;
GRANT reporting_refresh TO healthtech;
