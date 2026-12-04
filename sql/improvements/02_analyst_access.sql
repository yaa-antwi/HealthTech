-- HealthTech Analytics
-- Improvement: Read-only analyst access
--
-- Purpose:
-- Give analysts access to approved self-service views only.
--
-- The group role has no login. Individual analyst accounts
-- can be granted membership in this role separately.

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_roles
        WHERE rolname = 'healthtech_analyst'
    ) THEN
        CREATE ROLE healthtech_analyst NOLOGIN;
    END IF;
END
$$;

-- Allow analysts to reference objects in the reporting schema.
GRANT USAGE ON SCHEMA reporting
TO healthtech_analyst;

-- Grant read access only to the four approved analytical views.
GRANT SELECT ON
    reporting.v_analyst_encounters,
    reporting.v_analyst_diagnoses,
    reporting.v_analyst_procedures,
    reporting.v_analyst_billing
TO healthtech_analyst;
