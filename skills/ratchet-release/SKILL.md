---
name: ratchet-release
description: "Prepare a release or a hotfix for the release owner: check readiness, cut release/<date> (Level 2) or hotfix/<slug> from main, run a preview for acceptance, hand the verified ref to the designated deployer, then open the back-merge PR. Use only when the release owner asks for a release or hotfix."
disable-model-invocation: true
---

# Release and hotfix

The release owner (named in `ratchet.yml`) runs this. The agent prepares and checks; **the designated deployer** runs the live deploy with `tools/ratcheted-deploy.sh`. This skill never deploys live.

## Release

### 1. Readiness
- Every slice meant for the release is merged into `develop`; list them with their issue numbers and stories.
- `develop` is green: CI and security CI.
- No open `security` issues of priority critical or KEV-listed (`playbooks/security.md` → fix deadlines).
- If there's an infra track: the target environment exists and meets `deploy/requirements.yml`; the production environment has backups and alerts before the **first** release.
- Report anything missing to the release owner and stop.

### 2. Cut (Level 2; at Level 1 skip to step 4 with target `origin/develop`)
```bash
git checkout develop && git pull
git checkout -b release/$(date -u +%Y.%m.%d) && git push -u origin HEAD
```
From now on only `fix/` PRs go into the release branch.

### 3. Accept
Start a preview of the release branch (`ratchet-preview` skill) and ask the owner and, where relevant, SMEs to accept it. Findings become `fix/` PRs into the release branch.

### 4. Hand to the deployer
Write the hand-off for the designated deployer:
```
Ready to deploy: origin/release/<date>   (or origin/develop at Level 1)
Contents: #12, #15, #31 (US-03, US-07)
Accepted by: <owner>, <date>
Command: tools/ratcheted-deploy.sh <repo_dir> origin/release/<date> <project> <service> "<description>"
Team mode: RATCHET_LOG=none
```
Do not run that command yourself. The script refuses anyone but the deployer named in `ratchet.yml`; an override exists for emergencies and is recorded, but it is the release owner's call, never the agent's.

### 5. After the deploy
- Exit 0: write the GitHub Release (`gh release create <tag> --generate-notes`) and summarize the click in `MANAGER_NOTES.md` (team: release owner only). The script has opened the **back-merge PR** (main → develop, labeled `hitl`); get it reviewed and merged **with a merge commit**, never squashed. Delete the release branch.
- Exit 1: nothing was merged or deployed. The script opened a `deploy-failure` issue with the step and output. A contract failure means infra work first (two linked issues, infra PR first). Other fixes go into the release branch; repeat from step 3.
- Exit 2: merged and tagged, but the live service is unhealthy; a `deploy-failure` issue was opened. Escalate to the release owner immediately; don't attempt fixes on live.

## Hotfix

For something live, urgent and broken.

1. `git checkout main && git pull && git checkout -b hotfix/<slug>`
2. Reproduce with a failing test first; then the smallest possible fix. (The PR check refuses a `hotfix/` PR without a test.)
3. PR into `main`, with review as usual.
4. Hand `origin/hotfix/<slug>` to the deployer (step 4 above).
5. After the deploy: back-merge `main` into `develop` **and any open `release/*`**, each with a merge commit.
6. Add the incident to the next retro (`ratchet-retro` skill).
