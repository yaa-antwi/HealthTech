-- Read-only guard: confirm which database and schema this session is using.
SELECT current_database() AS connected_database,
       current_user AS connected_user,
       current_schema() AS current_schema,
       to_regnamespace('clinical') AS clinical_schema;

-- Stop and investigate if connected_database is not the intended test database.
-- This script does not create, drop, or modify anything.
