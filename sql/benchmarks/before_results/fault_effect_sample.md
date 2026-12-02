### 8A. Q1 effect: encounters counted with and without duplicate encounter copies 
 visit_type | encounters_left_in | encounters_after_removing_duplicates | extra_copies | extra_copies_percent 
------------|--------------------|--------------------------------------|--------------|----------------------
 emergency  |              28542 |                                28488 |           54 |                 0.19
 inpatient  |              29470 |                                29416 |           54 |                 0.18
 outpatient |              80676 |                                80523 |          153 |                 0.19
(3 rows)

### 8B. Q1 effect: specialty from the provider record versus specialty stored on the encounter 
 cells_in_report | cells_that_change | encounters_moved_between_cells | largest_change_in_one_cell 
-----------------|-------------------|--------------------------------|----------------------------
             931 |               732 |                            727 |                         12
(1 row)

### 8C. Q3 effect: readmission rate by specialty, three ways 
       specialty_name       | discharges_as_is | rate_as_is_percent | rate_without_duplicates_percent | rate_with_open_visits_percent 
----------------------------|------------------|--------------------|---------------------------------|-------------------------------
 Cardiology                 |             9037 |               24.2 |                            24.2 |                          24.3
 Emergency Medicine         |            12001 |               23.5 |                            23.4 |                          23.5
 General Medicine           |            16244 |               24.0 |                            24.0 |                          24.1
 General Surgery            |             7425 |               24.6 |                            24.5 |                          24.7
 Nephrology                 |            12066 |               23.4 |                            23.3 |                          23.4
 Neurology                  |             9046 |               23.4 |                            23.4 |                          23.5
 Obstetrics and Gynaecology |             9671 |               23.5 |                            23.4 |                          23.6
 Oncology                   |            15458 |               27.0 |                            26.9 |                          27.1
 Orthopaedics               |            10572 |               23.5 |                            23.4 |                          23.6
 Paediatrics                |            13238 |               23.9 |                            23.9 |                          24.0
 Psychiatry                 |            11177 |               23.6 |                            23.5 |                          23.7
 Pulmonology                |            11949 |               24.2 |                            24.1 |                          24.2
 Unknown specialty          |              239 |               24.7 |                            24.7 |                          24.7
(13 rows)

### 8D. Q4 effect: charged and paid totals with duplicate billing and billing with no encounter 
              scenario               | billing_rows | total_charged |  total_paid  | paid_percent_of_charged 
-------------------------------------|--------------|---------------|--------------|-------------------------
 as is                               |       136612 |  265274207.01 | 183612932.65 |                    69.2
 without duplicate rows              |       136192 |  264401386.41 | 183016148.43 |                    69.2
 without rows that have no encounter |       136301 |  264638029.45 | 183612932.65 |                    69.4
 without both                        |       135882 |  263767914.62 | 183016148.43 |                    69.4
(4 rows)

### 8E. Q2 effect: counting joined rows versus counting encounters 
 joined_rows | distinct_encounter_code_pairs 
-------------|-------------------------------
      237018 |                        235126
(1 row)

### 8F. Q2 effect: code spellings and descriptions that split one code into several groups 
     code_type     | codes_as_stored | codes_after_trim_and_upper_case | code_and_description_pairs 
-------------------|-----------------|---------------------------------|----------------------------
 procedure (cpt)   |              15 |                              15 |                         15
 diagnosis (icd10) |              37 |                              37 |                         37
(2 rows)