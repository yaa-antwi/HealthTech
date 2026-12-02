# Architecture Decision Records

## ADR-01: Encounter-level fact grain

### Status

Accepted — 2026-12-02

### Decision

The central encounter fact table will have one row per encounter:

> One row means exactly one clinical encounter for exactly one patient at exactly one admission date.

The fact retains the encounter's natural identifying key and links to patient, provider, specialty, department, visit type and date dimensions. Diagnosis, procedure and billing measures remain outside this row until their own grains are resolved.

### Current questions

This grain supports:

- Q1: count encounters and distinct patients by admission month, specialty and visit type.
- Q2: aggregate diagnosis-procedure combinations through encounter-linked detail.
- Q3: order encounters by patient and admission date, then inspect discharge and next encounter.
- Q4: attach billing rows at their own grain and aggregate revenue separately.

### Future flexibility

Fine-grained encounter detail can be rolled up, but coarse fact rows cannot recover:

- Patient sequence across encounters.
- The encounter that immediately followed a discharge.
- Readmission windows other than 30 days.
- Time between procedures or diagnoses and later encounters.
- Encounter-level event counts for future cohorts.

Example changed question:

> "How many patients discharged to home returned with an emergency encounter within seven days?"

The encounter fact can answer this by preserving patient, discharge disposition, encounter date and visit type.

Example new question:

> "How many oncology encounters included a diagnosis but no procedure within 14 days?"

It can answer this only if diagnosis and procedure detail remains encounter-linked.

### Alternatives

1. **Monthly specialty summary**
   - Smaller and faster.
   - Loses patient sequence and encounter-level detail.
   - Cannot answer 30-day readmission without retaining patient identity and source events.

2. **Patient-month fact**
   - Can support monthly patient activity.
   - Loses exact encounter ordering and duplicates when a patient has multiple events in one month.
   - The month is not a stable clinical event grain.

3. **One fact row per diagnosis and procedure combination**
   - Would invent combinations.
   - Would multiply encounter and revenue totals.
   - Is the wrong grain for all four reports.

### Consequences

- The table can grow to roughly one row per encounter.
- Diagnosis and procedure details need separate fact or bridge structures.
- Billing remains separate until its row grain is investigated.
- Reporting queries are more detailed than reading only one pre-aggregated fact.

### Risks

- Duplicate source encounter rows must be resolved before loading.
- Orphan patient/provider references need explicit handling.
- Encounter-level billing joins must not multiply charged or paid amounts.
- Reconciliation must prove that encounter counts are not inflated by diagnosis or procedure joins.