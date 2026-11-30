-- Investigation 2: Which columns can be empty?

SELECT
    table_name,
    column_name,
    data_type,
    is_nullable
FROM information_schema.columns
WHERE table_schema = 'clinical'
ORDER BY table_name, ordinal_position;