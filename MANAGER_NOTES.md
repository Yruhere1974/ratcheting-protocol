# Manager Notes: Ratcheting Protocol

**Protocol:** v2026.12.01
**Mode:** see `ratchet.yml` (Phase 2, check-in Level 1). Run `tools/ratchet-status.sh`.

## Intent
The Ratcheting Protocol is the shared operating model for every project in the Ummard/Simon ecosystem. This repo holds the protocol (`RATCHETING.md`), the playbooks and prompts agents load on demand, the starter templates every new project copies, and the tools that enforce the ratchet.

## Context
- **Origin:** `github.com/Yruhere1974/ratcheting-protocol` (v1: RATCHETING.md, MANAGER_NOTES.md, tools/ratcheted-deploy.sh)
- **Influences:** Matt Pocock's Real Engineering Loop and Software Factory (see `reference/`), the BMad Method, NIST SP 800-160 / SA-8 principles.

## Ratcheted
- **2026-12-01 — v2 restructure (v2026.12.01):**
  - Split the single RATCHETING.md into a short always-read core plus on-demand `playbooks/` and `prompts/`.
  - Added the three-phase model (Discovery & Foundation → Slicing → Brownfield Rigor) with a v0 gate.
  - Phase 1 now covers source intake, SME capture, data and schemas, developer grill, stack and conventions with enforcement, PRD, and a big swing.
  - Added GitHub issue tracking from the v0 gate: slice/epic/story/bug/question templates, labels, pickup rule, story-to-issue traceability.
  - Added team scaling (CODEOWNERS, release owner, per-issue logging) and a security thread across all phases (threat model, auth ADR, CVE scanning and ratchet).
  - `tools/ratcheted-deploy.sh`: commits the ratchet log entry, no longer claims to roll back, adds optional image scan and health command, preflight checks.
  - Added `tools/new-project.sh` and `tools/setup-labels.sh`.
  - **Verification:** `bash -n` on all scripts; manual read-through for cross-references. Not yet exercised on a live project.
  - **Version:** not yet tagged (this folder is not yet a git repo).
- **2026-12-01 — Check-in levels and mode tracking:**
  - Three check-in levels (0 direct, 1 solo branches, 2 team flow) driven by concurrent writers, with GitFlow branch names (`feature/`, `fix/`, `chore/`, `docs/`, `release/`, `hotfix/`), squash merges into `develop`, merge-commit back-merges, release and hotfix flows (`playbooks/checkin-levels.md`).
  - `ratchet.yml` at each repo root records phase, level, owners, thresholds and switch history; `tools/ratchet-status.sh` reports signals, recommendations and drift, checks PR branch names, refuses unrecorded mode changes and downgrades without an ADR, and backs a `ratchet-branch` pre-commit hook (`playbooks/modes.md`).
  - Weekly `ratchet-status` workflow opens, updates or closes one status issue.
  - `.gitattributes` keeps LF endings so scripts survive Windows checkouts.
  - **Verification:** scaffolded a sample repo and exercised the report (fresh, v0 tagged, two authors, extra worktree), `--check-state-change` (up without history, up with history, down without and with ADR), `--pr-branch` (9 cases), `--precommit`, and `--strict` drift errors. gh-dependent checks (PR authors, AFK share, branch protection) not exercised: gh isn't installed here.

- **2026-12-01 — Work types, swings, spikes and previews:**
  - The branch prefix now names the work type and selects the process: `spike/`, `swing/`, `feature/`, `fix/`, `hotfix/`, `chore/`, `docs/`, `release/` (`playbooks/checkin-levels.md` → *Work types*; summary in `RATCHETING.md`).
  - `ratchet-status.sh --whereami` prints the mode, work type, linked issue labels and the *Do / Checks / Merge* lines for the current branch; agents run it at sync.
  - `ratchet-status.sh --pr-checks` adds work-type rules on the PR diff: spikes never merge, swings only in Phase 1, `fix/`/`hotfix/` must add or change a test, `docs/` may only touch docs, dependency manifest changes get the `security` label, `ratchet.yml` changes get `hitl`. The workflow applies the labels.
  - Phase 1: spikes for unknowns during the design grill; the skeleton on its own `chore/v0-skeleton` PR; best-of-N swings (`swing/a`, `swing/b`…) compared at the v0 gate with an ADR recording the choice; small gate fixes on the chosen swing; losers archived as `archive/*` tags.
  - `ratcheted-deploy.sh --preview` / `--preview-down`: run any ref in its own worktree and compose project and leave it running for SMEs and QA; never merges, tags or touches live.
  - **Verification:** sample repo: `--whereami` (Level 0 and 1 on develop, fix branch, unknown branch) and `--pr-checks` (swing in Phase 1 and 2, spike, fix with and without a test, docs touching code, dependency change, `ratchet.yml` change) all behaved as expected. Preview argument handling and honest failure tested; **an actual preview run was not tested** (Docker daemon not running here). gh-dependent lines still untested.

- **2026-12-01 — `tools/setup-repo.sh`:**
  - Applies a check-in level's GitHub setup in one command: merge settings (squash + merge commits, no rebase, delete merged branches, `develop` as default), labels, Dependabot alerts and security updates, private vulnerability reporting, secret scanning with push protection, and two rulesets (`ratchet: main`, `ratchet: develop`) whose rules follow Level 0/1/2. Optional: `--merge-queue`, `--admin-bypass`, `--deploy-key-bypass`, `--project` (Projects board with a Mode field), `--template`, `--dry-run`. Idempotent: existing rulesets are updated in place.
  - Plan-limited features (rulesets and secret scanning on private repos, merge queue on personal repos) are reported as warnings with the reason, not failures.
  - `ratchet-status.sh` now reads rulesets (`rules/branches/<b>`, readable without admin) before classic branch protection, so Level 2 drift checks see what `setup-repo.sh` applied.
  - `ratcheted-deploy.sh` no longer fails after a successful deploy when branch rules refuse its log commit or back-merge push; it warns and says what to do.
  - **Verification:** against a stand-in `gh` that records every call: dry run makes no writes; Level 0, 1 and 2 ruleset bodies parse as JSON with the expected rules, review settings, required checks and bypass actors; existing rulesets are updated with PUT; plan refusals become warnings; level is read from `ratchet.yml`; bad arguments exit 2. **Not run against real GitHub** (gh isn't installed here), so the API's acceptance of each body is untested.

- **2026-12-04 — Skills, SessionStart hook, infrastructure in Phase 1:**
  - `prompts/` replaced by `skills/`: 16 `ratchet-*` skills, each a folder with `SKILL.md` (name + "use when" description) and `references/` or `templates/` where useful. Seven converted (source-extract, sme-interview, design-grill, conventions, slice-prd, implement-slice, review-pr); nine new (spike, v0-gate, preview, release, mode-switch, takeover, retro, architecture-review, infra-plan). Release, mode-switch and takeover are manual-only (`disable-model-invocation`). There is deliberately no live-deploy skill.
  - `new-project.sh` installs them into `.claude/skills/` (replacing only `ratchet-*` on upgrade) and generates `/ratchet:<name>` Gemini CLI commands in `.gemini/commands/ratchet/` pointing at the same `SKILL.md` files.
  - New project template `.claude/settings.json`: a SessionStart hook runs `ratchet-status.sh` and `--whereami`. Existing settings files are kept, with a note to merge the hook.
  - Infrastructure: `playbooks/infra.md` (one discovery, two build tracks, the infra repo's rules, the contract), infra additions to each Phase 1 step and a joint v0 gate, the design grill's infrastructure branch, ops / IT interview questions, and the contract template `deploy/requirements.yml`.
  - `RATCHETING.md`: "Read this when" now names a skill per step.
  - Fixed: files edited by Python on Windows had been saved with CRLF endings (including `ratchet-status.sh`); all converted back to LF.
  - **Verification:** fresh scaffold installs 16 skills and 16 Gemini commands; every `SKILL.md` frontmatter parses as YAML with a matching name; every referenced `references/` or `templates/` file exists; every TOML parses; no protocol path left unrewritten; upgrade keeps a user's own skill; existing `settings.json` triggers the merge note; zero CR bytes in repo and scaffold; status checks still pass. **Not tested inside Claude Code or Gemini CLI** (whether each skill triggers when expected).
  - **Not built yet:** the infra profile scaffolding (`--profile infra`, plan / apply / drift workflows, `setup-repo.sh --profile infra`), the contract preflight in `ratcheted-deploy.sh`, and the three deployer fixes (failure records, identity check, narrower bypass).

- **2026-12-04 — Deployer hardening and the infra profile:**
  - `ratcheted-deploy.sh`: **identity check** (live deploys only by `deployer:` in `ratchet.yml`, `user@host`, comma list for a backup; `RATCHET_DEPLOYER_OVERRIDE="<reason>"` recorded in tag, log and failure records); **failure records** (every attempt in `~/.ratchet/deploy-logs/<repo>.log`; exit 1/2 and unexpected errors open a `deploy-failure` issue with step, message and redacted output); **contract check** (`deploy/requirements.yml`: names must reach the staging container and be provided by the live host's config for the target, health endpoint used as the health check); `RATCHET_STAGING_ENV_FILE` so staging never uses live secrets; a refused push resets local main; **back-merge by PR** (main → develop, `hitl`), so the deployer never writes to `develop`.
  - `setup-repo.sh`: `--deploy-key-bypass` now applies to `main` only. New `--profile infra` (required check `plan`; `staging` and `production` environments, production from `v*` tags with required reviewers, no self-review at Level 2) and `--reviewer`.
  - Infra profile: `templates-infra/` overlay via `new-project.sh --profile infra`: `infra/` layout with backend guards, `infra-plan` (job `plan`: fmt, validate, tflint, Trivy config, plan per environment on the PR, destroys → `hitl`), `infra-apply` (develop → dev + staging; tag → production plan, reviewer, apply exactly that plan; empty re-plan required), `infra-drift` (nightly, one issue per environment), infra PR template, `contracts/`, Terraform ignores, `ratchet.yml` with `profile: infra`. Terraform by default; OpenTofu, Bicep and Ansible equivalents in `infra/README.md`.
  - `ratchet-status.sh`: profile-aware (`--whereami` points infra slices at `ratchet-infra-plan`; infra `fix/` PRs don't need test files; drift error when a backend guard survives the skeleton).
  - Labels: `deploy-failure`, `drift`.
  - **Verification:** deploy harness (local bare remote, stand-in docker and gh): wrong deployer refused (3); override + missing staging name → exit 1 + issue body; live host missing a name → exit 1, main untouched; named deployer in a comma list + contract met → merged, tagged, logged with identity, back-merge PR opened. setup-repo against a stand-in gh: infra checks, environments and reviewer bodies, DeployKey bypass on main only, no environments for app repos. Infra scaffold (new and `--existing`), status checks and stamping. **Not tested:** the exit-2 path end to end, any workflow on real GitHub Actions, any real cloud or Docker.

- **2026-12-04 — Phase 3 is for more hands; a solo project may stay in Phase 2:**
  - Phase 3 is now recommended only for **more hands**: 2+ regular contributors on `develop`, or unattended agents. Real users (`production: true`) and a high AFK share no longer recommend it on their own.
  - `production: true` brings in the **production practices** instead, in Phase 2 as in Phase 3: AI adversarial review on every PR (`ai_review: true`) and scheduled security scans. `ratchet-status.sh` asks for them until they're in place, then stays quiet; a solo project with real users gets no weekly nag.
  - New `ratchet.yml` keys `unattended_agents` and `ai_review`. `--check-state-change` refuses `unattended_agents: true` before Phase 3 and turning `ai_review` off without an ADR; the report shows unattended agents before Phase 3 as drift, and recommends Level 2 when they run (an unattended agent is a concurrent writer).
  - Docs: `phase-2-slicing.md` → *Staying in Phase 2* (production-while-solo checklist), `modes.md`, `phase-3-brownfield.md`, `security.md`, `RATCHETING.md`, `ratchet-mode-switch`. Infographics updated, plus a new phases sheet (`reference/ratcheting-phases.html`).
  - **Fixed:** since the infra round, the status report exited 1 with no output in every app-profile repo (the "Infra · " title prefix failed under `set -e`). The weekly status workflow would have failed.
  - `phase-1-discovery.md` → *Small projects*: every step still applies but shrinks (owner as SME, short grill, one-page PRD, one swing); step 5 (conventions, CI, scans) and the v0 gate are unchanged; a list of conditions that mean the project isn't small. Noted on the phases sheet.
  - **Verification:** scratch repos: solo Phase 2 (no Phase 3 rec), production without and with `ai_review`, schedule removed, two contributors, unattended in Phase 2 (drift), Phase 3 Level 1 with unattended agents solo and with two contributors; `--check-state-change` for unattended before Phase 3, `ai_review` off without history, without ADR and with ADR; infra report title; `--whereami` and `--pr-checks` smoke. **Not tested:** the AFK-share lines (need gh).

## Handoff
Next clicks:
1. Put this folder under git and push it over (or alongside) the original ratcheting-protocol repo; tag `v2026.12.01-v2-restructure`.
2. Mark the GitHub repo as a template repository.
3. Pilot `tools/new-project.sh` on the next greenfield project and fix whatever Phase 1 gets wrong.
4. Fill in per-stack CI steps in `templates/.github/workflows/ci.yml` as stacks get chosen (.NET, Python, TypeScript).
