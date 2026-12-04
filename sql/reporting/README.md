# Reporting layer: run order
1. 01_ddl.sql   (tables, constraints, report views)
2. 02_seed_provider_history.sql and 03_refresh.sql   (functions only)
3. 00_roles.sql   (grants; run after 01 because the schema must exist)
4. scripts/run_refresh.sh DBNAME ["READ COMMITTED" | "REPEATABLE READ"]
Tests on a small made-up dataset: tests/reporting/ (synthetic_source.sql, synthetic_edge_cases.sql, checks_after_refresh.sql).
