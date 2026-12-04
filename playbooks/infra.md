# Infrastructure

Infrastructure is discovered and decided **with** the application in Phase 1, then built as a **second track**, joined to the app by a contract. This playbook covers where infra fits, the infra repo's rules, and the contract.

---

## Where infra fits

**One discovery, two build tracks, joined by the contract.**

| Phase 1 step | App track | Infra track |
|---|---|---|
| 1–3 · Sources, SMEs, data | Discovery | Same discovery: an ops / IT SME joins (`ratchet-sme-interview` → ops questions); IT policies and hosting standards are sources; volumes become sizing, retention becomes backups. **No infra code yet.** |
| 4 · Design grill | Design decisions, ADRs | The grill's **infrastructure branch** (`ratchet-design-grill` → `references/infra-branch.md`): who owns infra, hosting, IaC tool, environments, identities, secrets, network, observability, backup, cost. Infra spikes. Draft contract. |
| 5 · Skeleton | `chore/v0-skeleton`, **deployed through the infra pipeline** | **Built first:** infra repo, IaC, plan/apply pipeline, a dev/preview environment. Tagged `v0-skeleton`. |
| 6 · PRD | Stories | Staging, the secrets store, per-branch previews, contract v1 |
| 7 · Swings | `swing/a`, `swing/b`… | Hosts the previews. New needs found by a swing → contract change, infra PR first. |
| 8 · v0 gate | Pick, use, review, tag `v0` | **Joint gate**: contract met, plans clean, no drift, the deploy identity works. Infra tagged `v0` too. |
| Phase 2 | Feature slices | Infra slices: **production, backups, monitoring and alerts, before the first release** |

Both repos move to Phase 2 together at the joint gate. Production waits until Phase 2; the release checklist (`ratchet-release`) refuses a first release without it.

### Does this project need an infra repo?

| Situation | Approach |
|---|---|
| The client provides hosting; we deploy to it | No infra repo. Capture constraints in Phase 1 and write the contract. |
| The app needs its own infrastructure | A sibling infra repo, built as the second track above |
| A shared platform for several apps | A separate infra project with its own full Phase 1; apps consume its contract |

---

## The infra repo's rules

An infra repo follows the whole protocol (`ratchet.yml`, phases, levels, work types, skills), with these differences:

| | App repo | Infra repo |
|---|---|---|
| The click | Tag after a verified deploy | Tag after a verified apply |
| Verification | Build and health check in isolation | **Plan in the PR**, then apply to a short-lived or dev environment, then staging, then prod |
| Who changes live | One deployer per host | **One apply identity**: the pipeline, through OIDC to the cloud. Agents write code and plans; **they never apply** (`ratchet-infra-plan`). |
| Checks | Tests, lint, CVEs | Format, validate, IaC lint, misconfiguration scan (Trivy config / Checkov), policy-as-code, optional cost estimate |
| Ratchet | Lint and CVE counts only go down | Misconfiguration count only goes down; **drift stays at zero** |
| Nightly | CVE scan | **Drift detection**: a plan against live; any change opens an issue, because drift is the live system backtracking |
| Spikes | Useful | Essential ("can we get X in the client's tenant?") |
| Best-of-N swings | Yes | Rarely; one careful skeleton |
| Rigor floor | Set by concurrent writers | Higher: **production applies need a human approval of the plan**, even for a solo developer (a GitHub environment with a required reviewer) |

### Apply flow

```
PR: plan shown and explained ──► review ──► merge to develop ──► pipeline applies to dev/staging
                                                                  │
                                    release tag ──► pipeline plans prod ──► required reviewer approves ──► apply ──► tag
```

Destroying or replacing a stateful resource always needs the owner's explicit approval in the PR, whatever the level.

### GitHub features infra uses
- **Environments** (`staging`, `production`) with **required reviewers** on production.
- **OIDC from Actions to the cloud**, so no long-lived cloud keys exist; the agents' own credentials are read-only at most.
- Scheduled workflows for drift detection, opening a `bug` issue labeled `domain:infra` on any drift.

### Setting up an infra repo

```bash
tools/new-project.sh --profile infra <dir> "<Name> infrastructure"
tools/setup-repo.sh <owner/repo> --profile infra --reviewer <production approver>
```

The infra profile adds, on top of the normal templates:
- `infra/` with `modules/` and one thin folder per environment (`dev`, `staging`, `production`). Each `backend.tf` starts with a guard line; CI fails until remote state is configured.
- `.github/workflows/infra-plan.yml` (job `plan`, a required check): format, validate, tflint, Trivy config scan, and a plan per environment posted on the PR. Destroys and replacements add the `hitl` label.
- `.github/workflows/infra-apply.yml`: merge to `develop` applies dev and staging; a `v*` tag plans production, waits for the reviewer in the `production` environment, then applies exactly that plan. After every apply, a second plan must be empty.
- `.github/workflows/infra-drift.yml`: a nightly plan against live; drift opens one issue per environment.
- An infra PR template, `contracts/` for the apps' contracts, Terraform ignore rules, and `ratchet.yml` with `profile: infra`.

`setup-repo.sh --profile infra` makes `plan` a required check instead of `ci`, and creates the `staging` (deploys from `develop`) and `production` (deploys from `v*` tags, required reviewer; not self-review at Level 2) environments.

The workflows default to Terraform; `infra/README.md` lists the OpenTofu, Bicep and Ansible equivalents. Cloud login is by OIDC with three identities: read-only for plans, one for non-production applies, one trusted only for the `production` environment.

---

## The contract: `deploy/requirements.yml`

The seam between app and infra is where most cross-domain breakage happens, so it is written down. The **app repo** owns `deploy/requirements.yml`: what it needs to run. The **infra track** provides it.

- Drafted in the design grill; v1 by the PRD; met at the joint v0 gate.
- A change that needs both sides becomes **two linked issues and two PRs, infra first**: the infra PR merges and applies, then the app PR that depends on it.
- The release checklist checks the target environment meets the contract before a deploy.
