 4A. Duplicate encounters (same patient, provider, department, type and dates) 
 duplicate_groups | extra_rows 
------------------+------------
              261 |        261
(1 row)

 4B. Duplicate billing rows 
 duplicate_groups | extra_rows | extra_charged 
------------------+------------+---------------
              420 |        420 |     872820.60
(1 row)

 4C. Duplicate diagnosis and procedure rows 
 table_name | duplicate_groups | extra_rows 
------------+------------------+------------
 procedures |                0 |          0
 diagnoses  |             2100 |       2100
(2 rows)

 4D. Extra encounter copies that also carry billing (would double revenue) 
 extra_copies_with_billing 
---------------------------
                         0
(1 row)

 4E. Copies that can disagree: encounter vs the provider current record 
 encounters_compared | specialty_differs | department_differs 
---------------------+-------------------+--------------------
              138448 |              1397 |               3649
(1 row)

 4F. Copies in the same encounter: department name vs specialty name 
 encounters_with_both | names_differ 
----------------------+--------------
                81254 |         2681
(1 row)

 4G. Hospital name stored on every department row 
 department_rows | hospital_ids | hospital_names 
-----------------+--------------+----------------
              33 |            3 |              3
(1 row)

 4H. Do duplicate billing rows overlap with billing that has no encounter? 
 duplicate_groups_among_orphan_billing | extra_rows 
---------------------------------------+------------
                                     1 |          1
(1 row)

 4I. When visit and doctor specialty differ, which one does the department agree with? ==
 disagreeing_visits_with_a_department | department_agrees_with_doctor | department_agrees_with_visit 
--------------------------------------+-------------------------------+------------------------------
                                  780 |                           758 |                            3
(1 row)

