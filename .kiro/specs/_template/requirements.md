---
depth: standard
# prototype | standard | production — the ceremony dial for this spec:
#   prototype  = a short spec; no separate design; tasks optional.
#   standard   = this set: requirements + design + tasks (default for feature-sized work).
#   production = this set plus the repository's review, security and readiness gates.
---

# Requirements: `<feature-name>`

Copy this file into a new spec directory at `.kiro/specs/<feature-name>/` and replace every `<placeholder>`. Keep one behaviour per id, and never renumber an id that has been referenced by a task or a report.

## Overview

`<One paragraph: the problem, who it is for, and the outcome this feature delivers.>`

`<One line of scope: what changes, and what this feature deliberately leaves alone.>`

## Functional Requirements

Every row is one EARS statement in the form `WHEN <event> THE system SHALL <response>`. Split rows rather than joining two behaviours with "and".

| ID | Requirement (EARS) | Source |
|---|---|---|
| FR-1 | WHEN `<event>` THE system SHALL `<response>`. | `<issue, brief, or user request>` |
| FR-2 | WHEN `<event>` THE system SHALL `<response>`. | `<source>` |
| FR-3 | WHEN `<event>` THE system SHALL `<response>`. | `<source>` |
| FR-4 | WHEN `<event>` THE system SHALL `<response>`. | `<source>` |

## Non-functional Requirements

Non-functional rows use the same EARS form and add a measurable target; "fast" and "secure" are not targets.

| ID | Requirement (EARS) | Measure |
|---|---|---|
| NFR-1 | WHEN `<load condition>` THE system SHALL `<response>` within `<target>`. | `<metric, threshold and how it is observed>` |
| NFR-2 | WHEN `<failure or hostile condition>` THE system SHALL `<response>`. | `<test or monitor that proves it>` |
| NFR-3 | WHEN `<operating condition>` THE system SHALL `<response>`. | `<metric, threshold and how it is observed>` |

## Acceptance Scenarios

One block per externally observable behaviour, in Given/When/Then form. Each block names the requirement it proves; a requirement with no scenario is not ready to build.

### AC-1 — `<scenario title>`

- **Given** `<precondition and starting state>`
- **When** `<single action or event>`
- **Then** `<observable outcome, including the status, value or message>`
- **Covers**: FR-1

### AC-2 — `<scenario title>`

- **Given** `<precondition and starting state>`
- **When** `<single action or event>`
- **Then** `<observable outcome, including the status, value or message>`
- **Covers**: FR-2

### AC-3 — `<scenario title>`

- **Given** `<precondition and starting state>`
- **When** `<single action or event>`
- **Then** `<observable outcome, including the status, value or message>`
- **Covers**: NFR-1

`AC` ids are the hand-off contract: each implementer copies the scenarios it covers into its brief's `ACCEPTANCE CRITERIA`, and `tester` in `WRITE` mode turns the same `AC` ids into tests.
