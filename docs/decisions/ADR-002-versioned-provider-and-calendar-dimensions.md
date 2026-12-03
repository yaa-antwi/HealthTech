# ADR-002: Keep provider attributes in a versioned wide table and use one calendar table

- **Status:** Accepted
- **Date:** 2026-12-03
- **Decision owner:** Data Engineering Consultant

## Context

The reporting layer must balance easier reporting against the risks of copying descriptive data.

The source contains:

- 12 specialties, 33 departments across 3 hospitals and 318 providers.
- Department and specialty names can look alike, but represent different concepts.
- Hospital names repeat across department records.
- Q1, Q3 and Q4 group by encounter-level specialty. Q1 also groups by month.
- Provider and encounter specialty disagree in 1,397 of 138,448 visits (1.0%).
- Department attribution has 3,649 disagreements, and 57,434 of 138,688 encounters have no recorded department.
- Provider records contain current department, not reliable historical assignments.
- Patient details and diagnosis/procedure descriptions are not needed for the four current questions.
- Data grows by approximately 20% annually.

## Decision

I will create a wide, versioned provider table containing provider, specialty, department and hospital attributes. It will have one row per provider per recorded period, following the history and confidence rules in ADR-005.

Provider specialty will remain separate from encounter specialty. Q1, Q3 and Q4 will use the specialty recorded on the encounter. Department and hospital attribution through the provider table will retain the recorded, inferred or unknown status defined in ADR-005. Encounter department remains separate evidence.

I will use one calendar table with one row per day. Admission dates and billing dates will use it in separate date roles, preserving their different meanings.

Patient details and diagnosis/procedure descriptions will remain in separate tables because the current questions do not require them on the encounter table.

Reporting tables will be rebuilt transactionally. Provider-history records captured under ADR-005 must be retained as rebuild inputs, not recreated from the source's current-only department values.

## Alternatives considered

### Alternative A: fully normalised reporting layer

- **How it would work:** Keep provider, specialty, department and hospital in separate tables.
- **Why it is attractive:** Avoids duplicated descriptive values.
- **Why rejected:** Provider-based reports require several joins. The wide provider table simplifies these queries while keeping encounter-level specialty separate.

### Alternative B: copy all descriptive information onto every encounter

- **How it would work:** Add provider, department, hospital and patient details to each encounter row.
- **Why it is attractive:** Reduces reporting joins.
- **Why rejected:** Repeats values, increases maintenance as data grows, mixes provider and encounter attributes, and copies patient details not needed by the four questions.

### Alternative C: update only changed source rows

- **How it would work:** Identify and refresh only source records that have changed.
- **Why it is attractive:** Reduces refresh work as the dataset grows.
- **Why rejected:** The source has no reliable creation or modification timestamps. Event dates cannot safely identify descriptive changes. The current design uses full rebuilds while preserving provider history separately.

## Consequences

- **What this buys:** Easier provider, department and hospital reporting; historical provider versions; consistent calendar definitions; and preserved encounter-level specialty attribution.
- **What this costs:** Duplicated descriptive values, additional provider-history rows, date-based lookups and longer full rebuilds as data grows. Inferred and unknown history must remain clearly labelled. Performance will be measured at factor 4 and factor 12 against the original source and the source with indexes only.
- **What it costs the client if I am wrong:** Incorrect provider history could misattribute encounters to departments or hospitals. Using provider specialty instead of encounter specialty could change reported specialty distributions. Copy drift could also produce outdated values. Transactional rebuilds and ADR-004 refresh controls reduce these risks.
- **What would make me revisit this:** A full rebuild becomes too slow at scale; a fifth question regularly needs patient attributes; indexes-only testing meets the latency target; or the clinical owner confirms a different authoritative source for specialty or department attribution.

## What this survives

- New provider-based reports by hospital, department or provider specialty.
- New calendar groupings using the shared date dimension.
- Patient age-band or sex analysis through an additional patient-table join.
- Comparisons between provider and encounter specialty.
- Department changes observed in later refreshes, provided captured history is retained.

It does not establish historical department assignments where the source and available evidence provide no reliable information.