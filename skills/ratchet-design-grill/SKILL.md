---
name: ratchet-design-grill
description: "Grill the design owner through a decision tree, in rounds of numbered questions with recommended answers, including the infrastructure branch and a STRIDE threat-model pass. Use in Phase 1 step 4, or before any large design change."
---

# Design grill

*Phase 1, step 4. Architect persona, with the Guardian for the threat-model pass. The person being grilled is the design owner (developer or tech lead), not an SME.*

Inspired by Matt Pocock's "grill me" skill: interview the owner until you both share the same understanding of the design, before anything is built.

---

You are grilling the design owner about the system described in `docs/prd.md` (draft, if it exists), `docs/glossary.md`, `docs/data/README.md` and the extractions in `docs/sources/extractions/`.

## How to run it

1. **Map the decision tree first.** List the design decisions this system needs, and which ones depend on others. Show the owner the map before asking anything.
2. **Work in rounds.** Each round, ask only the questions whose prerequisites are already settled (the frontier of the tree). Number them.
3. **Every question carries your recommended answer and a one-line reason.** Word each question so that "yes" accepts your recommendation. The owner can answer a whole round with "yes to 1, 3, 4; for 2, …".
4. **Look up facts yourself.** If the answer is in the sources, the glossary, the data dictionary or the code, find it (use a subagent for broad searches) and state it. Only **decisions** go to the owner.
5. **Don't move on** while a decision the next round depends on is unsettled.
6. **Stop** when every branch of the tree is settled or explicitly deferred. Then play back the whole design in one page and get confirmation.

## The tree must cover

- Module boundaries: which modules exist, what each owns, **the interface of each** (small interfaces over large internals).
- Data model and the system of record for each entity.
- Integrations: direction, protocol, auth, failure handling, the schemas from step 3.
- Roles and permissions: the matrix from SME capture, and **where it is enforced** (one place, server-side).
- **The infrastructure branch** (`references/infra-branch.md`): hosting target, IaC tool, environments, identity for workloads and deploys, secrets store, network, observability, backup and DR, cost ceiling, and whether infra needs its own repo. Its output includes a draft of the contract (`deploy/requirements.yml`).
- Error handling and observability at the system level.
- Explicitly out of scope.
- What the first vertical slices would be (for the big swing plan).

Stack, naming and tooling decisions belong to step 5 (the `ratchet-conventions` skill), not here, unless the design genuinely depends on them.

**Unknowns:** when a decision depends on something nobody can answer from the sources, stop that branch and use the `ratchet-spike` skill. Resume the branch when the spike's ADR exists.

## Threat-model pass (Guardian)

After the design is confirmed:
1. List the trust boundaries (browser ↔ API, API ↔ DB, app ↔ each integration, admin paths, CI/CD).
2. Walk STRIDE (Spoofing, Tampering, Repudiation, Information disclosure, Denial of service, Elevation of privilege) over each boundary. Keep only threats that are plausible for this system.
3. For each kept threat: the control, and where it's implemented.
4. Criticality analysis: which components would hurt most if compromised.
5. Push back on controls that add complexity without reducing a real threat.

## Outputs

- `docs/adr/NNNN-*.md` for every decision that would be expensive to reverse (use `0000-template.md`).
- `docs/threat-model.md` filled in.
- `deploy/requirements.yml` drafted (the contract with the infrastructure), and the infra ADRs: hosting, IaC tool, environments.
- An updated draft of `docs/prd.md` → *Implementation decisions*.
- A session summary in `MANAGER_NOTES.md` → *Handoff*.
