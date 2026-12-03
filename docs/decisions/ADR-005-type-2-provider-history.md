# ADR-005: Preserve provider department history using Type 2 records and evidence labels

- **Status:** Accepted
- **Date:** 2026-12-03
- **Decision owner:** Data Engineering Consultant

## Context

Compliance requires historical reports to show a provider's department at the time of care, not simply their current department.

The source stores current provider department and specialty but has no complete history of changes. Department on encounters is missing before July 2025.

What the sample shows:

- 57,434 of 138,688 encounters (41.4%) have no department, all between September 2024 and June 2025.
- 29 of 318 providers appear in two departments. Most of these providers change departments multiple times.
- 52,035 missing-department encounters belong to 289 providers who show one department throughout the recorded months. Another 5,307 belong to the 29 providers who moved.
- In the back-test, carrying the earliest known department backwards was correct for all 52,376 tested encounters belonging to providers who stayed in one department. For providers who moved, it was correct for only 61.4%.
- The back-test cannot prove that a provider who stayed in one department never moved before the observation period.
- Hire dates do not establish historical assignments because all providers were hired before the extract begins.

## Decision

I will use a Type 2 provider table, with a separate row for each recorded version of a provider's department and specialty attributes.

Each version will have a surrogate key, start date, end date and current flag. Encounters will link to the provider version valid on their encounter date.

For department history:

- Use recorded department values where available.
- For the 289 providers who show one department throughout the recorded period, carry their earliest known department back to the start of the extract and label it **inferred**.
- For providers who moved, leave their department before July 2025 as **unknown**.
- Providers missing from the provider list also remain unknown.

Every department assignment will carry a status of `recorded`, `inferred` or `unknown`.

Provider specialty remains separate from the specialty recorded on the encounter, as established in ADR-002. The available evidence does not establish historical specialty changes, so I will not invent historical specialty assignments.

A changed department or specialty will create a new Type 2 version when the change is observed. A corrected provider name will be overwritten as a Type 1 attribute.

## Alternatives considered

### Alternative A: overwrite the department (Type 1)

- **How it would work:** Keep one row per provider and update the department when it changes.
- **Why it is attractive:** Simple, with fewer rows and joins.
- **Why rejected:** Past reports would silently show the provider's latest department instead of their historical department.

### Alternative B: use the current department for every past encounter

- **How it would work:** Fill all missing department values using the provider's current department.
- **Why it is attractive:** Produces a complete-looking history.
- **Why rejected:** For providers who moved, the back-test was correct for only 33.1% of encounters. It would present unreliable history as fact.

### Alternative C: leave every missing department unknown

- **How it would work:** Do not infer any historical department.
- **Why it is attractive:** Avoids making unsupported assumptions.
- **Why rejected:** The back-test supports a cautious inference for providers who show one department throughout the recorded period. Those assignments can be retained as inferred rather than treated as confirmed facts.

## Consequences

- **What this buys:** Historical department reporting, with recorded, inferred and unknown assignments clearly distinguished.
- **What this costs:** More provider rows and a date-based lookup when loading encounters. The history before July 2025 is partly inferred or unknown.
- **What it costs the client if I am wrong:** Some inferred departments may be incorrect if a provider moved before the recorded evidence begins. Compliance must be told that no source history exists before September 2024.
- **What would make me revisit this:** Staff records become available, the source begins recording department history, or scaled testing shows the date-based lookup needs optimisation.

## What this survives

- Reports by department, specialty or hospital using the appropriate historical attribution.
- Questions about a provider's department on a particular date.
- Reports that separate recorded, inferred and unknown assignments.

It does not establish provider department history before September 2024 or exact historical move dates. Those require additional evidence.