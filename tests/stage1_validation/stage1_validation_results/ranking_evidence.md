 11A. Readmission rate by specialty: as is, and leaving out discharges that ended in death or a planned readmission 
       specialty_name       | rate_as_is_percent | rate_without_death_and_planned_percent 
----------------------------+--------------------+----------------------------------------
 Oncology                   |               27.0 |                                   23.8
 Unknown specialty          |               24.7 |                                   25.2
 General Surgery            |               24.6 |                                   24.5
 Cardiology                 |               24.2 |                                   24.1
 Pulmonology                |               24.2 |                                   24.3
 General Medicine           |               24.0 |                                   23.8
 Paediatrics                |               23.9 |                                   23.9
 Psychiatry                 |               23.6 |                                   23.5
 Obstetrics and Gynaecology |               23.5 |                                   23.4
 Orthopaedics               |               23.5 |                                   23.5
 Emergency Medicine         |               23.5 |                                   23.5
 Neurology                  |               23.4 |                                   23.3
 Nephrology                 |               23.4 |                                   23.2
(13 rows)

 11B. Revenue rank by specialty: charged versus paid 
       specialty_name       | total_charged | rank_by_charged | total_paid  | rank_by_paid 
----------------------------+---------------+-----------------+-------------+--------------
 General Medicine           |   31548758.64 |               1 | 21899852.42 |            1
 Oncology                   |   29484829.06 |               2 | 20477911.55 |            2
 Paediatrics                |   25050430.98 |               3 | 17742931.54 |            3
 Pulmonology                |   23082327.62 |               4 | 15919803.90 |            5
 Emergency Medicine         |   22857660.16 |               5 | 15936298.23 |            4
 Nephrology                 |   22796625.04 |               6 | 15782183.51 |            6
 Psychiatry                 |   21376744.72 |               7 | 14945279.75 |            7
 Orthopaedics               |   20384941.11 |               8 | 14164240.68 |            8
 Obstetrics and Gynaecology |   18604987.67 |               9 | 12646151.09 |            9
 Cardiology                 |   17381966.58 |              10 | 11939821.09 |           10
 Neurology                  |   17135765.76 |              11 | 11796415.14 |           11
 General Surgery            |   14574539.21 |              12 | 10098916.86 |           12
 Unknown specialty          |     994630.46 |              13 |   263126.89 |           13
(13 rows)

 11C. How many encounters have billing, a diagnosis, a procedure, or a pair 
 encounters | encounters_with_billing | encounters_with_diagnosis | encounters_with_procedure 
------------+-------------------------+---------------------------+---------------------------
     138688 |                  135882 |                    135882 |                     84536
(1 row)

 11D. Does an encounter ever involve more than one provider? Procedure provider against encounter provider 
 procedures | same_provider | different_provider | different_and_encounter_provider_unknown | encounters_where_procedure_provider_could_fill_the_gap 
------------+---------------+--------------------+------------------------------------------+--------------------------------------------------------
     126377 |        126169 |                208 |                                      208 |                                                    144
(1 row)

 11E. Diagnosis codes: spellings as stored, and after putting the dot after the third character 
 codes_as_stored | codes_after_dot_rule | rows_missing_the_dot | diagnosis_rows 
-----------------+----------------------+----------------------+----------------
              37 |                   20 |                15114 |         255612
(1 row)

