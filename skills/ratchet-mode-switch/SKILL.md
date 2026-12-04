---
name: ratchet-mode-switch
description: "Switch the repo's phase or check-in level when the lead decides to: open the ratchet.yml PR with a history entry (an ADR for any downgrade), work through the switch checklist, and apply the GitHub side with setup-repo.sh. Use only when the lead asks to change mode, typically after a Ratchet status recommendation."
disable-model-invocation: true
---

# Mode switch

The tools recommend; **the lead decides**. This skill carries out a decision the lead has already made. If you were not told the target phase and level by the lead, stop and ask.

## 1. Confirm the target
Run `tools/ratchet-status.sh` and show the lead the current mode, the recommendation and any drift. Confirm:
- target phase and check-in level,
- the reason, in one sentence (it goes in the history),
- for a **downgrade** (lower phase or level): the ADR that justifies it. Write it first (`docs/adr/NNNN-*.md`) if it doesn't exist; CI refuses a downgrade without one.

## 2. The PR
```bash
git checkout develop && git pull && git checkout -b chore/mode-phase<P>-level<L>
```
Edit `ratchet.yml`: change `phase` and/or `checkin_level`, and **append** a history entry:
```yaml
  - { date: YYYY-MM-DD, phase: <P>, level: <L>, by: "@<lead>", why: "<reason>; see ADR-NNNN if downgrading" }
```
Open the PR. The `ratchet-status` check verifies the history entry (and the ADR for a downgrade) and labels it `hitl`. The lead merges it.

## 3. The switch checklist

| Switching to | Do |
|---|---|
| Phase 2 / Level 1 | `tools/setup-repo.sh <owner/repo> --level 1 --project`; install pre-commit hooks for everyone; delete long-lived branches; open the board (`ratchet-slice-prd` skill) |
| Level 2 | Fill in `.github/CODEOWNERS` (no placeholders); name the release owner in `ratchet.yml`; `tools/setup-repo.sh <owner/repo> --level 2 --deploy-key-bypass` (add `--merge-queue` if wanted); tell the deployer to use `RATCHET_LOG=none`; brief everyone on branch names and independent approval |
| Phase 3 | Archive the PRD (status line); turn on AI review for every PR and set `ai_review: true`; record the lint and vulnerability baselines; set `production: true` if real users depend on it; only then set up unattended agents (`unattended_agents: true`, and Level 2) |
| Staying in Phase 2 with real users | Not a mode switch, but the same PR route: `production: true`, AI review on every PR and `ai_review: true` (`phase-2-slicing.md` → *Staying in Phase 2*) |

Run `tools/setup-repo.sh --dry-run` first and show the lead what will change.

## 4. Verify and hand off
Run `tools/ratchet-status.sh` again: the new mode should show with no drift errors. Note the switch in `MANAGER_NOTES.md` → *Handoff* so every next session knows what changed.
