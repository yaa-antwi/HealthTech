# ADR-005: Preserve provider department history using Type 2 records and evidence labels

**Status:** Accepted  
**Date:** 2026-12-03

## Context

Compliance requires historical reports to reflect the department responsible for care at the time of the encounter.

The source stores current provider department and specialty, not complete historical assignments. Department information is missing from 57,434 of 138,688 encounters, covering September 2024 to June 2025.

Of 318 providers, 289 appear in one department and 29 appear in multiple departments.

Among encounters with missing department information, 52,035 involve providers seen in one department, while 5,307 involve providers seen in multiple departments.

Back-testing showed that carrying the earliest known department backwards was correct for the tested encounters involving providers who stayed in one observed department. For providers who moved departments, the approach was only 61.4% accurate.

The source does not prove that a provider never changed department before the observed period. Hire dates do not establish historical department assignments.

## Decision

Use Type 2 records in `dim_provider`, with a separate row for each recorded provider version.

Each version has a surrogate key, provider ID, validity dates and a current-version indicator. Provider versions reference the relevant specialty and department dimensions.

Use these department evidence labels:

- **Recorded:** Department is supported by source encounter or provider evidence.
- **Inferred:** Department is carried backwards for providers observed in only one department.
- **Unknown:** Department cannot be established reliably.

For the 289 providers observed in one department, carry the earliest known department back to the start of the extract and label it inferred.

For the 29 providers observed in multiple departments, leave department attribution before July 2025 unknown. Providers missing from the provider list also remain unknown.

Provider specialty remains separate from encounter specialty. Do not invent historical specialty changes where the source provides no evidence.

A changed department or specialty creates a new provider version when the change is observed. Corrected provider names can be updated without creating a new historical version.

Provider validity periods use inclusive `valid_from` and exclusive `valid_to` dates. A NULL `valid_to` represents an open-ended current version. A database constraint prevents overlapping validity periods for the same provider while allowing consecutive versions.

## Alternatives considered

### Alternative A: Type 1 updates

**How it would work:** Keep one provider row and overwrite department and specialty when they change.

**Why attractive:** Simple to maintain and uses fewer rows.

**Why rejected:** Earlier reports would show current attributes rather than the attributes applicable at the time of care.

### Alternative B: Use the provider's current department for all encounters

**How it would work:** Assign the current provider department to every historical encounter.

**Why attractive:** Fills many missing department values.

**Why rejected:** Providers who moved departments would be attributed incorrectly.

### Alternative C: Leave every missing department unknown

**How it would work:** Never infer a department where the encounter does not contain one.

**Why attractive:** Avoids making unsupported assignments.

**Why rejected:** It discards useful evidence for providers observed in only one department, where the back-test supports a cautious inference.

## Consequences

### What this buys

- Historical provider department reporting using versioned records.
- Clear separation between recorded, inferred and unknown assignments.
- More useful historical attribution for providers observed in one department.
- Protection against overlapping provider validity periods.

### What this costs

- Type 2 history creates additional provider rows.
- Reports must select the provider version valid on the encounter date.
- Some historical department assignments remain inferred or unknown.
- The source cannot establish complete department history before the observed period.

### What it costs the client if I am wrong

Incorrect inferred assignments could misrepresent historical departmental activity. Treating unknown assignments as recorded would overstate the reliability of the source.

### What would make me revisit this

Reliable staff assignment history, improved source records, or evidence that the inference rules produce incorrect historical attribution.

## What this survives

The design supports historical reporting by provider, department, specialty and hospital while identifying the evidence behind department attribution.

It does not claim to establish exact department history before the source provides reliable evidence, or invent historical specialty changes.
