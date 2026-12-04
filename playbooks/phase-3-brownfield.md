# Phase 3 — Brownfield Rigor

**Goal:** keep a living codebase improving while many hands (human and agent) work in it, with brakes strong enough that unattended agents can run safely.

**Entry:** more hands (a second regular contributor, or unattended agents to come), **or** taking over an existing codebase. Real users alone don't require it: a solo project can stay in Phase 2 (`phase-2-slicing.md` → *Staying in Phase 2*). Once here, this is the steady state; there is no exit.

Build the brakes before the accelerators. Adding unattended automation before the checks and review layers are in place produces bad code faster.

---

## What changes from Phase 2

| Area | Phase 2 | Phase 3 |
|---|---|---|
| Requirements | Stories in `docs/prd.md` | The PRD is archived as the baseline (`docs/prd.md` → header *Archived YYYY-MM-DD*). New requests arrive as **story issues** directly in the tracker (`story.yml`). |
| Review | Automated checks + human | **Three layers on every PR**: automated checks → AI adversarial review → human review |
| Quality | CI must pass | **Ratchets**: lint and vulnerability counts may only go down |
| Agents | `afk` slices, supervised loop | Unattended agents triggered by labels or schedules, with guardrails |
| Security | `security` slices get the Challenger | Challenger on every PR, scheduled scans, penetration tests before major releases |
| Docs | Written as needed | Every behavior change updates the relevant doc in the same PR |
| Check-in | Level 1, or 2 with concurrent writers | Level 2 whenever more than one person or agent session works at once; Level 1 only for a genuinely solo maintainer. Never Level 0. |

## The three review layers

1. **Automated checks** on every change: format, lint, types, tests, secrets, dependency CVEs, static analysis, container scan.
2. **AI adversarial review** on every PR (`ai_review: true` in `ratchet.yml`): a fresh session with the conventions, ADRs, threat model and security checklist pushed into its context (the `ratchet-review-pr` skill). Its job is to break the change, not to approve it.
3. **Human review** when priorities call for it: anything labeled `security` or `hitl`, any change to auth, CI, CODEOWNERS or the protocol files, and a sample of the rest. PRs must be small and readable enough that this is fast.

## Ratchets

A ratchet lets a count go down but never up.

- **Lint baseline:** when adopting a stricter rule or taking over code, record existing violations in a baseline file. New violations fail CI; the baseline may only shrink. (Tools such as Betterer, ESLint suppressions or Ruff's per-file ignores can hold the baseline.)
- **Vulnerability baseline:** no new high or critical findings get merged. Existing ones are listed with an owner and a due date in `docs/security-exceptions.md`; the list may only shrink. See `security.md`.
- **Coverage (optional):** coverage of changed lines may not drop below the agreed floor.

## Unattended agents

Only once the layers above are in place. Then set `unattended_agents: true` in `ratchet.yml` (CI refuses it before Phase 3), and move to Level 2: an unattended agent is a concurrent writer.

1. Triggers (GitHub Actions on label, schedule or issue events) start agent sessions on `afk` issues.
2. Agents run in **sandboxes** (containers or isolated worktrees), never with production credentials.
3. Agents report back on the issue when done, or when they need input (`hitl` label added, assignee set to the owner).
4. Each agent's work still goes through all three review layers.
5. Run a **retro** after each release: what did the review layers catch, what slipped through, and which rule, prompt, lint rule or test would have caught it? Improve the system, not just the code.

## Taking over a codebase

Start here when you inherit an existing system instead of building one.

1. **Copy the templates** (`tools/new-project.sh --existing`). It sets `ratchet.yml` to Phase 3, Level 1; run `tools/ratchet-status.sh` and move to Level 2 if more than one writer is active.
2. **Baseline scan**: run every security scanner and the linter; record the results as the starting ratchet; triage the critical findings first.
3. **Reconstruct the knowledge**: run the `ratchet-source-extract` skill over the existing docs, README files and tickets; interview the people who know the system (the `ratchet-sme-interview` skill); write ADRs for the important decisions you discover, marked *Recovered*.
4. **Map the modules**: draw the current boundaries and interfaces. Identify the deep modules and the tangles.
5. **Make it testable**: add characterization tests around the areas you will change first, before changing them.
6. **Wire the conventions** for new code, with baselines for old code.
7. Only then open the board and start slicing.

## Doc rot

- Close or delete planning documents once their work ships. Stale PRDs and specs mislead later agents.
- ADRs are never edited after acceptance; a new ADR supersedes an old one and both say so.
- The glossary is updated in the same PR that introduces or renames a domain term.
