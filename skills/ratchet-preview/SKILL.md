---
name: ratchet-preview
description: "Start, refresh, list or tear down a preview environment for any branch (a swing, a slice, a release candidate) so SMEs, QA and the owner can use it before it merges. Never merges, tags or touches the live service. Use when someone needs to try a branch, and to clean up previews after a merge."
---

# Preview

Previews are open to every developer and agent. **Live deploys are not**: they belong to the designated deployer only, and there is deliberately no skill for them.

## Before you start
- You need the repo checked out on the preview host (never the live host), Docker with Compose, and bash.
- The project's preview settings: the compose project name and the app service (ask the owner, or look in `MANAGER_NOTES.md` → *Context*), and `RATCHET_PREVIEW_OVERRIDE` if the compose file publishes fixed host ports. The override file usually contains `ports: !reset []` plus a preview port.
- The branch must be pushed: previews build from `origin/<branch>`.
- Previews use synthetic data only.

## Start or refresh
```bash
tools/ratcheted-deploy.sh --preview <repo_dir> origin/<branch> <compose_project> <app_service>
```
It builds the branch in its own worktree and compose project (`<project>-preview-<branch>`), waits until it's healthy, and leaves it running. Running it again on the same branch refreshes it. If it fails, nothing is left running; report the error output.

Tell the reviewers which port it's on (shown at the end of the output) and which test users to sign in with (one per role, from the synthetic data).

## List running previews
```bash
docker compose ls --filter name=<compose_project>-preview-
```

## Tear down
```bash
tools/ratcheted-deploy.sh --preview-down <repo_dir> origin/<branch> <compose_project>
```
Tear a preview down when its branch merges, is archived, or hasn't been used for a few days. If the teardown reports a Docker error, report it; the worktree is kept so it can be retried.
