#!/usr/bin/env bash
# ratcheted-deploy.sh — the Deploy Ratchet (see playbooks/deploy-ratchet.md).
#
# Build and verify <target_ref> in an isolated worktree under a throwaway compose
# project; only if that passes, fast-forward main, cut the tag (the click), swap
# the live service, and log the click.
#
# Usage:
#   ratcheted-deploy.sh <repo_dir> <target_ref> <compose_project_name> <app_service> "<description>"
#   ratcheted-deploy.sh --preview      <repo_dir> <ref> <compose_project_name> <app_service>
#   ratcheted-deploy.sh --preview-down <repo_dir> <ref> <compose_project_name>
#
# Example:
#   ratcheted-deploy.sh /home/simon/clawd/repos/mvpting origin/develop mvpting app "pin trainer MCP fix"
#   ratcheted-deploy.sh --preview /home/simon/clawd/repos/mvpting origin/swing/a mvpting app
#
# --preview builds <ref> in its own worktree and compose project (<project>-preview-<ref>) and LEAVES IT
# RUNNING so SMEs and QA can use it before anything merges. Nothing is merged, tagged or deployed live.
# Give it host ports that don't clash with the live service via RATCHET_PREVIEW_OVERRIDE.
# --preview-down stops it and removes its worktree. Re-running --preview on the same ref refreshes it.
#
# Optional environment:
#   RATCHET_HEALTH_CMD       command run inside the container; must exit 0 (e.g. "curl -fsS localhost:8080/health")
#   RATCHET_SCAN             auto (default: scan if trivy is installed) | required | off
#   RATCHET_SCAN_SEVERITY    severities that fail the scan (default CRITICAL,HIGH)
#   RATCHET_STAGING_OVERRIDE extra compose file for the staging run only (e.g. to drop fixed host ports with `ports: !reset []`)
#   RATCHET_LOG              notes (default: append to MANAGER_NOTES.md, commit, push, back-merge to develop) | none
#   RATCHET_HEALTH_TRIES     health polls, 2s apart (default 15)
#   RATCHET_PREVIEW_OVERRIDE extra compose file for previews (defaults to RATCHET_STAGING_OVERRIDE)
#   RATCHET_STAGING_ENV_FILE env file for the isolated staging run (staging values, never live secrets); copied
#                            into the worktree as .env. Without it, the staging container has no .env.
#   RATCHET_CONTRACT         auto (default: check deploy/requirements.yml if the target has one) | off
#   RATCHET_DEPLOYER_OVERRIDE "<reason>": deploy even though this user@host isn't the deployer named in ratchet.yml.
#                            The override and its reason are written into the log entry and any failure record.
#   RATCHET_FAILURE_ISSUE    auto (default: open a GitHub issue labeled deploy-failure on exit 1 or 2, if gh works) | off
#   RATCHET_LOG_DIR          where every attempt is recorded locally (default ~/.ratchet/deploy-logs)
#
# Live deploys only run as the designated deployer: ratchet.yml's "deployer:" (user@host, comma-separated for a backup).
# Previews may be run by anyone.
#
# Exit codes:
#   0  ratcheted: verified in isolation, merged, tagged, live and healthy
#   1  isolated verification failed: nothing merged, nothing deployed, live untouched
#   2  merged and tagged, but the live swap is unhealthy: MANUAL INTERVENTION REQUIRED
#   3  preflight failed: nothing touched

set -euo pipefail

ACTION="deploy"
case "${1:-}" in
  --preview)      ACTION="preview";      shift ;;
  --preview-down) ACTION="preview-down"; shift ;;
esac

REPO_DIR="${1:?repo dir required}"
TARGET_REF="${2:?target ref required (e.g. origin/develop)}"
COMPOSE_PROJECT="${3:?compose project name required}"
APP_SERVICE="${4:-}"
DESC="${5:-}"
[ "$ACTION" = "preview-down" ] || [ -n "$APP_SERVICE" ] || { echo "app service name required" >&2; exit 3; }
[ "$ACTION" != "deploy" ] || [ -n "$DESC" ] || { echo "short description required for the tag" >&2; exit 3; }

RATCHET_HEALTH_CMD="${RATCHET_HEALTH_CMD:-}"
RATCHET_SCAN="${RATCHET_SCAN:-auto}"
RATCHET_SCAN_SEVERITY="${RATCHET_SCAN_SEVERITY:-CRITICAL,HIGH}"
RATCHET_STAGING_OVERRIDE="${RATCHET_STAGING_OVERRIDE:-}"
RATCHET_LOG="${RATCHET_LOG:-notes}"
RATCHET_HEALTH_TRIES="${RATCHET_HEALTH_TRIES:-15}"
RATCHET_STAGING_ENV_FILE="${RATCHET_STAGING_ENV_FILE:-}"
RATCHET_CONTRACT="${RATCHET_CONTRACT:-auto}"
RATCHET_DEPLOYER_OVERRIDE="${RATCHET_DEPLOYER_OVERRIDE:-}"
RATCHET_FAILURE_ISSUE="${RATCHET_FAILURE_ISSUE:-auto}"
RATCHET_LOG_DIR="${RATCHET_LOG_DIR:-$HOME/.ratchet/deploy-logs}"

REPO_DIR="$(cd "$REPO_DIR" && pwd)"
REPO_NAME="$(basename "$REPO_DIR")"
TS="$(date -u +%Y.%m.%d)"
SLUG="$(printf '%s' "$DESC" | tr ' ' '-' | tr -cd 'a-zA-Z0-9-' | cut -c1-40)"
TAG="v${TS}-${SLUG}"
WORKTREE_DIR="${TMPDIR:-/tmp}/ratchet-worktrees/${REPO_NAME}-$(date +%s)"
STAGING_PROJECT="${COMPOSE_PROJECT}-ratchetcheck"
COMPOSE_OVERRIDE="$RATCHET_STAGING_OVERRIDE"
SCAN_IMAGE=""
SCANNED="no"
KEEP_RUNNING=0

if [ "$ACTION" != "deploy" ]; then
  REF_SLUG="$(printf '%s' "${TARGET_REF#origin/}" | tr '[:upper:]' '[:lower:]' | tr '/' '-' | tr -cd 'a-z0-9-' | cut -c1-30)"
  STAGING_PROJECT="${COMPOSE_PROJECT}-preview-${REF_SLUG}"
  WORKTREE_DIR="${TMPDIR:-/tmp}/ratchet-previews/${REPO_NAME}-${REF_SLUG}"
  COMPOSE_OVERRIDE="${RATCHET_PREVIEW_OVERRIDE:-$RATCHET_STAGING_OVERRIDE}"
fi

ME="$(id -un 2>/dev/null || echo unknown)@$(hostname -s 2>/dev/null || hostname 2>/dev/null || echo unknown)"
OVERRIDE_NOTE=""
CURRENT_STEP="preflight"
RECORDING=0

# Every live-deploy attempt's output is kept, so a failure can be recorded with its evidence.
RUN_LOG=""
if [ "$ACTION" = "deploy" ]; then
  RUN_LOG="$(mktemp "${TMPDIR:-/tmp}/ratchet-deploy.XXXXXX")"
  exec > >(tee -a "$RUN_LOG") 2>&1
fi

say()  { CURRENT_STEP="$*"; printf '\n=== %s ===\n' "$*"; }

gh_ok() { command -v gh >/dev/null 2>&1 && (cd "$REPO_DIR" && gh auth status >/dev/null 2>&1); }

# record_attempt <exit code> <message> — every live-deploy outcome goes to the local log; failures (1, 2) also
# become a GitHub issue, because "if it isn't in the repo, it doesn't exist" applies to failed deploys too.
record_attempt() {
  local code="$1" msg="$2" when line file title body
  [ "$ACTION" = "deploy" ] || return 0
  when="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  line="$when exit=$code repo=$REPO_NAME ref=$TARGET_REF tag=$TAG by=$ME step=\"$CURRENT_STEP\"${OVERRIDE_NOTE:+ override=\"$RATCHET_DEPLOYER_OVERRIDE\"} msg=\"$msg\""
  mkdir -p "$RATCHET_LOG_DIR" 2>/dev/null && printf '%s\n' "$line" >> "$RATCHET_LOG_DIR/$REPO_NAME.log" || true
  if { [ "$code" = 1 ] || [ "$code" = 2 ]; } && [ "$RATCHET_FAILURE_ISSUE" = "auto" ] && gh_ok; then
    title="Deploy failed (exit $code): $TARGET_REF — $CURRENT_STEP"
    file="$(mktemp)"
    {
      echo "**Deploy ratchet failure** — recorded automatically by \`ratcheted-deploy.sh\`."
      echo
      echo "| | |"; echo "|---|---|"
      echo "| Exit | $code ($([ "$code" = 1 ] && echo 'verification failed: nothing merged, nothing deployed' || echo 'merged and tagged, live swap unhealthy: MANUAL INTERVENTION'))|"
      echo "| Target | \`$TARGET_REF\` |"; echo "| Tag | \`$TAG\`$([ "$code" = 1 ] && echo ' (not created)') |"
      echo "| Step | $CURRENT_STEP |"; echo "| By | $ME |"; echo "| When | $when |"
      [ -n "$OVERRIDE_NOTE" ] && echo "| Deployer override | $RATCHET_DEPLOYER_OVERRIDE |"
      echo; echo "**What failed:** $msg"; echo
      echo "<details><summary>Last 40 lines of output</summary>"; echo; echo '```'
      [ -f "$RUN_LOG" ] && tail -n 40 "$RUN_LOG" | sed -E 's/((PASSWORD|SECRET|TOKEN|KEY)[A-Z_]*[=:][[:space:]]*)[^[:space:]]+/\1[redacted]/gI'
      echo '```'; echo "</details>"; echo
      echo "Feed this into the next retro (\`ratchet-retro\`)."
    } > "$file"
    (cd "$REPO_DIR" && gh label create deploy-failure --color B60205 --description "A deploy ratchet attempt failed" --force >/dev/null 2>&1 || true
     gh issue create --title "$title" --body-file "$file" --label deploy-failure >/dev/null 2>&1 \
       && echo "Recorded as a GitHub issue labeled deploy-failure." \
       || echo "WARNING: couldn't open the deploy-failure issue; the attempt is in $RATCHET_LOG_DIR/$REPO_NAME.log")
    rm -f "$file"
  fi
}

MERGED=0
# Anything that dies unexpectedly is recorded too: as exit 1 before main moved, as exit 2 after.
on_err() {
  local rc="$1"
  if [ "$RECORDING" = 0 ] && [ "$ACTION" = "deploy" ]; then
    RECORDING=1
    record_attempt "$([ "$MERGED" = 1 ] && echo 2 || echo 1)" "unexpected error (exit $rc) during: $CURRENT_STEP"
  fi
}
trap 'on_err $?' ERR

fail() {
  local code="$1"; shift
  printf '\nRATCHET FAILED (exit %s): %s\n' "$code" "$*" >&2
  if [ "$RECORDING" = 0 ]; then RECORDING=1; record_attempt "$code" "$*"; fi
  exit "$code"
}

staging_compose() {
  local files=()
  if [ -n "$COMPOSE_OVERRIDE" ]; then
    # Default compose file(s) first, then the override.
    for f in compose.yaml compose.yml docker-compose.yaml docker-compose.yml; do
      if [ -f "$WORKTREE_DIR/$f" ]; then files+=(-f "$WORKTREE_DIR/$f"); break; fi
    done
    files+=(-f "$COMPOSE_OVERRIDE")
  fi
  (cd "$WORKTREE_DIR" && docker compose -p "$STAGING_PROJECT" "${files[@]}" "$@")
}

cleanup() {
  [ "$KEEP_RUNNING" = "1" ] && return 0
  if [ -d "$WORKTREE_DIR" ]; then
    staging_compose down -v --remove-orphans >/dev/null 2>&1 || true
    git -C "$REPO_DIR" worktree remove --force "$WORKTREE_DIR" >/dev/null 2>&1 || true
  fi
  if [ -n "$SCAN_IMAGE" ]; then docker rmi "$SCAN_IMAGE" >/dev/null 2>&1 || true; fi
}
trap cleanup EXIT

# wait_healthy <compose runner function> <project label>
# Healthy = container running, AND Docker healthcheck "healthy" if one is defined,
# AND RATCHET_HEALTH_CMD exits 0 if set.
wait_healthy() {
  local runner="$1" label="$2" cid status health i
  for i in $(seq 1 "$RATCHET_HEALTH_TRIES"); do
    sleep 2
    cid="$($runner ps -q "$APP_SERVICE" 2>/dev/null | head -n1 || true)"
    [ -n "$cid" ] || continue
    status="$(docker inspect -f '{{.State.Status}}' "$cid" 2>/dev/null || echo missing)"
    health="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$cid" 2>/dev/null || echo none)"
    if [ "$status" != "running" ] || [ "$health" = "starting" ]; then continue; fi
    if [ "$health" = "unhealthy" ]; then echo "$label: Docker healthcheck reports unhealthy."; return 1; fi
    if [ -n "$RATCHET_HEALTH_CMD" ]; then
      if $runner exec -T "$APP_SERVICE" sh -c "$RATCHET_HEALTH_CMD"; then return 0; fi
      continue
    fi
    return 0
  done
  echo "$label: not healthy after $RATCHET_HEALTH_TRIES checks (last status: ${status:-none}, health: ${health:-none})."
  return 1
}

live_compose() { (cd "$REPO_DIR" && docker compose -p "$COMPOSE_PROJECT" "$@"); }

# --- The contract: deploy/requirements.yml ----------------------------------------------------------
CONTRACT=""
# contract_list <key>: the "- NAME" items under a top-level key (config, secrets)
contract_list() {
  awk -v want="$1:" '
    { sub(/\r$/, "") }
    /^[A-Za-z_][A-Za-z0-9_]*:/ { sec = $1 }
    sec == want && /^[[:space:]]+-[[:space:]]*[A-Za-z_][A-Za-z0-9_]*/ { sub(/^[[:space:]]+-[[:space:]]*/, ""); sub(/[[:space:]#].*$/, ""); print }
  ' "$CONTRACT"
}
# contract_service <key>: a scalar under "service:" (port, health)
contract_service() {
  awk -v want="$1" '
    { sub(/\r$/, "") }
    /^[A-Za-z_][A-Za-z0-9_]*:/ { sec = $1 }
    sec == "service:" && $1 == want":" { v = $2; gsub(/["#].*$|"/, "", v); print v; exit }
  ' "$CONTRACT"
}
contract_names() { { contract_list config; contract_list secrets; } | sort -u | tr '\n' ' '; }

# target_live_config: the TARGET's compose definition, resolved against the LIVE host's env files and secrets
target_live_config() {
  local f cf=""
  for f in compose.yaml compose.yml docker-compose.yaml docker-compose.yml; do [ -f "$WORKTREE_DIR/$f" ] && { cf="$WORKTREE_DIR/$f"; break; }; done
  [ -n "$cf" ] || return 1
  docker compose -p "$COMPOSE_PROJECT" --project-directory "$REPO_DIR" -f "$cf" config 2>/dev/null
}

# --- Who may deploy: ratchet.yml "deployer:" ------------------------------------------------------
check_deployer() {
  local decl d ok=0
  decl="$(tr -d '\r' < "$REPO_DIR/ratchet.yml" 2>/dev/null | sed -n -E 's/^deployer:[[:space:]]*"?([^"#]*[^"#[:space:]])"?.*/\1/p' | head -n1)"
  case "$decl" in ""|DEPLOYER|none|TBD) decl="" ;; esac
  if [ -n "$decl" ]; then
    IFS=',' read -r -a list <<< "$decl"
    for d in "${list[@]}"; do d="$(echo "$d" | tr -d '[:space:]')"; [ "$d" = "$ME" ] && ok=1; done
  fi
  if [ "$ok" = 1 ]; then echo "Deployer: $ME (named in ratchet.yml)"; return 0; fi
  if [ -n "$RATCHET_DEPLOYER_OVERRIDE" ]; then
    OVERRIDE_NOTE=" — deployer override by $ME: $RATCHET_DEPLOYER_OVERRIDE"
    echo "WARNING: $ME is not the designated deployer (${decl:-none named}). Proceeding on override: $RATCHET_DEPLOYER_OVERRIDE"
    echo "         The override is recorded in the log entry."
    return 0
  fi
  if [ -z "$decl" ]; then
    fail 3 "ratchet.yml names no deployer. Set deployer: \"<user>@<host>\" (the one identity allowed to deploy live), or set RATCHET_DEPLOYER_OVERRIDE=\"<reason>\"."
  fi
  fail 3 "this is $ME, but ratchet.yml names $decl as the only deployer. Live deploys belong to the designated deployer; previews (--preview) are open to anyone."
}

# ---------------------------------------------------------------------------
say "PREFLIGHT"
command -v git >/dev/null    || fail 3 "git not found"
command -v docker >/dev/null || fail 3 "docker not found"
docker compose version >/dev/null 2>&1 || fail 3 "docker compose plugin not found"
git -C "$REPO_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail 3 "$REPO_DIR is not a git repository"

# --- Previews: build and leave running; never merge, tag or touch live ------------------------------
if [ "$ACTION" = "preview-down" ]; then
  say "PREVIEW DOWN: $STAGING_PROJECT"
  KEEP_RUNNING=1
  DOWN_OK=1
  if [ -d "$WORKTREE_DIR" ]; then
    staging_compose down -v --remove-orphans || DOWN_OK=0
    [ "$DOWN_OK" = "1" ] && { git -C "$REPO_DIR" worktree remove --force "$WORKTREE_DIR" || true; }
  else
    docker compose -p "$STAGING_PROJECT" down -v --remove-orphans || DOWN_OK=0
  fi
  [ "$DOWN_OK" = "1" ] || fail 1 "could not stop preview $STAGING_PROJECT (see the Docker error above); its worktree was kept."
  echo "Preview $STAGING_PROJECT removed."
  exit 0
fi

if [ "$ACTION" = "preview" ]; then
  say "PREVIEW: $TARGET_REF as $STAGING_PROJECT"
  git -C "$REPO_DIR" fetch origin --tags --prune
  git -C "$REPO_DIR" rev-parse --verify -q "$TARGET_REF^{commit}" >/dev/null || fail 3 "ref $TARGET_REF not found"
  if [ -d "$WORKTREE_DIR" ]; then
    echo "Refreshing the existing preview."
    staging_compose down -v --remove-orphans >/dev/null 2>&1 || true
    git -C "$REPO_DIR" worktree remove --force "$WORKTREE_DIR"
  fi
  mkdir -p "$(dirname "$WORKTREE_DIR")"
  git -C "$REPO_DIR" worktree add --detach "$WORKTREE_DIR" "$TARGET_REF"
  staging_compose build "$APP_SERVICE" || fail 1 "preview build failed; nothing left running."
  staging_compose up -d "$APP_SERVICE" || fail 1 "preview start failed; nothing left running."
  wait_healthy staging_compose "preview" || fail 1 "preview is not healthy; torn down."
  KEEP_RUNNING=1
  echo
  staging_compose ps
  cat <<EOF

PREVIEW RUNNING: $TARGET_REF @ $(git -C "$REPO_DIR" rev-parse --short "$TARGET_REF") as compose project $STAGING_PROJECT.
  Nothing was merged, tagged or deployed live. Share the published port above with reviewers.
  Tear down when the branch merges or is archived:
    $0 --preview-down "$REPO_DIR" "$TARGET_REF" "$COMPOSE_PROJECT"
EOF
  exit 0
fi
check_deployer
[ -z "$(git -C "$REPO_DIR" status --porcelain)" ] || fail 3 "working tree in $REPO_DIR is not clean; the live checkout must have no local changes"

case "$RATCHET_SCAN" in
  off) echo "Image scan: off" ;;
  required) command -v trivy >/dev/null || fail 3 "RATCHET_SCAN=required but trivy is not installed" ;;
  auto) if command -v trivy >/dev/null; then RATCHET_SCAN=required; else echo "WARNING: trivy not installed; image scan skipped (set RATCHET_SCAN=required to enforce)."; RATCHET_SCAN=off; fi ;;
  *) fail 3 "RATCHET_SCAN must be auto, required or off" ;;
esac

git -C "$REPO_DIR" fetch origin --tags --prune
git -C "$REPO_DIR" rev-parse --verify -q "$TARGET_REF^{commit}" >/dev/null || fail 3 "target ref $TARGET_REF not found"
if git -C "$REPO_DIR" rev-parse --verify -q "refs/tags/$TAG" >/dev/null; then
  fail 3 "tag $TAG already exists; use a different description"
fi
if git -C "$REPO_DIR" rev-parse --verify -q origin/main >/dev/null; then
  git -C "$REPO_DIR" merge-base --is-ancestor origin/main "$TARGET_REF" \
    || fail 3 "origin/main has commits that $TARGET_REF lacks; a fast-forward is impossible. Merge main into the target first."
fi

# ---------------------------------------------------------------------------
say "STEP 1: isolated worktree at $TARGET_REF"
mkdir -p "$(dirname "$WORKTREE_DIR")"
git -C "$REPO_DIR" worktree add --detach "$WORKTREE_DIR" "$TARGET_REF"
if [ -n "$RATCHET_STAGING_ENV_FILE" ]; then
  [ -f "$RATCHET_STAGING_ENV_FILE" ] || fail 3 "RATCHET_STAGING_ENV_FILE $RATCHET_STAGING_ENV_FILE not found"
  cp "$RATCHET_STAGING_ENV_FILE" "$WORKTREE_DIR/.env"
  echo "Staging env: $RATCHET_STAGING_ENV_FILE"
fi
if [ "$RATCHET_CONTRACT" != "off" ] && [ -f "$WORKTREE_DIR/deploy/requirements.yml" ]; then
  CONTRACT="$WORKTREE_DIR/deploy/requirements.yml"
  echo "Contract: deploy/requirements.yml — names: $(contract_names)"
  if [ -z "$RATCHET_HEALTH_CMD" ]; then
    C_PORT="$(contract_service port)"; C_HEALTH="$(contract_service health)"
    if [ -n "$C_PORT" ] && [ -n "$C_HEALTH" ]; then
      RATCHET_HEALTH_CMD="if command -v curl >/dev/null 2>&1; then curl -fsS http://127.0.0.1:${C_PORT}${C_HEALTH} >/dev/null; elif command -v wget >/dev/null 2>&1; then wget -qO- http://127.0.0.1:${C_PORT}${C_HEALTH} >/dev/null; else echo 'no curl or wget in the image: contract health endpoint not checked' >&2; fi"
      echo "Health check from the contract: GET :${C_PORT}${C_HEALTH} (staging and live)"
    fi
  fi
else
  echo "Contract: none (deploy/requirements.yml not in $TARGET_REF, or RATCHET_CONTRACT=off)"
fi

# ---------------------------------------------------------------------------
say "STEP 2: build + verify in isolation (project $STAGING_PROJECT, no live impact)"
staging_compose build "$APP_SERVICE" || fail 1 "staging build failed. Nothing merged, nothing deployed. Live instance untouched."
staging_compose up -d "$APP_SERVICE" || fail 1 "staging start failed. Nothing merged, nothing deployed. Live instance untouched."

wait_healthy staging_compose "staging" \
  || fail 1 "staging health check failed. Nothing merged, nothing deployed. Live instance untouched."

if [ "$RATCHET_SCAN" = "required" ]; then
  STAGING_CID="$(staging_compose ps -q "$APP_SERVICE" | head -n1)"
  STAGING_IMAGE_ID="$(docker inspect -f '{{.Image}}' "$STAGING_CID")"
  SCAN_IMAGE="ratchetcheck/${REPO_NAME,,}-${APP_SERVICE,,}:$(date +%s)"
  docker tag "$STAGING_IMAGE_ID" "$SCAN_IMAGE"
  IGNORE_ARGS=()
  [ -f "$WORKTREE_DIR/.trivyignore" ] && IGNORE_ARGS=(--ignorefile "$WORKTREE_DIR/.trivyignore")
  echo "Scanning $SCAN_IMAGE for $RATCHET_SCAN_SEVERITY ..."
  trivy image --quiet --exit-code 1 --ignore-unfixed --severity "$RATCHET_SCAN_SEVERITY" "${IGNORE_ARGS[@]}" "$SCAN_IMAGE" \
    || fail 1 "image scan found $RATCHET_SCAN_SEVERITY vulnerabilities. Nothing merged, nothing deployed. Fix them or record an exception in docs/security-exceptions.md + .trivyignore."
  SCANNED="yes"
fi

if [ -n "$CONTRACT" ]; then
  NAMES="$(contract_names)"
  if [ -n "${NAMES// /}" ]; then
    # 1. The staging container really receives every name (env var or Docker secret file).
    # shellcheck disable=SC2086
    MISSING="$(staging_compose exec -T "$APP_SERVICE" sh -c 'for n in "$@"; do [ -n "$(printenv "$n")" ] || [ -e "/run/secrets/$n" ] || printf "%s " "$n"; done' sh $NAMES 2>/dev/null || echo "?")"
    [ -z "${MISSING// /}" ] || fail 1 "contract not met in staging: missing ${MISSING}(deploy/requirements.yml). Provide staging values via RATCHET_STAGING_ENV_FILE. Nothing merged, nothing deployed."
    # 2. The live host provides every name for the target's compose definition (checked before anything merges).
    LIVE_CFG="$(target_live_config || true)"
    LIVE_MISSING=""
    for n in $NAMES; do printf '%s' "$LIVE_CFG" | grep -qE "(^|[[:space:]-])${n}(:|=|$)" || LIVE_MISSING="$LIVE_MISSING$n "; done
    [ -z "${LIVE_MISSING// /}" ] || fail 1 "contract not met on the live host: the target's compose config doesn't provide ${LIVE_MISSING}(deploy/requirements.yml). Infra first: provide them, then re-run. Nothing merged, nothing deployed."
    echo "Contract met in staging and on the live host: $NAMES"
  fi
fi

staging_compose down -v --remove-orphans >/dev/null 2>&1 || true

# ---------------------------------------------------------------------------
say "STEP 3: verified — fast-forward main and cut the tag $TAG (the click)"
git -C "$REPO_DIR" checkout main
if git -C "$REPO_DIR" rev-parse --verify -q origin/main >/dev/null; then
  git -C "$REPO_DIR" merge --ff-only origin/main
fi
git -C "$REPO_DIR" merge --ff-only "$TARGET_REF"
git -C "$REPO_DIR" tag -a "$TAG" -m "${DESC}${OVERRIDE_NOTE}"
if ! git -C "$REPO_DIR" push origin main || ! git -C "$REPO_DIR" push origin "$TAG"; then
  # Undo locally so "nothing merged" stays true; whatever reached the remote is reported.
  git -C "$REPO_DIR" tag -d "$TAG" >/dev/null 2>&1 || true
  git -C "$REPO_DIR" reset --hard origin/main >/dev/null 2>&1 || true
  fail 1 "pushing main or the tag was refused (branch rules? the deployer's key needs a bypass on main: setup-repo.sh --deploy-key-bypass). Local main was reset; nothing deployed. Check whether the tag reached the remote."
fi
MERGED=1

# ---------------------------------------------------------------------------
say "STEP 4: swap the live service"
PREV_CID="$(live_compose ps -q "$APP_SERVICE" 2>/dev/null | head -n1 || true)"
PREV_IMAGE=""
[ -n "$PREV_CID" ] && PREV_IMAGE="$(docker inspect -f '{{.Image}}' "$PREV_CID" 2>/dev/null || true)"

live_compose build "$APP_SERVICE"
live_compose up -d "$APP_SERVICE"

if ! wait_healthy live_compose "live"; then
  ROLLBACK_REF=""
  if [ -n "$PREV_IMAGE" ]; then
    ROLLBACK_REF="${REPO_NAME,,}-${APP_SERVICE,,}:rollback-${TS}"
    docker tag "$PREV_IMAGE" "$ROLLBACK_REF" 2>/dev/null || ROLLBACK_REF=""
  fi
  cat >&2 <<EOF

LIVE SWAP UNHEALTHY — MANUAL INTERVENTION REQUIRED (Deploy Ratchet rule 4: no automatic rollback).
  Code is safe: main is at $TARGET_REF and tagged $TAG.
  The live service is running the new build and failing its health check.
  Previous image: ${PREV_IMAGE:-unknown}${ROLLBACK_REF:+ (tagged $ROLLBACK_REF)}
  Decide deliberately: fix forward with a new ratchet, or point the service at the previous image and restart it.
EOF
  record_attempt 2 "live swap unhealthy after merge and tag; previous image ${PREV_IMAGE:-unknown}${ROLLBACK_REF:+ tagged $ROLLBACK_REF}"
  exit 2
fi

# ---------------------------------------------------------------------------
say "STEP 5: communicate the click"
SCAN_NOTE=""
[ "$SCANNED" = "yes" ] && SCAN_NOTE=", image scanned (${RATCHET_SCAN_SEVERITY} clean)"
CONTRACT_NOTE=""
[ -n "$CONTRACT" ] && CONTRACT_NOTE=", contract met"
ENTRY="- **$(date -u +%Y-%m-%d) — ${DESC}:** Ratcheted into ${REPO_NAME} — tag \`${TAG}\`, built and verified in isolation${SCAN_NOTE}${CONTRACT_NOTE}, deployed and verified live by ${ME}${OVERRIDE_NOTE}."

if [ "$RATCHET_LOG" = "notes" ] && [ -f "$REPO_DIR/MANAGER_NOTES.md" ]; then
  NOTES="$REPO_DIR/MANAGER_NOTES.md"
  # Append the entry at the end of the "## Ratcheted" section (or the end of the file if there is none).
  awk -v entry="$ENTRY" '
    in_sec && /^## / && !done { print entry; print ""; done = 1; in_sec = 0 }
    /^## Ratcheted[[:space:]]*$/ { in_sec = 1 }
    { print }
    END { if (!done) { print ""; print entry } }
  ' "$NOTES" > "$NOTES.tmp" && mv "$NOTES.tmp" "$NOTES"

  git -C "$REPO_DIR" add MANAGER_NOTES.md
  # SKIP: the project's pre-commit config forbids commits to main; this log commit is the one sanctioned exception.
  SKIP=no-commit-to-branch,ratchet-branch git -C "$REPO_DIR" commit -m "docs(ratchet): log ${TAG} deploy" >/dev/null
  if ! git -C "$REPO_DIR" push origin main; then
    echo "WARNING: the ratchet log commit couldn't be pushed to main (branch rules?). The deploy itself succeeded and the tag is pushed." >&2
    echo "         Push it from an account that may bypass the rules, or use RATCHET_LOG=none and log the click on the release." >&2
  fi

else
  echo "Ratchet log entry (RATCHET_LOG=$RATCHET_LOG; record it on the issue / release):"
  echo "$ENTRY"
fi

# GitFlow back-merge: main → develop, always by PR when gh works, so the deployer never needs write access to
# develop and the back-merge has a review trail. It must be merged with a MERGE COMMIT, never squashed.
say "STEP 6: back-merge main into develop"
if git -C "$REPO_DIR" rev-parse --verify -q origin/develop >/dev/null; then
  git -C "$REPO_DIR" fetch origin >/dev/null 2>&1 || true
  if git -C "$REPO_DIR" merge-base --is-ancestor origin/main origin/develop 2>/dev/null; then
    echo "develop already contains main; no back-merge needed."
  elif gh_ok; then
    BODY="Back-merge after deploying \`$TAG\`. **Merge with a merge commit, not squash**: the next release needs main to stay an ancestor of develop."
    if (cd "$REPO_DIR" && { gh pr create --base develop --head main --title "chore: back-merge $TAG into develop" --body "$BODY" --label hitl 2>/dev/null \
          || gh pr create --base develop --head main --title "chore: back-merge $TAG into develop" --body "$BODY"; }); then
      echo "Back-merge PR opened (main → develop)."
    else
      echo "WARNING: couldn't open the back-merge PR (one may already be open). Open main → develop by hand; merge commit, not squash." >&2
    fi
  else
    echo "NOTE: gh isn't available. Open a PR from main into develop (merge commit, not squash) so the branches don't diverge." >&2
  fi
fi

record_attempt 0 "deployed"

echo
echo "DONE. Ratcheted $TAG — built and verified in isolation, merged, tagged, deployed, verified live."
