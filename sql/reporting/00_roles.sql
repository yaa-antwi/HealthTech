-- 00_roles.sql
-- A role that can READ the clinical schema and WRITE only the reporting schema.
-- This makes "the clinical schema is never touched" something the database enforces.
-- NOLOGIN: no password is stored anywhere. The refresh runs as this role with SET ROLE.
-- Run once, after 01_ddl.sql (the reporting schema must exist for the grants).

DO $role$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'reporting_refresh') THEN
        CREATE ROLE reporting_refresh NOLOGIN;
    END IF;
END
$role$;

GRANT USAGE ON SCHEMA clinical  TO reporting_refresh;
GRANT SELECT ON ALL TABLES IN SCHEMA clinical TO reporting_refresh;
GRANT ALL ON SCHEMA reporting TO reporting_refresh;
GRANT ALL ON ALL TABLES IN SCHEMA reporting TO reporting_refresh;
GRANT ALL ON ALL SEQUENCES IN SCHEMA reporting TO reporting_refresh;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA reporting TO reporting_refresh;
