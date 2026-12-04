---
name: ratchet-v0-gate
description: "Run the Phase 1 v0 gate: compare the swing/ branches, record the choice in an ADR, check the chosen swing (use it with every role, structure, auth, scans, infra contract), fix small findings on the swing, then merge, tag v0, archive the losers and hand over to Phase 2. Use when every swing has a PR and a preview."
---

# v0 gate

Nothing from the big swing is locked in until this gate passes. The owner and the Guardian run it; SMEs take part in step 3. The agent prepares, compares and executes; **the owner decides**.

## 1. Prepare
- List the swing PRs: `gh pr list --search "head:swing/" --state open`.
- Make sure each has a running preview (`ratchet-preview` skill).
- If the project has an infra track, confirm its environments are up and its plans are clean.

## 2. Compare the swings
Fill `templates/swing-comparison.md` from the PRs, the code and the previews. Read structure, not every line: modules and interfaces, data model, auth flow, dependencies added, how tests are written. Present the table to the owner with a recommendation and the reasons. **The owner picks.**

Record the choice in `docs/adr/NNNN-v0-swing-choice.md`: options (each swing), decision, why, and what the losing swings taught us. Good ideas from losers become issues or cherry-picks onto the winner.

## 3. Gate the chosen swing
Work through this checklist with the owner, writing every finding down:

- [ ] **Use it** in its preview: walk every covered story with each test role. At least one SME walks their own process.
- [ ] **Structure** reviewed: modules and interfaces (deep, not shallow), data model, case conversion in one place, glossary names.
- [ ] **Auth** reviewed against `docs/threat-model.md`; **negative authorization tests** exist for every role.
- [ ] **Checks** green: CI, security CI; no high or critical vulnerabilities; no new suppressions.
- [ ] **Dependencies**: every new package is real, maintained and expected.
- [ ] **Infra** (if there's an infra track): `deploy/requirements.yml` is met by the environment; plans are clean; no drift; the deploy identity works.
- [ ] **Stories** marked covered / partial / not started in `docs/prd.md`.

## 4. Fix small findings on the swing
Small findings (naming, a missing negative test, a confusing screen) get fixed as extra commits **on the chosen swing branch**, so v0 lands clean. Bigger findings are written down; they become the first Phase 2 issues.

## 5. Click
```bash
gh pr merge <winning-pr> --merge          # merge commit, not squash: keep the swing's history
git checkout main && git pull && git merge --ff-only origin/develop && git push origin main
git tag -a v$(date -u +%Y.%m.%d)-v0 -m "v0" && git push origin --tags
```
Log the click in `MANAGER_NOTES.md` → *Ratcheted*. If the infra repo exists, tag its v0 at the same time.

## 6. Archive and tear down
For each losing swing: `git tag archive/swing-<x> origin/swing/<x> && git push origin archive/swing-<x>`, close its PR with a link to the choice ADR, delete the branch. Tear down every preview (`--preview-down`).

## 7. Hand over to Phase 2
Use the `ratchet-mode-switch` skill to move `ratchet.yml` to Phase 2, Level 1 (Level 2 if several writers start at once), then the `ratchet-slice-prd` skill to turn the bigger findings and the partial and not-started stories into the first issues.
