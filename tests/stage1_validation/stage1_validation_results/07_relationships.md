 1A. Declared foreign keys (expect none) 
 declared_foreign_keys 
-----------------------
                     0
(1 row)

 1B. Rows that point at a record that does not exist 
           link            | rows_pointing_at_nothing 
---------------------------+--------------------------
 providers -> specialties  |                        0
 providers -> departments  |                        0
 procedures -> providers   |                        0
 encounters -> specialties |                        0
 encounters -> departments |                        0
 encounters -> providers   |                      240
 encounters -> patients    |                       95
 diagnoses -> encounters   |                        0
 procedures -> encounters  |                        0
 billing -> encounters     |                      311
(10 rows)

 1C. Money on billing rows with no encounter 
 billing_rows | total_charged | total_paid 
--------------+---------------+------------
          311 |     636177.56 |       0.00
(1 row)

