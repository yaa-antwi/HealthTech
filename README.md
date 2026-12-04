# HealthTech

## 1. Project overview

HealthTech Analytics is a PostgreSQL reporting-layer project for hospital analytics.

The supplied clinical database contains operational data about patients, encounters, providers, diagnoses, procedures and billing. Running complex analytical queries directly against this database can affect the workload of the clinical system.

This project provides a separate reporting schema in the same PostgreSQL database. It transforms the clinical data into a reporting model that supports four analytical questions:

1. Monthly encounter volumes and distinct patients by specialty and visit type.
2. Diagnosis and procedure combinations recorded within encounters.
3. Returns to hospital within 1–30 days after discharge.
4. Charged and paid amounts by billing month and specialty.

The reporting layer is designed to keep analytical work separate from the clinical source tables.

## 2. Architecture

The project uses one PostgreSQL database:

- Database: `healthtech`
- Source schema: `clinical`
- Reporting schema: `reporting`
- PostgreSQL version: `16.15`
- Docker service: `db`

The `clinical` schema contains the supplied source data. The `reporting` schema contains the analytical model, reporting tables, refresh controls and supporting objects.

**Important:** The clinical source schema must not be modified by the reporting process. The reporting process reads from `clinical` and writes to `reporting`.

The project uses a reporting-layer design rather than creating a second database on the same PostgreSQL instance.

## 3. Project structure

```text
HealthTech/
├── resources/
│   ├── data/
│   ├── schema.sql
│   └── load.sql
├── reporting_resources/
│   ├── reporting_schema.sql
│   ├── 001_diagnosis_model_revision.sql
│   ├── 002_refresh_run_consistency.sql
│   ├── 003_history_and_readmission_integrity.sql
│   ├── 004_billing_specialty_integrity.sql
│   ├── 004_flags_summaries_reconciliation.sql
│   ├── 004_reporting_alignment.sql
│   ├── 005_refresh.sql
│   ├── 006_roles.sql
│   └── scripts/
│       └── run_refresh.sh
├── sql/
│   └── improvements/
├── tests/
├── scripts/
├── scaled_benchmark/
├── backups/
├── .env
├── .env.example
├── .gitignore
└── README.md
```

# HealthTech Analytics

PostgreSQL project for analyzing the clinical extract and for rebuilding a reporting layer on refresh.

## Requirements

- Linux or WSL
- Docker with Docker Compose
- Python 3
- Bash
- `sudo` access

The project is run from the directory containing `docker-compose.yml`.

## 1. Configure Docker PostgreSQL

```bash
cp .env.example .env
```

Set a password in `.env`:

```text
POSTGRES_PASSWORD=choose_a_local_password
```

Start PostgreSQL:

```bash
sudo docker compose up -d --wait
sudo docker compose ps
```

The database is exposed on host port `5433`. Inside the project, the service name is `db`.

## 2. Load the sample clinical database

Create or reset the sample tables:

```bash
sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
  -P pager=off -U healthtech -d healthtech \
  -f /work/resources/schema.sql

sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
  -P pager=off -U healthtech -d healthtech \
  -f /work/resources/load.sql
```

Verify the source row counts:

```bash
sudo docker compose exec -T db psql -X -P pager=off \
  -U healthtech -d healthtech \
  -c "SELECT 'encounters', count(*) FROM clinical.encounters UNION ALL
      SELECT 'diagnoses', count(*) FROM clinical.diagnoses UNION ALL
      SELECT 'procedures', count(*) FROM clinical.procedures UNION ALL
      SELECT 'billing', count(*) FROM clinical.billing;"
```

## 3. Install the reporting layer

Run these files in order. The SQL scripts are intentionally repeatable where possible.

```bash
sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
  -P pager=off -U healthtech -d healthtech \
  -f /work/sql/reporting/01_ddl.sql

sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
  -P pager=off -U healthtech -d healthtech \
  -f /work/sql/reporting/02_seed_provider_history.sql

sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
  -P pager=off -U healthtech -d healthtech \
  -f /work/sql/reporting/03_refresh.sql

sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
  -P pager=off -U healthtech -d healthtech \
  -f /work/sql/reporting/00_roles.sql
```

## 4. Run a reporting refresh

The supported isolation levels are `READ COMMITTED` and `REPEATABLE READ`.

```bash
bash scripts/run_refresh.sh healthtech
bash scripts/run_refresh.sh healthtech REPEATABLE READ
```

Check the refresh result:

```bash
sudo docker compose exec -T db psql -X -P pager=off \
  -U healthtech -d healthtech \
  -c "TABLE reporting.refresh_control;"

sudo docker compose exec -T db psql -X -P pager=off \
  -U healthtech -d healthtech \
  -c "SELECT * FROM reporting.refresh_run ORDER BY run_id DESC LIMIT 10;"
```

## 5. Run reporting checks

After a successful refresh:

```bash
sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
  -P pager=off -U healthtech -d healthtech \
  -f /work/tests/reporting/checks_after_refresh.sql
```

The four reporting answers are also available as views:

```sql
SELECT * FROM reporting.q1_specialty_workload;
SELECT * FROM reporting.q2_diagnosis_procedure_pairs;
SELECT * FROM reporting.q3_readmission_by_specialty;
SELECT * FROM reporting.q4_revenue_by_specialty_month;
```

## 6. Run the source validation and before measurements

Linux users can run the validation queries directly:

```bash
for sql_file in sql/stage1_validation/checks_queries/*.sql; do
  sudo docker compose exec -T db psql -X -v ON_ERROR_STOP=1 \
    -P pager=off -U healthtech -d healthtech \
    -f "/work/$sql_file" || break
 done
```

On a system with PowerShell, the project stages can be run one at a time:

```powershell
pwsh scripts/run_before_tests.ps1 -Stage validate
pwsh scripts/run_before_tests.ps1 -Stage scale
pwsh scripts/run_before_tests.ps1 -Stage load
pwsh scripts/run_before_tests.ps1 -Stage analyze
pwsh scripts/run_before_tests.ps1 -Stage time
```

The source benchmark SQL files are under `sql/benchmarks/before/`, and the measured output is written to `sql/benchmarks/before_results/timings_before.csv`.

## 7. Run after benchmarks

Create the scaled CSV files if they do not already exist:

```bash
python3 tests/scale_up.py --src resources/data --factor 4 --out scaled/factor_4
python3 tests/scale_up.py --src resources/data --factor 12 --out scaled/factor_12
```

The benchmark databases must already exist with names `healthtech_default` and `healthtech_3x`. The script reuses them and does not recreate them.

Run the benchmark script:

```bash
bash scripts/run_after_benchmarks.sh
```

Results are written to:

- `logs/after_performance_measurements.csv`
- `logs/after_performance_runs/`

## 8. Stop or reset Docker

Stop the containers without deleting data:

```bash
sudo docker compose down
```

Start it again with:

```bash
sudo docker compose up -d --wait
```

To remove all project database data, including the sample and benchmark databases:

```bash
sudo docker compose down -v
```

The `-v` option deletes the Docker volume. It cannot be undone.

## 9. Useful paths

- Source DDL: `resources/schema.sql`
- Source load: `resources/load.sql`
- Source data: `resources/data/`
- Reporting DDL and views: `sql/reporting/`
- Reporting refresh: `scripts/run_refresh.sh`
- Reporting tests: `tests/reporting/`
- Source audit: `sql/source_audit/`
- Before benchmarks: `sql/benchmarks/before/`
- After benchmarks: `sql/benchmarks/after/`
- Findings: `docs/data_findings.md`
- Source ERD: `docs/source_erd.md`
- Reporting ERD: `docs/reporting_erd.md`
