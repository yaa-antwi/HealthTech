-- Discharges: compare encounter specialty with provider current specialty.
SELECT COUNT(*) AS discharges,
       COUNT(*) FILTER (WHERE e.specialty_id IS NULL) AS no_encounter_specialty,
       COUNT(*) FILTER (WHERE p.provider_id IS NULL) AS provider_not_found,
       COUNT(*) FILTER (
           WHERE e.specialty_id IS NOT NULL
             AND p.specialty_id IS NOT NULL
             AND e.specialty_id <> p.specialty_id
       ) AS specialties_disagree
FROM clinical.encounters e
LEFT JOIN clinical.providers p ON p.provider_id = e.provider_id
WHERE e.discharge_date IS NOT NULL;
