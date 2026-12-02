### 9A. Who sits behind the empty department values? Groups of providers 
                  provider_group                  | empty_department_encounters | providers | percent_of_empty_encounters 
--------------------------------------------------|-----------------------------|-----------|-----------------------------
 1 provider is not in the providers table         |                          92 |        85 |                         0.2
 3 provider stayed in one department when filled  |                       52035 |       289 |                        90.6
 4 provider moved between departments when filled |                        5307 |        29 |                         9.2
(3 rows)

### 9B. Back-test 1: how often is the provider current department the right guess, month by month? 
 admission_month | filled_encounters | current_department_correct | correct_percent 
-----------------|-------------------|----------------------------|-----------------
 2025-07-01      |              5830 |                       5326 |            91.4
 2025-08-01      |              5786 |                       5332 |            92.2
 2025-09-01      |              5585 |                       5169 |            92.6
 2025-10-01      |              5984 |                       5540 |            92.6
 2025-11-01      |              5741 |                       5366 |            93.5
 2025-12-01      |              5885 |                       5534 |            94.0
 2026-01-01      |              5911 |                       5578 |            94.4
 2026-02-01      |              5278 |                       5047 |            95.6
 2026-03-01      |              5920 |                       5705 |            96.4
 2026-04-01      |              5697 |                       5516 |            96.8
 2026-05-01      |              6044 |                       5920 |            97.9
 2026-06-01      |              5699 |                       5678 |            99.6
 2026-07-01      |              5922 |                       5922 |           100.0
 2026-08-01      |              5824 |                       5824 |           100.0
(14 rows)

### 9C. Back-test 2: hide the first months of the filled period, guess two ways, compare with the truth 
           provider_group           | hidden_encounters | carry_back_possible | carry_back_correct | current_department_correct 
------------------------------------|-------------------|---------------------|--------------------|----------------------------
 all hidden encounters              |             57720 |               57619 |              55600 |                      54113
 provider in one department         |             52467 |               52376 |              52376 |                      52376
 provider moved between departments |              5253 |                5243 |               3224 |                       1737
(3 rows)

### 9D. Back-test 3: infer the department from the provider specialty inside the provider current hospital 
 tested_encounters | exactly_one_candidate | specialty_rule_correct | current_department_correct_same_rows 
-------------------|-----------------------|------------------------|--------------------------------------
             81106 |                 81106 |                  77457 |                                77457
(1 row)

### 9E. Where history stops: hire dates against the extract window 
 extract_first_admission | providers | hire_date_empty | hired_before_extract_start | hired_during_extract | encounters_before_provider_hire_date 
-------------------------|-----------|-----------------|----------------------------|----------------------|--------------------------------------
 2024-09-01              |       318 |               0 |                        318 |                    0 |                                    0
(1 row)