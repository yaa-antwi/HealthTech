# ADR-001: One row of the central table is one encounter

- **Status:** Accepted
- **Date:** 2026-12-02
- **Decision owner:** Data Engineering Consultant

## Context

Dr Mensah's four questions require different information:

- **Q1:** Encounters and distinct patients by visit type, specialty and month.
- **Q2:** Diagnoses and procedures recorded within the same encounter.
- **Q3:** Discharge dates and the same patient's next admission.
- **Q4:** Revenue by specialty and month.

The source declares no foreign keys, records no direct diagnosis-procedure link and contains 138,688 encounters.

The sample shows:

- 135,882 encounters have billing: 135,463 have one row and 419 have two (finding #9).
- 2,806 encounters (2.0%) have neither billing nor diagnosis.
- 84,536 encounters have procedures; 54,152 (39.0%) do not.
- Joining diagnoses and procedures produces 237,018 rows, or 2.8 rows per encounter with a procedure.
- Encounter records contain one provider ID, while procedures also carry their own. These match in 126,169 of 126,377 cases. The other 208 relate to encounters whose provider is missing from the provider list (test 11D).
- Matched billing dates equal admission dates (test 10B).
- Adding distinct patients across report cells overstates monthly totals by 13.0% to 16.5% (test 10A).
- 311 unmatched billing records carry 636,177.56 in charges and 0.00 paid.

## Decision

The central table will have **one row per encounter**: one patient's recorded visit, from admission to discharge.

Diagnoses and procedures will use separate bridge tables (ADR-003). Procedure-level provider information will be preserved. Provider department history will follow ADR-005.

Q2 will count encounters containing both diagnoses and procedures. This represents co-occurrence, not proof that a particular procedure treated a particular diagnosis.

Encounter volume will use admission month; revenue will use billing month. Their meanings remain separate even though matched dates are equal in this sample.

## Alternatives considered

### Alternative A: one row per diagnosis-procedure pair

- **How it would work:** One row for every diagnosis and procedure combination within an encounter.
- **Why it is attractive:** Answers Q2 directly at a detailed grain.
- **Why rejected:** 54,152 encounters have no procedure and would disappear. The 237,018 pair rows would repeat encounter charges 2.8 times on average and repeat readmission measures. The source also records no direct diagnosis-procedure relationship.

### Alternative B: one row per encounter per diagnosis

- **How it would work:** Repeat an encounter for each diagnosis.
- **Why it is attractive:** Preserves individual diagnoses without a separate bridge.
- **Why rejected:** Charges would repeat 1.88 times on average, 2,806 encounters without diagnoses would disappear, and Q2 would still lack procedures.

### Alternative C: one row per billing record

- **How it would work:** Attach encounter details to each billing row.
- **Why it is attractive:** Revenue originates in billing.
- **Why rejected:** Encounters without billing would disappear, 419 duplicate billing rows could count visits twice, and 311 unmatched billing records lack encounter details.

### Alternative D: keep a separate diagnosis-procedure pair table

- **How it would work:** Keep encounter rows and add one row per diagnosis-procedure combination.
- **Why it is attractive:** Q2 can be queried without changing the central table.
- **Why rejected:** It implies a direct clinical relationship the source does not record. Two separate bridges better represent the actual relationships. A co-occurrence summary remains possible under ADR-004.

### Alternative E: one row per specialty per month

- **How it would work:** Store monthly encounter, patient and financial totals.
- **Why it is attractive:** Small and fast, with only 931 report cells (test 8B).
- **Why rejected:** It cannot answer patient-level readmission or diagnosis-procedure questions. Distinct patients cannot be added across summary cells. Summaries can instead be built from the encounter table under ADR-004.

## Consequences

- **What this buys:**
  - Q1, Q3 and Q4 use one consistent encounter-grain table.
  - Charges and payments can be summed correctly after matching billing, handling duplicates and rolling billing up once per encounter.
  - Storing the next encounter's admission date allows different readmission windows, such as 7, 14 or 30 days.
  - Encounter volume uses admission month; revenue uses billing month.
  - Procedure-level provider information is retained.

- **What this costs:**
  - Q2 needs two bridges and must count distinct encounters, not joined rows.
  - Distinct patients must be calculated at each reporting grain, never added across cells.
  - Loading must handle 261 duplicate encounters (#8), 419 duplicate billing rows (#9) and 565 missing discharge dates (#6). Missing discharges cannot count as completed discharges for Q3.
  - The 311 unmatched billing records and their 636,177.56 in charges must be excluded from encounter revenue and separately reconciled.
  - New encounters can change earlier readmission classifications, so refreshes must recalculate next encounters across the available patient history.

- **What it costs the client if I am wrong:**
  - Direct diagnosis-procedure relationships and payment-event history cannot be reported because the source does not contain them.
  - The encounter-level provider does not represent every provider involved in a stay. Procedure providers are retained, but a complete provider history is unavailable.
  - Bed days by month cannot be calculated accurately from admission-month assignment. 5,293 encounters (3.8%) cross month-end (test 6F).

- **What would make me revisit this:**
  - Scaled tests show Q1, Q3 or Q4 missing the latency target. First consider pre-computed summaries under ADR-004.
  - The source begins recording multiple encounter providers, direct diagnosis-procedure links or genuine separate billing events.
  - Bed-day or length-of-stay reporting becomes a regular requirement.

## What this survives

- New reporting slices by hospital, department, payer or day.
- Different readmission windows, provided next-encounter information is refreshed.
- New rates using readmission and discharge counts.
- Bed days by month through an additional encounter-month table, without changing the central grain.

It does not support direct diagnosis-procedure relationships, a complete record of providers involved in a stay, or payment-event history without additional source data.