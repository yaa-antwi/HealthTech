# HealthTech Reporting Performance Measurement Report

## Target

Determine whether the reporting layer can answer all four of Dr Efua Mensah's questions quickly enough for leadership meetings.

The measurements must establish whether the reporting layer is faster than the original clinical database and whether it continues to perform as the data grows.

The brief requires testing at:

- The default scale-up factor: factor 4.
- Three times the default factor: factor 12.

The four questions to measure are:

1. Monthly encounter volumes and distinct patients by specialty and visit type.
2. Common diagnosis-and-procedure combinations.
3. Readmission rates by specialty, using a new encounter within 30 days after discharge.
4. Revenue by specialty and month, using billing records.

The brief does not give a specific response-time limit in seconds. Therefore, performance can be compared between the original database and the reporting layer, but a numerical pass or fail threshold must not be invented.

## Method

### Hardware / container specification

- Database system: PostgreSQL 16.15.
- Container: `healthtech`.
- Memory limit: 1 GB.
- Database port: 5433.
- Database engine: PostgreSQL.
- CPU allocation: Not yet recorded.
- Resource monitoring: Docker container statistics.

The original clinical data is kept separate from the reporting tables. The reporting work must not modify the clinical records.

### What was timed

Each of the four questions must be timed in two places:

1. Against the original clinical tables.
2. Against the reporting tables.

The tests must be repeated at both factor 4 and factor 12.

For each question, timing starts when the query is submitted and ends when the complete result is returned.

The reporting refresh must also be timed separately, from the start of the refresh until it completes successfully.

### Runs and figures reported

For each question and each test size:

- Run one cold test first.
- Run several warm tests afterwards.
- Report the median of the warm runs.
- Report the cold-run time separately.

A cold run is the first run under the chosen cold-test conditions. Warm runs are repeated executions after the database has had an opportunity to use its cached data.

The number of runs and test conditions must be recorded so that the measurements can be repeated.

### How to reproduce

1. Start the database:

   `sudo docker compose up -d`

2. Confirm that the database is running:

   `sudo docker compose ps`

3. Generate the benchmark datasets using the supplied scale-up script.

4. Load the factor 4 dataset and run the four questions against the original clinical tables.

5. Repeat the four questions against the reporting tables.

6. Record one cold run and several warm runs for each question.

7. Repeat the same process using the factor 12 dataset.

8. Record the reporting refresh time separately at both sizes.

9. Monitor CPU and memory use during the tests:

   `sudo docker stats --no-stream`

10. Compare the original database timings with the reporting-layer timings.

## Results

### Data preparation evidence

| Scenario         |        Encounters |          Patients |   Billing records | Status                                                |
| ---------------- | ----------------: | ----------------: | ----------------: | ----------------------------------------------------- |
| Original dataset |           138,688 |            40,520 |           136,612 | Loaded                                                |
| Factor 4         |           554,752 |           162,080 |           546,448 | Loaded into test database                             |
| Factor 12        | Not recorded here | Not recorded here | Not recorded here | Dataset checks passed; performance test not confirmed |

### Query performance

The following measurements are still required. No completed query timings are available yet.

| Scenario                                 | Runs         | Median warm  | Cold run     | Target met?     |
| ---------------------------------------- | ------------ | ------------ | ------------ | --------------- |
| Question 1: Clinical database, factor 4  | Not measured | Not measured | Not measured | Not established |
| Question 1: Reporting layer, factor 4    | Not measured | Not measured | Not measured | Not established |
| Question 2: Clinical database, factor 4  | Not measured | Not measured | Not measured | Not established |
| Question 2: Reporting layer, factor 4    | Not measured | Not measured | Not measured | Not established |
| Question 3: Clinical database, factor 4  | Not measured | Not measured | Not measured | Not established |
| Question 3: Reporting layer, factor 4    | Not measured | Not measured | Not measured | Not established |
| Question 4: Clinical database, factor 4  | Not measured | Not measured | Not measured | Not established |
| Question 4: Reporting layer, factor 4    | Not measured | Not measured | Not measured | Not established |
| Question 1: Clinical database, factor 12 | Not measured | Not measured | Not measured | Not established |
| Question 1: Reporting layer, factor 12   | Not measured | Not measured | Not measured | Not established |
| Question 2: Clinical database, factor 12 | Not measured | Not measured | Not measured | Not established |
| Question 2: Reporting layer, factor 12   | Not measured | Not measured | Not measured | Not established |
| Question 3: Clinical database, factor 12 | Not measured | Not measured | Not measured | Not established |
| Question 3: Reporting layer, factor 12   | Not measured | Not measured | Not measured | Not established |
| Question 4: Clinical database, factor 12 | Not measured | Not measured | Not measured | Not established |
| Question 4: Reporting layer, factor 12   | Not measured | Not measured | Not measured | Not established |

### Reporting refresh and resource use

The factor 4 reporting refresh was started but did not finish within the available testing time.

One resource observation was captured while it was running:

| Measurement           | Observed value |
| --------------------- | -------------: |
| CPU use               |        111.69% |
| Memory use            |      520.2 MiB |
| Memory limit          |          1 GiB |
| Memory use percentage |         50.80% |
| Block input           |        1.65 GB |
| Block output          |        3.77 GB |

These figures describe database activity during an unfinished refresh. They do not establish the completed refresh time or the final resource requirements.

## Before / after

The comparison must use the same question, dataset size and test conditions.

| Query / stage                                   | Before: clinical database | After: reporting layer    | Change        |
| ----------------------------------------------- | ------------------------- | ------------------------- | ------------- |
| Monthly encounters, factor 4                    | Not measured              | Not measured              | Not available |
| Diagnosis-and-procedure combinations, factor 4  | Not measured              | Not measured              | Not available |
| Readmission rates, factor 4                     | Not measured              | Not measured              | Not available |
| Revenue by specialty and month, factor 4        | Not measured              | Not measured              | Not available |
| Monthly encounters, factor 12                   | Not measured              | Not measured              | Not available |
| Diagnosis-and-procedure combinations, factor 12 | Not measured              | Not measured              | Not available |
| Readmission rates, factor 12                    | Not measured              | Not measured              | Not available |
| Revenue by specialty and month, factor 12       | Not measured              | Not measured              | Not available |
| Reporting refresh, factor 4                     | Not applicable            | Started but not completed | Not available |
| Reporting refresh, factor 12                    | Not applicable            | Not measured              | Not available |

## Caveats

- The factor 4 dataset was successfully loaded into the test database, but its reporting refresh did not finish within the available testing time.
- The factor 12 dataset passed its data checks, but its database loading, reporting refresh and query performance have not been confirmed.
- The original clinical database query timings have not yet been recorded at either required test size.
- The reporting-layer query timings have not yet been recorded.
- No median warm-run or cold-run query results are available.
- The resource figures are a single observation during an unfinished refresh, not a completed performance measurement.
- Concurrent-user performance has not yet been established.
- The brief requires the clinical database to remain untouched. This must be verified through the test setup and evidence, not assumed from query timings.
- No conclusion can yet be made that the reporting layer meets the performance expectations.
