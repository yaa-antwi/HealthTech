# ADR-004: Pre-compute reporting data and serialize full refreshes transactionally

**Status:** Accepted  
**Date:** 2026-12-03

## Context

The clinical source contains approximately 500,000 encounters over two years and is expected to grow by 20% annually.

Analytical queries against the clinical source can take more than an hour and risk affecting access to the bedside system. The reporting layer must therefore protect the clinical source from analytical workloads.

The source has no reliable creation or modification timestamps. Event dates do not indicate when records were changed. New encounters can also change earlier readmission classifications.

Concurrent refreshes could interfere with one another if they run at the same time.

## Decision

Use one PostgreSQL database, `healthtech`, with two schemas:

- `clinical`: the protected source data.
- `reporting`: the analytical reporting structures.

The clinical schema must never be modified by reporting operations.

Reporting data will be pre-computed rather than queried directly from the clinical source for every report.

The intended refresh design is a full rebuild because the source does not provide reliable change timestamps. Refreshes must be serialised using a control row locked with `SELECT ... FOR UPDATE`.

The intended process is:

1. Start a transaction and acquire the refresh lock.
2. Check the previous refresh outcome.
3. Perform the full reporting rebuild.
4. Record success in the same transaction as the reporting changes.
5. Commit the reporting changes and success record together.

If the rebuild fails, roll back the reporting changes and record the failure separately after rollback.

Readmission reporting uses the next encounter for the same patient, beginning 1–30 calendar days after the previous encounter's discharge. Same-day returns are excluded. The source cannot distinguish planned from unplanned returns, so reports must not label all qualifying returns as unplanned.

Readmission classifications must be recalculated across the relevant history because later encounters can change earlier classifications.

The refresh-control and refresh-run tables are implemented as metadata structures. The transactional refresh process remains to be built.

## Alternatives considered

### Alternative A: Incremental refresh using timestamps

**How it would work:** Process only source records created or changed since the previous refresh.

**Why attractive:** Could reduce refresh time.

**Why rejected:** The source has no reliable modification timestamps. Event dates cannot safely identify changed records.

### Alternative B: Allow refreshes to run concurrently

**How it would work:** Permit multiple refresh requests to rebuild reporting data independently.

**Why attractive:** Avoids waiting for another refresh to finish.

**Why rejected:** Concurrent rebuilds could conflict or leave inconsistent reporting results.

### Alternative C: Query the clinical source on demand

**How it would work:** Run analytical queries directly against the source whenever reports are requested.

**Why attractive:** Avoids maintaining pre-computed reporting data.

**Why rejected:** Reintroduces the workload and availability risk the reporting layer is intended to prevent.

## Consequences

### What this buys

- Analytical reporting is separated from the protected clinical schema.
- Refreshes cannot overwrite one another when the planned locking process is implemented.
- Reporting changes and successful completion records are committed together.
- Failed rebuilds can roll back without replacing the last committed reporting data.
- Readmission classifications can account for later encounters.

### What this costs

- Full rebuilds can take longer as data grows.
- Refreshes must wait when another refresh holds the lock.
- Historical readmission classifications need recalculation.
- The refresh process requires transactional and failure-handling logic.

### What it costs the client if I am wrong

An incorrect refresh design could expose inconsistent reports or replace valid reporting data with an incomplete rebuild. An incorrect readmission definition could misrepresent return visits.

### What would make me revisit this

Refresh performance becoming unacceptable, reliable source change tracking becoming available, or the clinical owner changing the readmission definition.

## What this survives

The design supports full reporting rebuilds, serialised refreshes and recalculation of historical readmission classifications.

It does not support incremental refreshes without reliable change tracking. It also cannot distinguish planned from unplanned returns using the available source data.
