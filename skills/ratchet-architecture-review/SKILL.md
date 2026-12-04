---
name: ratchet-architecture-review
description: "Review the codebase's structure for agent-friendliness: deep versus shallow modules, boundary leaks, tangles, test boundaries, doc rot, and where custom lint rules or mutation testing would lock improvements in. Produces a prioritized improvement list and issues. Use every release or two from Phase 2 on, when taking over a codebase, or when agents keep making the same structural mistakes."
---

# Architecture review

Bad codebases make bad agents. Agents start every session with no memory, so the structure itself has to show them where things belong. This review finds where it doesn't, and turns improvements into normal slices (never last-minute work bundled into a release).

## 1. Map what exists
Use a subagent to survey the code and bring back only the findings:
- Modules, what each owns, and its **interface** (public functions, endpoints, exported types).
- Who calls whom: dependencies between modules, and any cycles.
- Where tests sit relative to module boundaries.
Compare with the ADRs, `docs/architecture.md` (if it exists) and `docs/conventions.md`. Note every place the code disagrees with them.

## 2. Look for these problems

| Problem | Sign |
|---|---|
| Shallow modules | Many small modules with large interfaces and little inside; callers must know internals |
| Boundary leaks | One module reaching into another's internals or data store; domain concerns (Infra / Logic / Content) mixed |
| Tangles | Cycles between modules; a change in one routinely needs changes in several others |
| Misplaced tests | Tests coupled to internals instead of the module's interface, so refactors break them |
| Case and naming drift | Case conversion in more than one place; names that aren't glossary terms |
| Doc rot | ADRs, PRD sections or docs describing code that no longer exists |
| Fragile core | Critical modules where tests pass but would also pass with bugs (mutation testing candidates) |

## 3. Recommend, and prefer enforcement
For each finding, propose the smallest improvement and **how to lock it in**:
- A **custom lint rule** or import-boundary rule (e.g. dependency-cruiser, ESLint `no-restricted-imports`, import-linter for Python, .NET architecture tests) so the leak can't come back.
- Moving tests to the module boundary.
- **Mutation testing** (Stryker, mutmut, Stryker.NET) on the fragile core, as a Phase 3 check.
- An ADR when the improvement changes a decision; closing or deleting stale docs.

## 4. Prioritize and hand over
Rank by: how often agents trip over it × how risky it is to leave. Present the top items to the architect. Agreed items become issues (`ratchet-slice-prd` skill), each a small, vertical, behavior-preserving change with characterization tests first. Record the review in `docs/architecture.md` (date, findings, decisions).
