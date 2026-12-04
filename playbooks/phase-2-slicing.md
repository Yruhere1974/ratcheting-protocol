# Phase 2 — Slicing

**Goal:** deliver step by step from a working `v0`, with every piece of work tracked as a GitHub issue and every click logged.

**Entry:** `v0` is tagged and `ratchet.yml` says Phase 2. **Exit to Phase 3:** more hands: a second regular contributor, or the wish to run agents unattended. Real users alone are not a reason to leave; a solo project can stay here for good (*Staying in Phase 2*, below). `tools/ratchet-status.sh` reports the signals (see `modes.md`).

**Check-in level:** Level 1 (solo branches) while one writer works at a time; Level 2 (team flow) as soon as there are two or more, people or parallel agent sessions. See `checkin-levels.md`.

---

## Stories and issues

| | Lives in | Answers |
|---|---|---|
| **User story** (`US-07`) | `docs/prd.md` during Phase 2 | *What* is needed, and why |
| **Slice issue** (`#42`) | GitHub Issues | *How* and *when* a piece of it gets built |

They don't map one to one. A story usually needs several slices; one slice may move two stories forward. Each slice cites the story IDs it advances. The chain you get for free:

**source clause → story → slice issue → PR → tag**

## Opening the board

At the v0 gate:

1. Run `tools/setup-repo.sh owner/repo --level 1 --project` once (labels, Level 1 rules, security features, and a Projects board with a Mode field). Re-run it with `--level 2` when the level changes.
2. Create one **epic** issue per area of the PRD (`.github/ISSUE_TEMPLATE/epic.yml`), listing its story IDs.
3. Run the `ratchet-slice-prd` skill: it turns the v0 gate findings and the partial and not-started stories into **slice** issues under their epics, with blockers recorded.
4. **Keep the board shallow.** Slice only the next 3–5 pieces per epic. The rest of the PRD stays the destination; slice more as clicks land.
5. Record the board link in `MANAGER_NOTES.md` → *Key Documents*.

## What makes a good slice

- **Vertical:** it crosses every layer it needs and ends in something visible and testable. No "build the schema" or "build the service layer" tickets.
- **Small:** one session, one PR that a person can review in one sitting.
- **Independent:** its blockers are explicit ("Blocked by #12"), using GitHub's sub-issues and *blocked by* relationships.
- **Testable:** acceptance criteria come from the story, and include a negative case where roles or validation are involved.
- **Labeled for mode:**
  - `hitl` (human in the loop): still involves design calls. Work it together with the agent.
  - `afk`: an agent can do it alone, because it follows existing patterns and has clear acceptance tests.
  
  Early in Phase 2 most slices are `hitl`. A rising share of `afk` slices means agents *could* work unattended. That's optional, and doing it means Phase 3 first.
- **Security impact** answered (see `security.md`): if it touches auth, sensitive data, external input or adds a dependency, label it `security`.

Use the `slice.yml` issue template; it asks for all of the above.

## The pickup rule

For agents and people alike:

1. Take the **oldest unblocked** issue that matches your mode (`afk` for unattended agents; `hitl` for paired sessions).
2. **Assign it to yourself first.** The assignment is the lock: two developers or agents never take the same ticket.
3. Branch from `develop` as `feature/<n>-slug` (or `fix/<n>-slug` for a bug). At Level 2, use one git worktree per parallel agent session.
4. Run `tools/ratchet-status.sh --whereami` and follow it. Work test-first (the `ratchet-implement-slice` skill): a failing test, then the code, then refactor. For a `fix/`, the failing test reproduces the bug. At minimum, provide evidence the behavior works: tests, a run log, or a screenshot.
5. Open a PR into `develop` with `Closes #<n>`, using the PR template. At Level 2, rebase on `develop` first.
6. Small click: **squash-merge** after CI and review pass (at Level 2, after an independent approval). Log it (below).

**Rehearse before looping.** Before letting an agent work through `afk` issues unattended, run the implementation prompt one issue at a time and watch it. Tune the prompt until a single run is reliable.

## Review

Two layers are mandatory in Phase 2; Phase 3 adds more.

1. **Automated checks**: CI and security CI must pass.
2. **Human review**: the owner reads the PR. For `security` slices, run the SecOps Challenger too (the `ratchet-review-pr` skill).

Optional but recommended: an AI review in a **fresh session** with the standards pushed into its context (the `ratchet-review-pr` skill). It runs before the human review and makes it faster.

## Logging the click

- **Solo:** add the entry to `MANAGER_NOTES.md` → *Ratcheted*, referencing the issue and story IDs.
- **Team:** post it as the closing comment on the issue (template in the PR template). The release owner summarizes at each tag.

Big click: when a coherent set of slices is done, fast-forward `main` to `develop` (Level 1) or cut a `release/` branch (Level 2), and tag. Use `tools/ratcheted-deploy.sh` if it deploys. See `checkin-levels.md` for releases and hotfixes.

## Keeping the board honest

- When the design changes, **close obsolete issues** with a comment saying why, and write an ADR if a decision changed. Stale tickets mislead agents.
- When a story is fully delivered, mark it in the PRD.
- QA and user feedback become new issues (`bug.yml`), not comments on closed ones.
- Open questions that block work are issues labeled `question`, assigned to whoever owns the answer.

## Staying in Phase 2

Phase 3 exists for many hands: several regular contributors, or agents working with nobody watching. A **solo developer on a small project** who reviews every PR and runs agents only while watching has neither problem, and can stay in Phase 2 for good, including after go-live. Nothing forces the switch; `ratchet-status.sh` recommends Phase 3 only when a second regular contributor appears.

**Production while solo.** Once real users depend on it, set `production: true` and add the parts of Phase 3 that matter with one person:

- [ ] **AI adversarial review on every PR** (the `ratchet-review-pr` skill, in a fresh session). With no second developer, it is your only independent reviewer. Then set `ai_review: true`.
- [ ] **Scheduled security scans**: the template's `security.yml` runs nightly; keep the schedule. New CVEs appear in code nobody touched.
- [ ] **Vulnerability exceptions** in `docs/security-exceptions.md`, each with an owner and expiry (`security.md`).
- [ ] **A security review before go-live** (a penetration test if the data or the client calls for one), and a restore you have actually tried.
- [ ] **Secrets rotated** on a schedule; tokens and deploy keys reviewed when anything changes.

`ratchet-status.sh` reminds you of the first two until they are in place, then stays quiet.

**Leave Phase 2 when** a second person starts contributing regularly, or you want agents to work issues unattended. Switch to Phase 3 first: its review layers are the brakes those agents need.
