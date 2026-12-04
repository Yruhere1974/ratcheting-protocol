# Scaling from one developer to many

**Short answer:** scale at the v0 gate, the line between Phase 1 and Phase 2. Issues are what let several people work at once.

Rigor depends on the codebase's age *and* how many people touch it. A new project with five developers needs team-level coordination (branches, review, ownership) even though its code is young.

The mechanical side is **check-in Level 2** (`checkin-levels.md`): it applies as soon as there are two concurrent writers, which includes one person running agents in parallel. `tools/ratchet-status.sh` counts writers and recommends the switch (`modes.md`). This playbook covers the people side: readiness, roles and logging.

---

## Phase 1 stays with one owner

Discovery can be spread out: different people interview different SMEs, extract different sources, or build the data generator. From the design grill to the v0 gate, one owner (or a pair) drives. A design steered by several people at once loses its coherence.

## Readiness checklist before adding developers

- [ ] `v0` is tagged and its module interfaces have been reviewed.
- [ ] Conventions are enforced in CI, not held in someone's head.
- [ ] The board has several unblocked slices that touch **different modules**. If every ticket touches the same files, more people means more merge conflicts.
- [ ] Glossary, ADRs, PRD, data dictionary and generator are in the repo: onboarding is "read `RATCHETING.md` and `MANAGER_NOTES.md`".
- [ ] `CODEOWNERS` and branch protection are set up (below), and `ratchet.yml` is switched to Level 2.

## What changes in the protocol

| Solo | Team |
|---|---|
| Ratcheted log in `MANAGER_NOTES.md` | Log each click as the **closing comment on its issue or PR**. Tags and GitHub Releases carry the summary. `MANAGER_NOTES.md` holds intent, phase and the per-tag summary, edited by the lead or release owner only. |
| Handoff per repo | **Handoff per issue**: the closing comment says what was ratcheted and what remains. |
| Anyone tags | **One release owner per repo** cuts tags and merges to `main`, the same idea as one deployer per host. |
| Domain separation (Infra, Logic, Content) in prose | Enforced by **`CODEOWNERS`**: changes in each domain need the domain owner's review. |
| Check-in Level 1: self-merge after CI | **Check-in Level 2**: branch protection on `develop` and `main`, independent approval, merge queue or rebase, `release/` and `hotfix/` branches (`checkin-levels.md`) |
| Agents pick up work | **Assignment is the lock**: assign before branching, so two people's agents never take the same ticket. |
| ADRs written as you go | **One decision owner** (lead/architect). Developers propose ADRs through PRs. Glossary changes also go through PRs. |

## Branch protection settings (GitHub)

The full Level 2 settings are in `checkin-levels.md` → *Level 2 — Team flow*. `tools/setup-repo.sh <owner/repo> --level 2 --deploy-key-bypass` applies them as rulesets. One addition for `main`: restrict who can push or merge to the release owner and the designated deployer. The deployer needs permission to bypass the pull-request rule on `main`, because `tools/ratcheted-deploy.sh` fast-forwards `main` itself, and only after isolated verification has passed. In team mode run it with `RATCHET_LOG=none`; the release owner logs the click on the GitHub Release instead.

## Watch review capacity

With several developers each running agents, PRs arrive faster than anyone can read them. Bring these Phase 3 brakes forward as soon as the team grows:
- AI adversarial review on every PR, before human review.
- The PR template, with its size guidance (aim for a PR readable in one sitting).
- The lint and vulnerability ratchets.
- A WIP limit: no developer has more than two open PRs at once.
