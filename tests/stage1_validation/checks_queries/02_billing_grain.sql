-- Billing rows per encounter, encounters without billing, and payment status totals.
SELECT rows_per_encounter, COUNT(*) AS encounters
FROM (
    SELECT encounter_id, COUNT(*) AS rows_per_encounter
    FROM clinical.billing
    WHERE encounter_id IS NOT NULL
    GROUP BY encounter_id
) b
GROUP BY rows_per_encounter
ORDER BY rows_per_encounter;

SELECT COUNT(*) AS encounters_with_no_billing
FROM clinical.encounters e
WHERE NOT EXISTS (
    SELECT 1 FROM clinical.billing b WHERE b.encounter_id = e.encounter_id
);

SELECT payment_status,
       COUNT(*) AS billing_rows,
       SUM(charge_amount) AS total_charged,
       SUM(paid_amount) AS total_paid
FROM clinical.billing
GROUP BY payment_status
ORDER BY billing_rows DESC;
