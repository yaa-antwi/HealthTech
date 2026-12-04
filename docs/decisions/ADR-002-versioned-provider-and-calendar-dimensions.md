# ADR-002: Keep provider attributes in a versioned dimension and use one calendar dimension

**Status:** Accepted  
**Date:** 2026-12-03

## Context

The source contains 12 specialties, 33 departments across 3 hospitals, and 318 providers.

Names can look alike while representing different entities. Hospital names also repeat across department records.

Q1, Q3 and Q4 require reporting by encounter-level specialty and month. Provider specialty and encounter specialty disagree in 1,397 of 138,448 visits (1.0%). Department attribution has 3,649 disagreements, while 57,434 of 138,688 encounters have no department.

Provider records contain current department information, not reliable historical assignments. The data is expected to grow by 20% annually.

## Decision

Use a versioned `dim_provider` table to preserve provider attributes over time. Each provider version has a surrogate key and references `dim_specialty` and `dim_department`. Hospital attributes are held in `dim_department`.

This is a snowflaked dimension structure rather than one fully wide provider table.

Provider department history and its evidence labels follow ADR-005.

Keep provider specialty separate from encounter specialty. Q1, Q3 and Q4 use the specialty recorded on the encounter.

Use one `dim_date` table with one row per calendar date. Facts reference it through their relevant date roles, such as admission date and billing date.

Keep patient details and diagnosis and procedure descriptions in their respective dimensions.

Reporting structures are designed for full rebuilds. Provider history captured under ADR-005 must be preserved as rebuild input rather than recreated from the current-only source.

## Alternatives considered

### Alternative A: Fully normalised reporting dimensions

**How it would work:** Keep provider, specialty, department and hospital attributes in separate related tables.

**Why attractive:** Reduces repeated descriptive values.

**Why rejected:** The reporting model would require more joins for common provider, department and hospital reports.

### Alternative B: Copy all descriptive attributes onto each encounter

**How it would work:** Store provider, specialty, department and hospital descriptions directly in the encounter fact.

**Why attractive:** Makes reporting queries simpler.

**Why rejected:** Repeats descriptive values across encounters and mixes encounter facts with provider attributes.

### Alternative C: Update only changed source rows

**How it would work:** Identify and update only records that changed since the previous refresh.

**Why attractive:** Could reduce rebuild time.

**Why rejected:** The source has no reliable creation or modification timestamps to identify every change.

## Consequences

### What this buys

- Provider reporting by provider, department and hospital.
- Historical provider versions through Type 2 records.
- Consistent calendar grouping across reporting facts.
- Encounter-based specialty reporting without substituting current provider specialty.
- The ability to add age and sex reporting through the patient dimension.

### What this costs

- Some descriptive values are stored separately and require joins.
- Provider history creates additional dimension rows.
- Full rebuilds can take longer.
- Department history may be inferred or unknown where source evidence is incomplete.

### What it costs the client if I am wrong

Incorrect historical department attribution could misrepresent where care was delivered. Treating current provider specialty as encounter specialty could also produce incorrect specialty reports.

### What would make me revisit this

Reliable historical provider records, source change timestamps, or reporting performance problems that justify changing the dimension structure.

## What this survives

The design supports reporting by provider, department, hospital, specialty and calendar period. Patient age and sex can be added through the patient dimension.

It does not invent historical department assignments where evidence is unavailable or establish historical specialty changes that the source does not record.
