-- Distinguish encounters with multiple billing rows from exact repeated billing rows.
-- This query excludes orphan billing rows because it groups through matched encounters.

WITH billing_per_encounter AS (
    SELECT
        b.encounter_id,
        count(*) AS billing_rows,
        count(DISTINCT (
            b.charge_amount,
            b.payer_type,
            b.billed_at,
            b.paid_amount,
            b.payment_status
        )) AS distinct_billing_versions
    FROM clinical.billing b
    JOIN clinical.encounters e
        ON e.encounter_id = b.encounter_id
    GROUP BY b.encounter_id
)
SELECT
    count(*) FILTER (
        WHERE billing_rows > 1
    ) AS multi_row_encounters,
    count(*) FILTER (
        WHERE billing_rows > 1
          AND distinct_billing_versions = 1
    ) AS multi_row_encounters_all_exact_copies,
    count(*) FILTER (
        WHERE billing_rows > 1
          AND distinct_billing_versions > 1
    ) AS multi_row_encounters_with_differences
FROM billing_per_encounter;
