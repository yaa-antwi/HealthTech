# ADR-003: Link encounters to diagnoses and procedures using two bridge tables

- **Status:** Accepted
- **Date:** 2026-12-03
- **Decision owner:** Data Engineering Consultant

## Context

Q2 asks which conditions and treatments occur together. Encounters can have multiple diagnoses and procedures, so neither belongs in a single encounter column.

The sample shows:

- An average of 1.88 diagnoses (maximum 6) and 1.49 procedures (maximum 3) per encounter.
- 135,882 encounters have diagnoses; 84,536 have procedures. Every encounter with a procedure also has a diagnosis.
- Joining both lists produces 237,018 rows for 84,536 encounters, or 2.8 rows per encounter. Distinct encounter and code combinations produce 235,126 rows.
- 2,100 diagnosis rows are extra copies. Also, 37 stored code values represent 20 actual codes because of different spellings.
- 134,367 encounters have one primary diagnosis, 1,513 have two and 2 have three.
- Chapter 8.1 shows how joining a 400 cedi order to three tags can incorrectly multiply its total to 1,200.

The source links diagnoses and procedures only through the encounter. It does not record which diagnosis a procedure treated.

## Decision

I will create two separate bridge tables:

1. **Diagnosis bridge:** one row per encounter per canonical diagnosis code. Codes will be normalised using explicit, auditable rules. Original values will be retained for traceability, and duplicate handling will follow the audit rules.
2. **Procedure bridge:** one row per source procedure record, identified by `procedure_id`. Repeated CPT codes will not be collapsed because they may represent separate procedures.

Q2 will count distinct encounters with at least one diagnosis and one procedure, labelled **"encounters with both"**. This measures co-occurrence, not a direct clinical relationship.

The primary-diagnosis flag will be retained. Multiple primary flags will be reported as a source-quality issue, not resolved by arbitrarily choosing one.

Billing will never be summed through either bridge. No financial allocation by diagnosis will be reported without an approved allocation method.

Encounters without diagnoses or procedures remain in the central encounter table (ADR-001), even when they have no corresponding bridge rows.

## Alternatives considered

### Alternative A: one table of diagnosis-procedure pairs

- **How it would work:** Create a row for every diagnosis and procedure combination within an encounter.
- **Why it is attractive:** Q2 could be answered by counting rows.
- **Why rejected:** The source does not record direct diagnosis-procedure relationships. This would invent clinical links and multiply encounter rows.

### Alternative B: keep only the primary diagnosis

- **How it would work:** Store one diagnosis on each encounter.
- **Why it is attractive:** Avoids a bridge table.
- **Why rejected:** Encounters average 1.88 diagnoses, so information would be lost and Q2 could not be answered fully.

### Alternative C: distribute charges across bridge rows

- **How it would work:** Assign each row a fraction of the encounter's financial amount.
- **Why it is attractive:** Financial totals could be allocated across diagnoses.
- **Why rejected:** No approved allocation method exists. The resulting figures would rely on an unsupported business assumption.

### Alternative D: make the central table one row per diagnosis

- **How it would work:** Repeat encounters for each diagnosis.
- **Why it is attractive:** Avoids a separate diagnosis bridge.
- **Why rejected:** Charges would be multiplied by the number of diagnoses, and 2,806 encounters without diagnoses would disappear from the central table.

## Consequences

- **What this buys:** Correct encounter-level reporting, complete diagnosis and procedure records, retained primary flags and a clear Q2 definition. Procedure-level provider information is also preserved.
- **What this costs:** Joining both bridges multiplies rows, so Q2 must count distinct encounters and financial measures must not be summed through the joins. The 54,152 encounters without procedures (39.0%) are excluded from Q2's procedure-based denominator. Diagnosis cleaning and duplicate handling require auditable rules. Pre-computation may be needed for performance (ADR-004).
- **What it costs the client if I am wrong:** Readers could mistake co-occurrence for proof that a procedure treated a diagnosis. Incorrect code cleaning could also combine different diagnoses or remove genuine records. Original values and cleaning rules must remain reviewable.
- **What would make me revisit this:** The source records direct diagnosis-procedure links, diagnosis history changes, scaled performance misses its target, or the clinical owner approves a financial allocation method.

## What this survives

- Queries for diagnosis combinations, procedure combinations, primary diagnoses and trends by specialty or month.
- A future approved financial allocation measure.
- It does not establish which diagnosis a procedure treated or support financial allocation without an approved method.