# Memo to Dr Efua

**From:** Data Engineering Consultant  
**Date:** 4 December 2026  
**Subject:** HealthTech Reporting Project

## What I found

The hospital records contain 138,688 encounters. However, some problems could lead to incorrect figures in management reports.

- 95 encounters have no patient recorded, and 240 have no provider recorded.
- 311 billing records cannot be linked to an encounter.
- 261 encounters and 420 billing records are exact duplicates. Counting them without checking could increase the reported totals.
- Information about providers' departments is missing for 41.4% of encounters. This makes it difficult to establish which department a provider belonged to in the past.
- Two different departments, IDs 208 and 220, are both named Oncology. They must remain separate so their figures are not wrongly combined.
- The records show 265.27 million in charges and 183.61 million in payments. These are different amounts and should be reported separately until Finance confirms how the difference should be explained.

These problems matter because they can affect the number of encounters reported, the departments receiving credit for activity, the number of patients returning to hospital and the financial figures.

## What I built

I created a separate area for management reporting. The original clinical records have been left untouched.

| What you asked for                                                          | Status                                                | Evidence                                                                                   |
| --------------------------------------------------------------------------- | ----------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| Monthly encounter numbers and distinct patients by specialty and visit type | Reporting tables created; figures still need checking | The reporting structure includes encounter, patient, date and specialty information        |
| Diagnosis and procedure combinations                                        | Reporting tables created; figures still need checking | The design allows one encounter to have several diagnoses and procedures                   |
| Patients returning within 1–30 days after discharge                         | Counting rule agreed; figures still need checking     | Returns on the same day are excluded. The records do not show whether a return was planned |
| Charges and payments by billing month and specialty                         | Reporting tables created; figures still need checking | Charges and payments are kept as separate amounts                                          |

The reporting area also keeps departments with different IDs separate, even when they have the same name. Where past department information is missing, it is not guessed.

## What I recommend

Use the new reporting area for management reports after the figures have been checked.

Finance should confirm how the difference between charges and payments should be explained. The hospital should also decide whether the return-to-hospital report should include every return or only returns that were not planned. The available records cannot make that distinction.

## What I could not stand behind

I cannot yet confirm that the reports produce correct final figures or that they will run quickly enough when many people use them at the same time.
