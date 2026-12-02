-- 05 What is unique, and what only looks unique?

\echo ' 5A. Keys the schema declares '
SELECT conrelid::regclass AS table_name, conname AS key_name
FROM pg_constraint WHERE contype IN ('p', 'u') AND connamespace = 'clinical'::regnamespace ORDER BY 1;

\echo ' 5B. Same name and date of birth under different patient_ids '
SELECT COUNT(*) AS possible_duplicate_groups
FROM (SELECT 1 FROM clinical.patients GROUP BY lower(first_name), lower(last_name), date_of_birth HAVING COUNT(*) > 1) x;

\echo ' 5C. Repeated NPI numbers '
SELECT COUNT(*) AS repeated_npi_values
FROM (SELECT npi FROM clinical.providers GROUP BY npi HAVING COUNT(*) > 1) x;

\echo ' 5D. Department rows, names and hospitals '
SELECT COUNT(*) AS department_rows, COUNT(DISTINCT department_name) AS distinct_names, COUNT(DISTINCT hospital_id) AS hospitals
FROM clinical.departments;