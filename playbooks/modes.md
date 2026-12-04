# Tracking the mode and knowing when to switch

A repo's **mode** is two numbers: its **phase** (how mature the codebase is) and its **check-in level** (how code gets merged). Both live in `ratchet.yml` at the repo root, the single source of truth. Agents read it at every session sync; tools check the repo against it.

| Part | Does what |
|---|---|
| `ratchet.yml` | Records the current phase, check-in level, owners, thresholds and the history of switches |
| `tools/ratchet-status.sh` | Measures the signals, recommends switches, and reports drift between the declared mode and the repo. **It never changes the mode.** |
| `.github/workflows/ratchet-status.yml` | On every PR: enforces the level's branch rules and checks that mode changes are recorded. Weekly: opens or updates one *Ratchet status* issue when there is a recommendation or drift, and closes it when all is clear. |
| Pre-commit hook `ratchet-branch` | Refuses direct commits on `develop` or `main` from Level 1 up |
| The lead | Decides. Switches the mode with a PR to `ratchet.yml`. |

---

## The signals

| Switch | Recommended when |
|---|---|
| Phase 1 → 2 (and Level 0 → 1) | A `*-v0` tag exists, i.e. the v0 gate has passed |
| Level 1 → 2 | Concurrent writers ≥ `thresholds.concurrent_writers` (default 2). Writers are counted from authors of branches active in the last 7 days, authors of open PRs (needs `gh`), and extra local git worktrees (parallel agent sessions). |
| Phase 2 → 3 | **More hands:** 2+ regular contributors on `develop` in 30 days. (Unattended agents are the other trigger, but they must wait for Phase 3: see *Drift*.) |
| Phase 3, Level 1 → 2 | 2+ regular contributors on `develop` in 30 days, or `unattended_agents: true` (an unattended agent is a concurrent writer) |

**Not triggers on their own:** real users (`production: true`) and a high AFK share. Phase 3 exists for many hands and unattended automation; a solo project with real users can stay in Phase 2 for good. Instead, `production: true` brings in two **production practices**, in Phase 2 as in Phase 3: the AI adversarial review on every PR (then set `ai_review: true`) and scheduled security scans. The AFK share is reported as information: above `thresholds.afk_share` (default 50%) agents *could* work unattended, which would mean Phase 3 first. See `phase-2-slicing.md` → *Staying in Phase 2*.

**Drift** is when the repo doesn't match its declared mode, for example:
- Phase 2+ still at Level 0, or declared Phase 2 with no `v0` tag.
- `ci.yml` still has the *Stack not configured* guard after `v0-skeleton`.
- Level 2 without branch protection on `develop` and `main`, or with placeholder owners in `CODEOWNERS`.
- Live deploys logged in `MANAGER_NOTES.md` while `production: false`.
- `unattended_agents: true` before Phase 3 (brakes before accelerators). CI also refuses the PR that sets it.
- Phase 3, or Phase 2 with `production: true`, without `ai_review: true` or without a schedule in `security.yml`.
- `ratchet.yml` names a different protocol version from the one installed in `.ratchet/`.

Drift errors (✖) mean "fix the repo or fix the declaration". `ratchet-status.sh --strict` exits non-zero on them.

## Running it

```bash
.ratchet/tools/ratchet-status.sh              # plain report
.ratchet/tools/ratchet-status.sh --markdown   # for an issue or PR comment
```

With the GitHub CLI installed and authenticated, the report also includes open-PR authors, the AFK share and branch protection. Without it, those lines say "unknown". The report uses the last fetch, so `git fetch --all --tags` first for an up-to-date picture.

Every agent runs it during *Sync first* (see `RATCHETING.md`) and follows the declared level, not the recommendation, until the lead switches.

## Switching

1. The lead opens a PR (on a `chore/` branch from Level 1 up) that changes `phase` and/or `checkin_level` in `ratchet.yml` **and adds a history entry**:
   ```yaml
   history:
     - { date: 2026-11-20, phase: 2, level: 1, by: "@lead", why: "v0 gate passed (v2026.11.20-v0)" }
   ```
2. CI (`--check-state-change`) refuses a mode change without a new history entry. It also refuses `unattended_agents: true` before Phase 3, and turning `ai_review` off without an ADR.
3. **Rigor only ratchets up.** Moving to a lower phase or level needs an ADR explaining why, referenced in the entry's `why` (`"see ADR-0012"`). CI refuses a downgrade without one.
4. Do the switch's checklist in the same PR or straight after it:

| Switching to | Checklist |
|---|---|
| Phase 2 / Level 1 | `tools/setup-repo.sh <owner/repo> --level 1 --project` (rules on `develop`, labels, security features, the board); open the board (`phase-2-slicing.md` → *Opening the board*); install the pre-commit hooks; delete any long-lived branches |
| Level 2 | Fill in `CODEOWNERS`; `tools/setup-repo.sh <owner/repo> --level 2 --deploy-key-bypass` (add `--merge-queue` if you want one); name the release owner; brief everyone on the branch names; run deploys with `RATCHET_LOG=none` |

`tools/setup-repo.sh` applies the GitHub side of a level as two rulesets, `ratchet: main` and `ratchet: develop`, and updates them in place when re-run. Run it after every level switch; `ratchet-status.sh` reads the same rulesets to check for drift.
| Phase 3 | Archive the PRD; turn on AI review for every PR (`ai_review: true`); set up the lint and vulnerability baselines; then, and only then, unattended agents (`unattended_agents: true`, `phase-3-brownfield.md`) |
| Staying in Phase 2 with real users | `production: true`; AI review on every PR (`ai_review: true`); check `security.yml` has its schedule (`phase-2-slicing.md` → *Staying in Phase 2*) |

5. Note the switch in `MANAGER_NOTES.md` → *Handoff*, so the next session knows what changed.
