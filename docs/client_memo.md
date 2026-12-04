# Memo to Dr Efua

**From:** Data Engineering Consultant  
**Date:** 4 December 2026  
**Subject:** HealthTech Management Reporting Project

## What I found

The hospital records contain 138,688 encounters, but several problems could cause management reports to give misleading figures.

- **Incomplete records:** 95 encounters have no patient recorded, 240 have no provider recorded, and 311 billing records have no matching encounter.
- **Duplicate records:** 261 encounters and 420 billing records are exact duplicates. Counting them without checking could overstate hospital activity and financial figures.
- **Missing department history:** Department information is missing for 41.4% of encounters. This means we cannot reliably establish every provider's past department from the available records. A provider's current department should not automatically be treated as their department in previous years.
- **Departments with the same name:** Two different departments, IDs 208 and 220, are both named Oncology. Combining them by name would produce misleading department figures.
- **Charges and payments:** The records show approximately 265.27 million in charges and 183.61 million in payments. The difference is approximately 81.66 million. These amounts should remain separate until Finance confirms how the difference should be interpreted.

These issues affect the reliability of activity, treatment, readmission and financial reports. They need to be handled openly rather than hidden by filling gaps or combining records without evidence.

## What I built

I developed a separate area for management reporting within the existing hospital database. The original clinical records remain separate from the reporting work.

| What you asked for                                                          | Status                                                       | Evidence                                                                                                            |
| --------------------------------------------------------------------------- | ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------- |
| Monthly encounter numbers and distinct patients by specialty and visit type | Reporting structure created; report results not yet verified | Separate information for encounters, patients, dates and specialties                                                |
| Common diagnosis and procedure combinations                                 | Reporting structure created; report results not yet verified | The design allows several diagnoses and procedures to be recorded for one encounter                                 |
| Readmission rates by specialty                                              | Counting rule defined; report results not yet verified       | A readmission is a new encounter for the same patient within 30 days after discharge. Same-day returns are excluded |
| Revenue by specialty and month                                              | Reporting structure created; report results not yet verified | Billing records keep charges and payments separate                                                                  |

The design also keeps departments with different IDs separate, even when their names match. It does not invent past department assignments where the records cannot establish them. New department changes can be recorded going forward.

## What I recommend

Keep the clinical records separate from management reporting so that preparing reports does not place additional pressure on the system used for patient care.

The hospital should continue using its existing database for these reports. The four questions depend on bringing together information about patients, hospital visits, diagnoses, treatments, departments and payments. Keeping these records together makes it easier to check that the figures agree and that nothing is counted incorrectly.

Other storage methods could be useful for different needs. For example, one could store patient information that varies greatly from one person to another, while another could provide very quick access to frequently requested information. However, these would not replace the existing database for the hospital's main reports, which depend on accurate links between records. Introducing additional systems would also mean extra cost and work without a clear benefit for this project.

Charges and payments should remain separate, departments with different identities should not be combined, and missing historical information should be clearly shown. This will help leadership make decisions using figures that reflect what the records can actually support.

## What I could not stand behind

I cannot yet confirm that the reports produce correct final figures or that they will run quickly enough when many people use them at the same time.
