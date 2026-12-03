-- Q4: Where does the money come from?
-- Both charged and paid are shown, so the charged-versus-paid decision stays open.
-- Month comes from billed_at (open choice: it could come from the encounter's admission_date).
-- Specialty comes from the encounter's provider record (provisional).
-- Billing with no encounter shows as 'Unknown specialty', so nothing disappears.
-- Totals should tie to the audit: 265.27M charged and 183.61M paid (full sample).
SELECT date_trunc('month', b.billed_at)::date                AS billing_month,
       COALESCE(s.specialty_name, 'Unknown specialty')       AS specialty_name,
       COUNT(*)                                              AS billing_row_count,
       SUM(b.charge_amount)                                  AS total_charged,
       SUM(b.paid_amount)                                    AS total_paid
FROM clinical.billing b
LEFT JOIN clinical.encounters  e ON e.encounter_id = b.encounter_id
LEFT JOIN clinical.providers   p ON p.provider_id  = e.provider_id
LEFT JOIN clinical.specialties s ON s.specialty_id = p.specialty_id
GROUP BY 1, 2
ORDER BY 1, 2;