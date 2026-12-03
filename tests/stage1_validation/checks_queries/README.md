# Stage 1 validation queries

These scripts validate the supplied HealthTech sample and the two generated performance-test datasets. They are read-only queries. They do not create, drop, or load databases.

## Run order

Run the checks against the original sample database first. Use `-d healthtech` explicitly. Do not run `resources/schema.sql` against this supplied sample database.

1. `00_target_database_check.sql` - confirm the database name and schema.
2. `01_row_counts.sql` - confirm all eight table counts.
3. `02_billing_grain.sql` through `06_max_ids.sql` - rerun the sample diagnostics that need PostgreSQL confirmation.
4. `07_relationships.sql` and `08_stored_twice.sql` - rerun the source relationship and candidate-duplicate audits.
5. `09_analyze_status.sql` - check table statistics after loading.
6. `10_q1_specialty_workload.sql` through `13_q4_revenue_by_specialty_month.sql` - capture the four baseline report queries.
7. `17_readmission_by_next_visit_type.sql` - examine readmission timing by the next encounter's visit type.
8. `18_billing_multi_row_vs_duplicates.sql` - determine whether encounters with multiple billing rows contain exact copies or different billing records.
9. `14_decision_evidence.sql`, `15_department_recoverability.sql`, and `16_fault_effect.sql` - supporting evidence for the relevant architecture decisions.

For performance evidence, capture each baseline query with `EXPLAIN (ANALYZE, BUFFERS)`. Keep the original output files in `sql/benchmarks/before_results/`; save new PostgreSQL-confirmed outputs separately so the original baseline evidence is not overwritten.

## Q3 reconciliation

Run `04_readmission_gap_buckets.sql`, `12_q3_readmission_by_specialty.sql`, and `17_readmission_by_next_visit_type.sql` on the same database. Compare their date rules and totals. Query 12 sequences all encounters before filtering to discharged encounters, avoiding the earlier issue where filtering first could skip an intervening encounter without a discharge date. Do not assume the three totals must be equal: they group/count different things.

## Q4 billing interpretation

Query 18 checks whether multiple billing rows for an encounter are exact repeated versions or contain differences. It does not decide what Finance means by revenue. Keep charges, payments, outstanding balances, and written-off amounts distinct until the business definition is confirmed.

## Scale-up outputs

The scaling script is `scripts/scale_up.py`. Its input is `resources/data/`. Use explicit output paths:

```powershell
python scripts/scale_up.py --src resources/data --factor 4 --out scaled/factor_4
python scripts/scale_up.py --src resources/data --factor 12 --out scaled/factor_12
```

Factor 4 is the selected default test size (554,752 encounters). Factor 12 is three times that default (1,664,256 encounters). These datasets repeat the supplied sample's reporting patterns; they do not simulate a larger hospital network. The source CSVs are not modified. The output folders must not already contain files.

After generating the folders, run the row-count, relationship, and stored-twice checks against the corresponding test databases. Expected counts and duplicate/orphan multipliers are documented in the root `docs/data_findings.md` and in the validation pack notes. These expected multipliers are not PostgreSQL measurements until you run the SQL and inspect its output.

## Safety

- Always specify the target database with `psql -d ...`.
- `resources/schema.sql` begins by dropping the `clinical` schema. Use it only against an intended empty test database, never against the supplied `healthtech` sample.
- The Compose service is `db`, the container is `healthtech`, and the existing named volume is `resources_pgdata`. Do not change these settings as part of this validation work.
- The Compose bind mount maps the project root to `/work`. The load script expects to run from `/work/resources`, where its relative `data/...` paths resolve to `/work/resources/data/...`.
- Check free disk space before loading the larger dataset. Both test databases use the same Docker volume as the sample database.
- The current pack does not create databases or run destructive schema/load commands. Those steps must be performed deliberately after checking the target and disk space.
