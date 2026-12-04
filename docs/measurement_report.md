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
- Memory limit: 1 GiB.
- Database port: 5433.
- Database engine: PostgreSQL.
- CPU allocation: 1 CPU.
- PostgreSQL `shared_buffers`: 128 MiB.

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

| Scenario         | Encounters | Patients | Billing records | Status                                                                       |
| ---------------- | ---------: | -------: | --------------: | ---------------------------------------------------------------------------- |
| Original dataset |    138,688 |   40,520 |         136,612 | Loaded                                                                       |
| Factor 4         |    554,752 |  162,080 |         546,448 | Loaded into `healthtech_default`                                             |
| Factor 12        |  1,664,256 |  486,240 |       1,639,344 | Scale files passed all checks; database load not verified in `healthtech_3x` |

The database named `healthtech_3x` contained 138,688 clinical encounters, which is the original data volume. It did not contain the required factor 12 dataset.

### Reporting-layer query performance: factor 4

The factor 4 database contained 554,752 clinical encounters. The reporting fact table contained 138,427 encounters.

Each report was measured once under cold-cache conditions and three times under warm-cache conditions.

| Question                                                                 | Cold run (ms) | Warm run 1 (ms) | Warm run 2 (ms) | Warm run 3 (ms) | Median warm (ms) |
| ------------------------------------------------------------------------ | ------------: | --------------: | --------------: | --------------: | ---------------: |
| Q1: Monthly encounters and distinct patients by specialty and visit type |         6.611 |           4.304 |           4.549 |           3.431 |            4.304 |
| Q2: Diagnosis-and-procedure combinations                                 |         6.065 |           6.561 |           5.616 |           6.617 |            6.561 |
| Q3: Readmissions by specialty                                            |         2.111 |           2.929 |           2.896 |           2.507 |            2.896 |
| Q4: Revenue by specialty and month                                       |         3.422 |           3.189 |           2.978 |           3.431 |            3.189 |

### Additional measurements from the incorrectly labelled 3x database

The script completed all four measurements against `healthtech_3x`. However, subsequent checks showed that this database contained only 138,688 clinical encounters, not the required factor 12 data.

These measurements are retained for transparency but cannot be used as factor 12 results.

| Question                                                                 | Cold run (ms) | Warm run 1 (ms) | Warm run 2 (ms) | Warm run 3 (ms) | Median warm (ms) |
| ------------------------------------------------------------------------ | ------------: | --------------: | --------------: | --------------: | ---------------: |
| Q1: Monthly encounters and distinct patients by specialty and visit type |         6.358 |           4.377 |           3.951 |           4.586 |            4.377 |
| Q2: Diagnosis-and-procedure combinations                                 |         6.692 |           6.258 |           6.351 |           5.388 |            6.258 |
| Q3: Readmissions by specialty                                            |         2.416 |           2.317 |           2.338 |           2.583 |            2.338 |
| Q4: Revenue by specialty and month                                       |         3.357 |           3.781 |           3.169 |           3.391 |            3.391 |

### Reporting refresh and resource use

The earlier factor 4 refresh attempt was observed running but did not finish within the available testing time. A later check found that the reporting fact table contained 138,427 encounters in both test databases.

The completed query measurement script reused the existing reporting data. It did not record a new reporting refresh duration.

One resource observation was captured during the earlier unfinished refresh:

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

| Query / stage                                        | Before: clinical database | After: reporting layer                                                | Change              |
| ---------------------------------------------------- | ------------------------- | --------------------------------------------------------------------- | ------------------- |
| Monthly encounters, factor 4                         | 2,512.667 ms median warm  | 4.304 ms median warm                                                  | 99.83% faster       |
| Diagnosis-and-procedure combinations, factor 4       | 5,045.324 ms median warm  | 6.561 ms median warm                                                  | 99.87% faster       |
| Readmission rates, factor 4                          | 573.991 ms median warm    | 2.896 ms median warm                                                  | 99.50% faster       |
| Revenue by specialty and month, factor 4             | 1,029.153 ms median warm  | 3.189 ms median warm                                                  | 99.69% faster       |
| Monthly encounters, 3x-label check                   | 4,451.722 ms median warm  | 4.377 ms median warm                                                  | 90.17% faster       |
| Diagnosis-and-procedure combinations, 3x-label check | 20,840.109 ms median warm | 6.258 ms median warm                                                  | 99.97% faster       |
| Readmission rates, 3x-label check                    | 1,701.651 ms median warm  | 2.338 ms median warm                                                  | 99.86% faster       |
| Revenue by specialty and month, 3x-label check       | 3,451.126 ms median warm  | 3.391 ms median warm                                                  | 99.90% faster       |
| Reporting refresh, factor 4                          | Not applicable            | Docker permission failure ended the attempt; no elapsed time recorded | No completed result |
| Reporting refresh, factor 12                         | Not applicable            | Dataset and database not loaded and verified                          | No completed result |

## Caveats

- The factor 4 dataset was successfully loaded into `healthtech_default`, with 554,752 clinical encounters.
- All four reporting-layer queries were measured at factor 4, with one cold run and three warm runs per query.
- The script also completed four measurements against `healthtech_3x`, but that database contained only the original 138,688 encounters. These are not valid factor 12 measurements.
- The original clinical database timings are available for factor 4 and in the `3x`-labelled before file. The labelled 3x database was not verified as factor 12 data.
- The reporting refresh duration has not been recorded as a completed measurement.
- The resource figures are a single observation during an unfinished refresh, not a completed performance measurement.
- Concurrent-user performance has not yet been established.
- The brief requires the clinical database to remain untouched. This must be verified through the test setup and evidence, not assumed from query timings.
- No conclusion can yet be made that the reporting layer is faster than the clinical database or that it meets the performance expectations at factor 12.
