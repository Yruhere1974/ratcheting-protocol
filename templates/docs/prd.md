# PRD: [Project Name]

- **Status:** Draft | Ready (readiness check passed YYYY-MM-DD) | Archived YYYY-MM-DD *(Phase 3: new requests are story issues)*
- **Owner:** [name]

The PRD is the destination, not a script to compile. Stories live here during Phases 1–2; slices (GitHub issues) cite their IDs.

## Problem
[Whose problem, how it shows up today, with citations.]

## Solution
[What we will build, in a few paragraphs. Link the key ADRs.]

## User stories

| ID | Story | Acceptance criteria | Sources | Status | Slices |
|---|---|---|---|---|---|
| US-01 | As a [role], I want [capability], so that [outcome]. | Given/when/then, from SME examples. Include the refusal case for roles. | [S01 §4.2], [interview @12:10] | not started | |

**Status values:** `not started` · `partial` · `covered` (after the big swing / v0 gate) · `delivered` (all slices merged).

## Implementation decisions
[Module boundaries and interfaces, data model, integrations. Link ADRs rather than repeating them.]

## Testing decisions
[What gets unit, integration and end-to-end tests; which synthetic scenarios cover which stories.]

## Out of scope
- [Explicitly excluded, with source if the client agreed it]

## Open questions
[Should be empty, or each item explicitly deferred with an owner, before the readiness check passes.]
