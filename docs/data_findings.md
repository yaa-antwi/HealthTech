# Data findings: HealthTech Analytics

## Summary

The clinical database declares no foreign-key links between its tables, and it contains repeated, missing and inconsistent values. I tested these problems against the four reporting questions using the original 138,688-encounter sample.

Three findings have the greatest potential to change what Dr Mensah would act on: how a readmission is defined, the missing history of which department a provider worked in, and what "revenue" means. Other findings affect the reporting figures by smaller amounts, but the source data cannot be corrected by the reporting team. The reporting layer therefore needs to handle these conditions when it is refreshed.

I made no changes to the clinical database.

Since the initial audit, the reporting schema and refresh process have been implemented and structurally strengthened. The model includes separate encounter and billing facts, canonical diagnosis and diagnosis-lineage structures, Type 2 provider history, readmission integrity constraints, and billing-specialty attribution controls.

The reporting model has been implemented, but implementation alone does not prove that every source-data issue has been resolved. Data-level validation and performance measurements are being completed against the scaled datasets.

## Reconciliation

**Evidence scope:** The reconciliation and findings below describe the original 138,688-encounter sample and its associated source records. These are baseline source-audit results, not measurements from the scaled benchmark datasets.

| Stage                                          |    Rows |  Delta | Reason                                                                                                      |
| ---------------------------------------------- | ------: | -----: | ----------------------------------------------------------------------------------------------------------- |
| Visits loaded from the sample files            | 138,688 |    n/a | Matches the load counts                                                                                     |
| Q1 busy specialties: visits counted            | 138,688 |      0 | Nothing dropped. 240 visits with no matching provider appear as "Unknown specialty"                         |
| Q1 after removing duplicate visits             | 138,427 |   -261 | Exact copies of other visits (F-08)                                                                         |
| Q3 readmissions: discharges counted            | 138,123 |   -565 | Visits with no discharge date cannot count as discharges (F-01)                                             |
| Q3 returned within 30 days                     |  33,463 |    n/a | 24.2% of discharges, under the brief's rule                                                                 |
| Q4 revenue: bills loaded                       | 136,612 |    n/a | Charged 265,274,207.01, paid 183,612,932.65                                                                 |
| Q4 after leaving out bills with no visit       | 136,301 |   -311 | Charged 636,177.56 less, paid unchanged (F-04)                                                              |
| Q4 after also removing duplicate bills         | 135,882 |   -419 | Charged 263,767,914.62, paid 183,016,148.43. In total 730 bills and 1,506,292.39 charged are removed (F-04) |
| Q2 diagnosis and procedure rows after the join | 237,018 |    n/a | One row for every diagnosis and procedure pair inside a visit                                               |
| Q2 distinct visit and code pairs               | 235,126 | -1,892 | Duplicate diagnosis rows (F-05)                                                                             |

## Findings, ranked by risk

### F-01: The readmission rule has holes - Severity: High

- **What it is:** The brief's rule counts any new visit within 30 days of a discharge. That also counts patients who died, planned returns, and visits that overlap the earlier stay.
- **How I detected it:** Audit script 06 (time), the Q3 query (version 2), test 8C in `fault_effect.sql` and test 11A in `ranking_evidence.sql`.
- **Scale:** 33,463 of 138,123 discharges (24.2%) are followed by a visit within 30 days. After a discharge that ended in death, 744 of 2,679 (27.8%) have a later visit. After a planned readmission, 1,636 of 4,932 (33.2%) do. 1,438 visits start before the earlier visit's discharge. 565 visits have no discharge date, and 180 have a discharge date before the admission date.
- **Effect on the client's number:** Oncology shows the highest rate, 27.1%. Leaving out discharges that ended in death or a planned readmission, it falls to 23.8%, in line with the other specialties (23.2% to 25.2%). Duplicate visits and open visits move any rate by 0.1 point at most.
- **What I did about it:** The reporting model now stores the next encounter identifier, days to the next encounter and a 30-day readmission flag in `fact_encounter`. Integrity constraints also enforce the next-encounter relationship and require the linked encounter to belong to the same patient. This supports the brief's 30-day rule and allows the result to be examined further. It does not make the clinical decision about whether deaths or planned returns should count.
- **Residual risk:** Which returns count as a readmission is a policy choice for Dr Mensah's team. The schema says an empty discharge date means the visit was never closed. 253 of the 565 are in the last month of the data and are probably current stays. The other 312 cannot be explained from the data. Who decides: Dr Mensah's clinical informatics team.

### F-02: Which department a provider worked in at the time is not kept - Severity: High

- **What it is:** The source stores one current department for each provider. The department column on visits was added in a system upgrade partway through, so it is empty before that. The brief requires past reports to show where a provider was at the time.
- **How I detected it:** Audit scripts 02, 04 and 07, and tests 9A to 9E in `department_recoverability.sql`.
- **Scale:** 57,434 of 138,688 visits (41.4%) have no department, all between Sep 2024 and Jun 2025. 29 of 318 providers appear in two departments. 27 of them flip between the two 3 to 43 times.
- **Effect on the client's number:** None on the four answers today, because they group by specialty. The effect is on any past report by department.
- **What I did about it:** Implemented Type 2 provider history in `dim_provider`, using a provider-version surrogate key and validity dates. When a provider's specialty or department changes, the previous version is closed and a new version is inserted. The model also records whether department evidence is recorded, inferred or unknown. This maintains provider history going forward. It does not recover missing historical facts from the source.
- **Residual risk:** In a test that hid Jul 2025 to Apr 2026 and used the 4 months after it as evidence:
  - 52,035 of the empty visits (90.6%) belong to 289 providers who stayed in one department. Carrying their earliest known department back was right for all 52,376 hidden visits of such providers.
  - 5,307 (9.2%) belong to 29 providers who moved. Carrying back was right for 3,224 of 5,253 hidden visits (61.4%). The provider's current department was right for 1,737 (33.1%).
  - 92 (0.2%) belong to 85 providers missing from the provider list. They are lost.
  - Hire dates do not help, because all 318 providers were hired before Sep 2024. Nothing before Sep 2024 exists in the extract.
  - The test cannot see a move before Jul 2025 by a provider who has stayed put since. So "right for all" means no contradiction found, not proven.
  - Confidence: high for the 90.6%, on that condition. Low for the 9.2%. None for the 0.2%. Who decides: Dr Mensah's team, who can confirm provider moves from staff records.

### F-03: Nobody has said what "revenue" means - Severity: High

- **What it is:** Each bill has a charged amount and a paid amount, but the paid amount does not follow the payment status.
- **How I detected it:** Tests 10C and 8D, test 11B, and the Q4 query.
- **Scale:** 265.27M charged and 183.61M paid, a gap of 81.66M (30.8%). Paid is 68.6% to 69.5% of charged in every status, including written off. 9,056 bills marked paid show zero paid. 577 bills show more paid than charged.
- **Effect on the client's number:** Q4's total is either 265.27M or 183.61M. The order of specialties is the same either way, except that ranks 4 and 5 swap.
- **What I did about it:** Implemented a separate `fact_billing` table that retains charged and paid amounts as separate measures. The reporting model does not treat the two measures as interchangeable. The business definition of revenue remains unresolved. The reporting layer can show charged amounts alongside recorded payments, but it cannot decide which measure Finance considers revenue.
- **Residual risk:** Charged includes bills that were written off, so it can look higher than what the hospital earns. Who decides: Finance, with Dr Mensah.

### F-04: Bills with no visit, and duplicate bills - Severity: Medium

- **What it is:** 311 bills point to a visit that does not exist. 420 bills are exact copies of another bill.
- **How I detected it:** Audit scripts 01 and 04, and test 8D.
- **Scale:** The 311 bills carry 636,177.56 charged and nothing paid (0.24% of charges). The 420 copies carry 872,820.60 charged and 596,784.22 paid. One bill is in both groups. Together 1,506,292.39 (0.57%) of charges.
- **Effect on the client's number:** Q4's charged total is 0.57% too high if both are left in.
- **What I did about it:** Implemented a separate billing fact and a composite foreign-key relationship requiring the billing encounter and specialty to agree with the linked encounter. This protects the attribution of linked billing records. It does not, by itself, establish that every unmatched or duplicate source bill has been removed. Those cases must be checked against the refresh logic and reconciliation results before claiming they are resolved.
- **Residual risk:** All 419 visits that have two bills match the duplicate rule, so none look like genuine second bills. That cannot be proven. Who decides: the billing team.

### F-05: Diagnosis codes in two spellings, and duplicate diagnoses - Severity: Medium

- **What it is:** The same code appears with and without the dot, for example `C50.911` and `C50911`. The schema notes say the codes were typed by hand in more than one system. 2,100 diagnosis rows are extra copies.
- **How I detected it:** The Q2 output, tests 8E and 8F, and test 11E. Test 8F only checked spaces and capital letters, so it did not catch this.
- **Scale:** 37 codes as stored are really 20. 15,114 of 255,612 diagnosis rows (5.9%) lack the dot. The pair list has 555 groups and should have 300.
- **Effect on the client's number:** Q2's top pair, breast cancer with chemotherapy, is 1,568 as stored and 1,619 after cleaning. The joined rows overstate the real pairs by 1,892.
- **What I did about it:** Implemented a canonical diagnosis dimension, an encounter-diagnosis bridge and a diagnosis-lineage table. The lineage structure retains the original source diagnosis identifier and its original code and description while linking it to the canonical diagnosis relationship. This provides a structure for consistent diagnosis reporting and source traceability. The exact normalization and duplicate-handling behaviour must be confirmed from the refresh results before claiming that all spelling variations and duplicate rows have been resolved.
- **Residual risk:** The dot rule is checked only on the 20 codes in the sample. A code in a new format would slip through. Who decides: the clinical coding team.

### F-06: No links are declared between the tables - Severity: Medium

- **What it is:** The clinical source declares primary keys but no foreign keys. Several links are broken.
- **How I detected it:** Audit script 01, and test 11D.
- **Scale:** 0 foreign keys. 95 visits point to no patient. 240 point to no provider. 311 bills point to no visit.
- **Effect on the client's number:** 240 visits (0.17%) show as "Unknown specialty" in Q1, and 239 discharges in Q3.
- **What I did about it:** Implemented primary-key, unique and foreign-key constraints in the reporting schema. These enforce the relationships that the reporting model requires, including links to dimensions, encounter relationships and billing-specialty consistency. The clinical source remains unchanged. Reporting constraints do not repair missing source records, so unmatched source references still require explicit handling during refresh and reconciliation.
- **Residual risk:** New broken links will keep arriving as the data grows, about 20% a year, and we cannot fix the source. Of the 126,377 procedures, 126,169 carry the same provider as their visit. The other 208 belong to visits whose own provider is missing. Who decides: the owner of the clinical system.

### F-07: Specialty copied onto visits - Severity: Low

- **What it is:** The front end writes the specialty onto each visit. It sometimes disagrees with the provider's own record. Department names also sometimes differ from the specialty.
- **How I detected it:** Audit script 04 (including 4I), and tests 8B and 10D.
- **Scale:** 1,397 of 138,448 visits (1.0%) disagree on specialty. 2,681 of 81,254 (3.3%) have a department name that differs from the visit's specialty.
- **Effect on the client's number:** Using the other source changes 732 of 931 report cells, moves 727 visits net, and the biggest change in one cell is 12.
- **What I did about it:** The reporting model uses the specialty recorded on the encounter as the attribution source. Provider specialty is retained separately and can be compared for data-quality investigation. The model does not replace encounter specialty with the provider's current specialty. Billing-specialty integrity controls have also been implemented so a linked billing record must agree with its encounter's specialty.
- **Residual risk:** 617 of the disagreements fall in months with no department, so they cannot be tested using department evidence. The provider record represents current information and may not reflect historical specialty changes. Who decides: Dr Mensah's team.

### F-08: Duplicate visits - Severity: Low

- **What it is:** 261 visits are exact copies of another visit.
- **How I detected it:** Audit script 04, and test 8A.
- **Scale:** 54 emergency, 54 inpatient and 153 outpatient (0.19%). None carry a bill.
- **Effect on the client's number:** Q1's visit counts are 0.19% too high. Q3's rates move by 0.1 point at most.
- **What I did about it:** The reporting model has been implemented with one encounter fact record identified by `encounter_id`. This establishes the reporting grain and prevents multiple fact records with the same encounter identifier. It does not prove that the 261 exact-copy source visits have been identified and removed. That requires confirmation from the refresh logic and reconciliation results.
- **Residual risk:** Two genuine identical visits on the same day cannot be told apart from copies. Who decides: the owner of the clinical system.

### F-09: Dates out of range, and possible duplicate patients - Severity: Low

- **What it is:** Some procedure dates look wrong. Some patients share a name and a date of birth.
- **How I detected it:** Audit scripts 05 and 06.
- **Scale:** 112 procedures are dated after 2026-08-31, the last date in the extract. 159 are dated after the visit's discharge. 240 groups share a name and date of birth but have different patient numbers.
- **Effect on the client's number:** None on the four answers directly. Duplicate patients could overstate distinct patients in Q1 by up to about 0.6% (240 of 40,520).
- **What I did about it:** The reporting model retains patient identifiers and does not merge patients merely because their names and dates of birth match. Date anomalies remain source-data conditions that require validation before they can be treated as corrected.
- **Residual risk:** Shared details do not prove the same person. Who decides: patient registration.

### F-10: Sex spelled ten ways, and hospital name repeated - Severity: Low

- **What it is:** The sex field has 10 spellings. The hospital name is repeated on every department row.
- **How I detected it:** Audit scripts 03 and 04.
- **Scale:** 10 spellings. 33 department rows repeat 3 hospital names.
- **Effect on the client's number:** None. The four questions use neither.
- **What I did about it:** No additional transformation is required for the four reporting questions based on the current scope. Sex should only be standardised if a future report requires it. The repeated hospital names do not affect the current reporting questions.
- **Residual risk:** None identified for the four questions. Who decides: patient registration.

### F-11: The four questions are slow on the clinical schema - Severity: High

- **What it is:** Direct questions against the clinical schema are substantially slower than the pre-computed reporting views for the measured factor 4 workload.
- **How I detected it:** Baseline timings in `sql/benchmarks/before_results/timings_before.csv` and reporting timings in `logs/after_performance_measurements.csv`.
- **Scale:** The factor 4 clinical dataset contains 554,752 encounters. Median before/after timings are: 2,512.667/4.304 ms for Q1, 5,045.324/6.561 ms for Q2, 573.991/2.896 ms for Q3, and 1,029.153/3.189 ms for Q4. Factor 12 CSV data has been prepared and passed 1,664,256 encounter checks, but it was not loaded or refreshed in a verified benchmark database.
- **Effect on the client's number:** No result values changed from this performance improvement. The reporting layer can reduce measured query response time, but the refresh cost is not yet included.
- **What I did about it:** Implemented reporting views and summaries that read pre-computed results. The factor 4 reporting queries were tested once cold and three times warm.
- **Residual risk:** The reporting refresh duration is not recorded, `healthtech_3x` does not represent factor 12, and concurrent-user performance was not measured. Factor 12 evidence remains pending until a verified load and refresh are completed.

## Looked wrong, is not wrong

| Apparent problem                                                      | Why it looks wrong                              | Why it is actually fine                                                                                              |
| --------------------------------------------------------------------- | ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| 5,293 visits cross a month end                                        | They seem to be counted in two months           | Each visit is counted once, in its admission month. Only a question about bed days would care                        |
| 208 procedures have a different provider from their visit             | It looks like several providers share one visit | In all 208 the visit's own provider is missing from the provider list. In the other 126,169 the provider is the same |
| 240 groups share a name and date of birth                             | They look like duplicate patients               | Shared details do not prove the same person                                                                          |
| Department names equal specialty names                                | It looks like the same fact stored twice        | The 3 hospitals name their departments after the 12 specialties                                                      |
| Hospital name repeated on all 33 department rows                      | It looks wasteful                               | Only 3 hospital names exist, and no report uses them                                                                 |
| Bill date equals the visit's start date for all 136,301 billed visits | It looks like a copied field                    | The month is the same under either choice, so Q4 gives the same answer                                               |
| 54,152 visits (39.0%) have no procedure                               | It looks like missing data                      | Every visit with a procedure also has a diagnosis. I have no evidence of a fault                                     |

## Could not verify

| Open question                                                                                                                                                                                                                 | Who can answer it                                  |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------- |
| Which returns count as a readmission (deaths, planned returns)                                                                                                                                                                | Dr Mensah's clinical informatics team              |
| Whether the 565 visits with no discharge date are still in hospital or never closed                                                                                                                                           | The owner of the clinical system                   |
| Whether a provider who looks stable moved department before Jul 2025                                                                                                                                                          | Staff records                                      |
| Which department the 29 providers who moved were in on a given date                                                                                                                                                           | Staff records                                      |
| Which of charged or paid is revenue, and why paid is about 69% in every status                                                                                                                                                | Finance                                            |
| Whether the 419 pairs of bills are errors or genuine second bills                                                                                                                                                             | The billing team                                   |
| Whether the bill date is the real billing date                                                                                                                                                                                | The billing team                                   |
| Why 2,806 visits (2.0%) have no bill                                                                                                                                                                                          | The billing team                                   |
| Whether the common diagnosis and procedure pairs mean anything clinically. Every pair shows 700 to 900 visits except breast cancer with chemotherapy at 1,619. The source records no link between a procedure and a diagnosis | Dr Mensah's clinical informatics team              |
| Whether patients who share a name and date of birth are the same person                                                                                                                                                       | Patient registration                               |
| Whether the sample behaves like the full extract                                                                                                                                                                              | To be assessed using the scaled benchmark datasets |
| How long the four questions take at scaled size                                                                                                                                                                               | Benchmark measurements are in progress             |
| Whether the implemented refresh process resolves the identified unmatched and duplicate source records as intended                                                                                                            | Reporting-layer refresh validation                 |
| Whether the reporting layer delivers sufficient performance improvement at the required data scales                                                                                                                           | Benchmark comparison                               |
