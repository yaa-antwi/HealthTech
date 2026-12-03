# ADR-004: Pre-compute reporting data and serialize full refreshes transactionally

- **Status:** Accepted
- **Date:** 2026-12-03
- **Decision owner:** Data Engineering Consultant

## Context

The HealthTech reporting database must answer four recurring analytical questions without placing reporting workloads on the clinical source database.

Running complex analytical queries directly against the source data each time a report is requested would repeat expensive calculations. The reporting layer should therefore store prepared reporting data that can be queried efficiently.

The reporting data must also be refreshed when new source data is available. Two refresh requests could arrive at the same time. If both run concurrently, they could interfere with each other or leave the reporting database in an inconsistent state.

The source schema does not contain reliable record-creation or record-modification timestamps. Dates such as `admission_date`, `discharge_date`, `diagnosed_at`, `performed_at` and `billed_at` describe clinical or business events, not when records were added or changed. A dependable source-change watermark therefore cannot be established from the supplied schema.

The readmission reporting calculation also depends on encounters that occurred after an earlier encounter. A later encounter can change the earlier encounter's classification. Refreshing only newly added encounters would therefore risk leaving previous results incorrect.

## Decision

Pre-compute and store the reporting data in the separate reporting database.

Use a full rebuild from the available clinical source data whenever a refresh is requested. Do not use a source timestamp watermark or assume that the available event dates indicate when source records were changed.

Serialize refresh requests using a control row in the reporting database and PostgreSQL row locking with `SELECT ... FOR UPDATE`.

The refresh process will:

1. Begin a transaction and obtain the refresh-control row lock.
2. Wait if another refresh currently holds that lock.
3. After obtaining the lock, check the previous refresh outcome.
4. Run its own full rebuild if this refresh request still needs to be processed. A previous successful refresh does not, by itself, prove that this independent request can be skipped because the source has no reliable change watermark.
5. Replace the reporting data within the transaction.
6. Record successful completion in the same transaction as the reporting-data changes.
7. Commit the reporting-data changes and success record together.

If the refresh fails before commit, roll back the transaction. This prevents partially rebuilt reporting data from replacing the last successfully committed reporting version.

Failure details must be recorded separately after the failed transaction has rolled back. A failure record written only inside the failed transaction would also be rolled back.

For readmission reporting, recalculate classifications across the complete available encounter history during each full rebuild. The agreed reporting definition is whether the patient's next encounter begins 1–30 calendar days after the previous encounter's discharge date. Same-day returns are excluded. The source data does not identify whether a return was planned or unplanned, so the report must not describe every qualifying return as an unplanned clinical readmission.

A future incremental-refresh design must include a reliable way to detect source changes and revisit earlier encounters whose readmission classifications may have been affected by later encounters.

## Alternatives considered

### Alternative A: Incremental refresh using source timestamps

- **How it would work:** Identify records added or changed since the previous refresh using source creation or modification timestamps. Process only those records and the reporting results affected by them.
- **Why it is attractive:** It could reduce the amount of data processed during each refresh as the dataset grows.
- **Why rejected:** The supplied clinical schema has no reliable record-creation or record-modification timestamps. The available clinical event dates cannot safely identify when a record was inserted or changed. Adding tracking columns or triggers would also violate the requirement not to modify the clinical source database.

### Alternative B: Run refreshes without database-enforced serialization

- **How it would work:** Allow scheduled jobs or analysts to run refreshes independently, relying on instructions to prevent overlapping execution.
- **Why it is attractive:** It requires less database coordination and is simpler to implement initially.
- **Why rejected:** Instructions alone cannot prevent two refresh requests from running concurrently. Concurrent rebuilds could interfere with reporting data and produce inconsistent results. A database row lock provides an enforceable control.

### Alternative C: Calculate reports directly from source data when requested

- **How it would work:** Run the analytical queries against the clinical source tables whenever a report is requested, without storing prepared reporting results.
- **Why it is attractive:** It avoids maintaining a separate set of prepared reporting data and a refresh process.
- **Why rejected:** It repeats expensive calculations and places reporting workloads on the clinical database. This does not address the original performance and workload problem that led to the separate reporting-layer requirement.

## Consequences

- **What this buys:** Reporting queries use prepared data rather than repeatedly calculating results from the clinical source. Full rebuilds avoid dependence on unavailable source-change timestamps. Row locking prevents two refresh transactions from rebuilding the reporting data concurrently. Transactional replacement protects the last successfully committed reporting version if a rebuild fails. Recalculating the complete encounter history keeps readmission classifications consistent with the available data.

- **What this costs:** Each refresh processes the available source history rather than only changed records. Refresh duration and resource usage may increase as the dataset grows. Refresh requests must wait when another refresh holds the control-row lock. The implementation must also record failures separately from the transaction that performs the rebuild.

- **What it costs the client if I am wrong:** If the full rebuild is too slow or resource-intensive, reporting data may become outdated while refreshes run. If refresh serialization or transactional replacement is implemented incorrectly, users could experience inconsistent reporting results or lose access to the last successful reporting version. If the readmission definition does not reflect the client's intended clinical measure, the resulting reports could misrepresent return visits.

- **What would make me revisit this:** Revisit the full-rebuild approach if measured refresh duration or resource consumption becomes unacceptable as data volume grows. Revisit incremental refresh if a reliable source-change capture mechanism becomes available without modifying the protected clinical database. Revisit the readmission definition if the clinical data owner provides an agreed definition that distinguishes planned and unplanned returns or specifies a different measurement rule.

## What this survives

This design supports the current supplied HealthTech dataset and the expected need to rebuild reporting data as the source dataset grows. It handles two refresh requests arriving concurrently by making the second request wait for the first transaction to finish. It protects the previous committed reporting data when a refresh transaction fails before commit.

It does not provide incremental refresh, guarantee that refreshes will remain fast as the dataset grows, or distinguish planned from unplanned readmissions. Those requirements would need further evidence and a new design decision.