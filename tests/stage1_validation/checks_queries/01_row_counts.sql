-- Eight source/reporting table counts. Run separately in each test database.
SELECT 'specialties' AS table_name, COUNT(*) AS row_count FROM clinical.specialties
UNION ALL SELECT 'departments', COUNT(*) FROM clinical.departments
UNION ALL SELECT 'providers',   COUNT(*) FROM clinical.providers
UNION ALL SELECT 'patients',    COUNT(*) FROM clinical.patients
UNION ALL SELECT 'encounters',  COUNT(*) FROM clinical.encounters
UNION ALL SELECT 'diagnoses',   COUNT(*) FROM clinical.diagnoses
UNION ALL SELECT 'procedures',  COUNT(*) FROM clinical.procedures
UNION ALL SELECT 'billing',     COUNT(*) FROM clinical.billing
ORDER BY table_name;
