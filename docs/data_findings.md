# HealthTech source database diagnosis

## Scope and measurement

- Scale: 138,688 encounters, loaded into the untouched `clinical` schema.
- Database: PostgreSQL 16.15, 1 CPU, 1 GB RAM, `shared_buffers=128MB`.
- Baseline method: container restarted before one cold run; five warm runs; median of warm runs reported.
- Results below are sample evidence only. They are not presented as 500,000-encounter or 3× results.

| Question | Cold run | Median of 5 warm runs |
|---|---:|---:|
| Q1 specialty workload | 351.836 ms | 268.553 ms |
| Q2 diagnosis-procedure combinations | 1021.443 ms | 866.030 ms |
| Q3 30-day readmissions | 216.386 ms | 163.070 ms |
| Q4 revenue by specialty/month | 198.618 ms | 145.198 ms |

## Ranked findings

### 1. Missing relationships are not enforced

**Evidence:** The source declares no foreign keys. 240 encounters reference missing providers, 95 reference missing patients, 311 billing rows reference missing encounters, and all 311 billing orphan rows charge 636,177.56 and pay 0.00.

**Impact:** Joins can silently lose encounters or produce revenue with no valid clinical source. Because 240 providers and 95 patients are already missing in the extracted relationships, reporting cannot assume referential integrity.

**Risk:** Critical for correctness and revenue. It affects multiple reports.

### 2. Revenue is vulnerable to duplicate billing

**Evidence:** 420 duplicate billing groups contain 420 extra rows and 872,820.60 in extra charges. As-is billed totals are 265,274,207.01 charged and 183,612,932.65 paid. Removing duplicate and orphan billing rows leaves 263,767,914.62 charged and 183,016,148.43 paid.

**Impact:** A billing fact or join that counts each row verbatim overstates revenue. One billing row may also represent a different grain from one encounter.

**Risk:** Critical because leadership revenue decisions depend on the total.

### 3. The readmission sequence was calculated incorrectly in the original Q3 and audit

**Evidence:** Both the original Q3 and audit 6E applied `LEAD()` after filtering to discharged encounters. The sequence is now rebuilt across all encounters first, then discharged encounters are filtered only for the result.

**Impact:** The corrected method is the only method that observes a patient's actual next encounter. At the sample scale it identifies 33,463 qualifying returns among 138,123 discharges, compared with the previously saved 33,352 result.

**Risk:** High. A readmission is a sequence across encounter types, not only across discharge records.

### 4. Duplicate encounter and diagnosis copies can distort counts

**Evidence:** 261 duplicate encounter groups contain 261 extra rows. Deduplicated encounter counts remove 54 emergency, 54 inpatient, and 153 outpatient copies. There are 2,100 duplicate diagnosis groups with 2,100 extra rows.

**Impact:** `COUNT(*)` can overstate activity and diagnosis combinations can become false repeats.

**Risk:** High for encounter volume and diagnosis-procedure combinations.

### 5. The source has no historical provider department

**Evidence:** Provider department is only populated on encounter rows from 2025-07-01, covering 10 of 24 months. Before that, 57,434 encounters have no department. The 318-provider comparison test says every provider's current department matches its latest encounter department, but this proves only current agreement, not historical accuracy.

**Impact:** A provider's department at encounter time can be inferred only from encounter department evidence. Earlier departments are not recoverable from the extract. Current provider department is not a safe historical substitute.

**Confidence:** Partially recoverable for 2025-07-01 onward; low confidence about exact move dates before tracking began. `WHERE tracking begins` is the limiting evidence.

**Risk:** High for compliance and historical reporting.

### 6. Encounter specialty has two competing sources

**Evidence:** The encounter stores a denormalised `specialty_id`, while the provider record has a specialty. In the audit, 1,397 encounters disagree with the provider's current specialty. The denormalised visit and provider department agree in 758 of 780 disagreements with both fields available.

**Impact:** Q1 totals and readmission attribution can change depending on whether specialty is taken from the encounter or provider.

**Risk:** High. The source of truth must be declared before building the reporting layer.

### 7. Distinct-patient reporting cannot be summed across report rows

**Evidence:** In each month, the sum of `(month, specialty, visit_type)` distinct-patient counts exceeds the month's true distinct-patient count by roughly 13% to 16.5%. A patient can appear in several specialties or visit types.

**Impact:** Cross-group totals must query encounter-patient detail or store a supported aggregated grain. Summing report rows is wrong.

**Risk:** High for workload reporting.

### 8. ICD-10 storage needs normalization

**Evidence:** 37 stored diagnosis codes, 15,114 diagnosis rows missing the dot, and 20 codes after applying a dot after the third character.

**Impact:** Code spellings and missing separators split one clinical concept across multiple report groups.

**Risk:** Medium-high for diagnosis and combination reporting.

### 9. Time defects can misclassify encounters

**Evidence:** 565 encounters have no discharge date. There are 180 discharges before admission (37 emergency, 41 inpatient, 102 outpatient), 112 procedures after the extract end, 159 procedures after discharge, and 1,125+ next-admission anomalies in at least some disposition categories.

**Impact:** Open encounters, impossible dates, and after-discharge procedures require explicit inclusion or exclusion rules.

**Risk:** Medium-high for workload and readmission correctness.

### 10. Billing and encounter month coincide in this extract

**Evidence:** Every billing row with an encounter is billed in the encounter admission month: 0 of 136,301 differ. This is useful evidence for the sample, not proof of a future rule.

**Impact:** The reporting layer can initially use encounter admission month for reconciliation, but billing refresh logic should preserve `billed_at` and retain both interpretations.

**Risk:** Medium, because future business rules may change.

### 11. Apparent free-text and patient duplication findings that are not yet proven

**Evidence:** Sex contains several spellings, but there are no clinical diagnosis-code duplicates with conflicting descriptions. 240 groups share name and date of birth under different patient IDs. These IDs may represent genuine duplicates or legitimate individuals sharing identity attributes.

**Impact:** Do not merge patients or sexes without stronger evidence such as matching IDs, encounter overlap, or external identity matching.

**Risk:** Medium until independently verified.

## Readmission limitation

The corrected sample definition is: **an encounter with a discharge date, followed by the patient's next encounter whose admission falls 0–30 days after that discharge.**

Open holes remain:

- 565 encounters have no discharge date and cannot enter the denominator.
- 180 discharge dates precede admission.
- Next admission can occur before discharge in 1,438 discharges across the disposition audit.
- Death and planned readmission dispositions are legitimate discharges but may not represent avoidable readmissions.
- The extract cannot distinguish readmissions across the health network from external encounters.

## 3× scale status

The supplied bundle and workspace do not contain `scale_up.py`, a 3× data generator, or the brief-mentioned shared measurement template. Therefore the default-scale measurements above are complete, while 3× timings and scaled source results cannot be produced honestly yet. They should not be inferred from sample timings or presented as measured evidence.