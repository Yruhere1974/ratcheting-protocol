# The Deploy Ratchet (Isolated Verification)

The tag is the click for *code*. For anything deployed to a running service, the click only counts once it has been verified in isolation first. Never build-test against a live, in-use instance.

## The rules

1. **One Deployer Per Host**: Many agents may push commits to GitHub; that's the shared record, and GitFlow reconciles it. Only one designated agent or person deploys to any given live host or service. Others land code on the branch; they do not touch the running container, process or environment directly. The deployer is named in `ratchet.yml` as `deployer: "<user>@<host>"` (comma-separated for a named backup), and **the script refuses a live deploy from anyone else**. In an emergency, `RATCHET_DEPLOYER_OVERRIDE="<reason>"` lets someone else deploy; the override and its reason go into the tag message, the log entry and any failure record.
2. **Isolated Build-Verify Before Merge**: Before merging a target ref into `main`, build and run it in an isolated worktree under a throwaway project name, never against the real environment (and with staging values, `RATCHET_STAGING_ENV_FILE`, never live secrets). Verification includes the health check, a vulnerability scan of the built image where configured, and **the contract**: if the target has `deploy/requirements.yml`, every config and secret name must reach the staging container, and the live host must provide every name for the target's compose definition. The contract's health endpoint becomes the health check when none is set. Only if all pass does the merge (and the tag) happen.
3. **Merge-and-Tag, Then Swap**: The live swap happens strictly *after* the merge and tag, never before. If verification fails, nothing is merged and nothing is deployed; the previous click stands.
4. **Fail Loud, Don't Auto-Repair Blindly**: If the live swap comes up unhealthy after a clean merge, flag it for manual intervention. Do not silently force an automatic rollback deploy. The code is already safe in git; the live environment is a separate, deliberate decision.
5. **Every Attempt Gets Communicated**: A successful deploy ratchet ends with an entry in `MANAGER_NOTES.md`, committed and pushed, stating what was ratcheted, into what, by whom, and that it was verified live. **Failures are recorded too**: every attempt goes to a local log (`~/.ratchet/deploy-logs/<repo>.log`), and exit 1 or 2 opens a GitHub issue labeled `deploy-failure` with the step, the message and the last 40 lines of output (likely secrets redacted), so retros can see them.
6. **The Deployer Never Writes to `develop`**: after a deploy, the back-merge of `main` into `develop` is opened as a **PR** (labeled `hitl`, merged with a merge commit, never squashed). The deployer's key only ever needs to move `main`: `setup-repo.sh --deploy-key-bypass` grants exactly that.

## Previews (not a deploy)

`--preview` builds any ref in its own worktree and compose project (`<project>-preview-<ref>`) and **leaves it running**, so SMEs, QA and the owner can use a swing, slice or release candidate before it merges. It never merges, tags, logs or touches the live service.

```
tools/ratcheted-deploy.sh --preview      <repo_dir> <ref> <compose_project_name> <app_service>
tools/ratcheted-deploy.sh --preview-down <repo_dir> <ref> <compose_project_name>
```

- Previews run on the development or preview host, never the live host. Any developer or agent may run them; the one-deployer rule covers live hosts only.
- Set host ports that don't clash with anything else through `RATCHET_PREVIEW_OVERRIDE` (a compose override file). One preview per ref; re-running refreshes it.
- Previews use synthetic data only.
- Tear a preview down when its branch merges or is archived.

## Reference implementation

```
tools/ratcheted-deploy.sh <repo_dir> <target_ref> <compose_project_name> <app_service> "<description>"
```

Which `<target_ref>` to deploy depends on the check-in level (`checkin-levels.md`):

| Level | Normal release | Hotfix |
|---|---|---|
| 0–1 | `origin/develop` | `origin/hotfix/<slug>` |
| 2 | `origin/release/<yyyy.mm.dd>` | `origin/hotfix/<slug>` |

The script fast-forwards `main` to the target, so `main` must already be an ancestor of it. That holds as long as every release and hotfix is merged back into `develop` with a merge commit.

Optional environment variables:

| Variable | Effect |
|---|---|
| `RATCHET_HEALTH_CMD` | Command run inside the staging container (e.g. `curl -fsS http://localhost:8080/health`). Must exit 0. Without it, the check is "container running, and healthy if it defines a Docker healthcheck". |
| `RATCHET_SCAN` | `required` (default if `trivy` is installed): scan the staging image and fail on findings. `off`: skip. |
| `RATCHET_SCAN_SEVERITY` | Severities that fail the scan. Default `CRITICAL,HIGH`. Accepted exceptions go in `.trivyignore`, referenced from `docs/security-exceptions.md`. |
| `RATCHET_LOG` | `notes` (default): append to `MANAGER_NOTES.md`, commit, push, and merge `main` back into `develop`. `none`: print the entry only (team mode, where the release owner logs). |
| `RATCHET_STAGING_OVERRIDE` | Extra compose file used only for the staging run. Use it when the service publishes fixed host ports that would clash with the live instance, e.g. `ports: !reset []` (Compose 2.24+). |
| `RATCHET_HEALTH_TRIES` | Number of health polls, 2 seconds apart. Default 15. |
| `RATCHET_STAGING_ENV_FILE` | Env file with **staging** values, copied into the staging worktree as `.env`. Without it, the staging container has no `.env` (the live one isn't copied). |
| `RATCHET_CONTRACT` | `auto` (default): check `deploy/requirements.yml` if the target has one. `off`: skip. |
| `RATCHET_DEPLOYER_OVERRIDE` | `"<reason>"`: deploy although this `user@host` isn't `deployer:` in `ratchet.yml`. Recorded everywhere. |
| `RATCHET_FAILURE_ISSUE` | `auto` (default): open a `deploy-failure` issue on exit 1 or 2 when `gh` works. `off`: local log only. |
| `RATCHET_LOG_DIR` | Where every attempt is logged locally. Default `~/.ratchet/deploy-logs`. |
| `RATCHET_PREVIEW_OVERRIDE` | Compose override file for `--preview` runs (ports, preview-only settings). Defaults to `RATCHET_STAGING_OVERRIDE`. |

Requirements on the deploy host: bash 4+, git, Docker with the Compose plugin, and optionally Trivy. The live checkout must be clean. With branch protection on `main`, the deployer needs bypass permission (see `scaling-team.md`).

Exit codes: `0` ratcheted and live; `1` verification failed (build, health, scan, contract, or a refused push), nothing merged or deployed; `2` merged and tagged, but the live swap is unhealthy and needs manual intervention; `3` preflight failed (not the designated deployer, dirty tree, tag already exists, missing tools).

Any agent enforcing the Deploy Ratchet uses this script, or an equivalent that implements the same five rules, not a one-off per project.
