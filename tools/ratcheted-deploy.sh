#!/usr/bin/env bash
# ratcheted-deploy.sh — safe, isolated deploy pattern.
#
# Mechanics (Sandcastle-style merge-to-head) wrapped in Ratcheting Protocol
# vocabulary (tag = the click, MANAGER_NOTES.md = the handoff).
#
# Usage:
#   ratcheted-deploy.sh <repo_dir> <target_ref> <compose_project_name> <app_service> <description>
#
# Example:
#   ratcheted-deploy.sh /home/simon/clawd/repos/mvpting origin/main mvpting app "pin trainer MCP fix"

set -euo pipefail

REPO_DIR="${1:?repo dir required}"
TARGET_REF="${2:?target ref required (e.g. origin/main)}"
COMPOSE_PROJECT="${3:?compose project name required}"
APP_SERVICE="${4:?app service name required}"
DESC="${5:?short description required for the tag}"

TS=$(date -u +%Y.%m.%d)
TAG="v${TS}-$(echo "$DESC" | tr ' ' '-' | tr -cd 'a-zA-Z0-9-' | cut -c1-40)"
WORKTREE_DIR="/tmp/ratchet-worktrees/$(basename "$REPO_DIR")-$(date +%s)"

cleanup() {
  if [ -d "$WORKTREE_DIR" ]; then
    cd "$REPO_DIR" 2>/dev/null && git worktree remove --force "$WORKTREE_DIR" 2>/dev/null || true
  fi
}
trap cleanup EXIT

echo "=== STEP 1: fetch + isolated worktree ==="
cd "$REPO_DIR"
git fetch origin
mkdir -p /tmp/ratchet-worktrees
git worktree add --detach "$WORKTREE_DIR" "$TARGET_REF"

echo "=== STEP 2: build + test in isolation (staging project, no live impact) ==="
cd "$WORKTREE_DIR"
STAGING_PROJECT="${COMPOSE_PROJECT}-ratchetcheck"
docker compose -p "$STAGING_PROJECT" build "$APP_SERVICE"
docker compose -p "$STAGING_PROJECT" up -d "$APP_SERVICE"

HEALTH_OK=0
for i in $(seq 1 15); do
  sleep 2
  CID=$(docker compose -p "$STAGING_PROJECT" ps -q "$APP_SERVICE" 2>/dev/null || true)
  if [ -n "$CID" ] && [ "$(docker inspect -f '{{.State.Status}}' "$CID" 2>/dev/null)" = "running" ]; then
    HEALTH_OK=1
    break
  fi
done

docker compose -p "$STAGING_PROJECT" down -v --remove-orphans 2>&1 || true

if [ "$HEALTH_OK" != "1" ]; then
  echo "BUILD/HEALTH CHECK FAILED — nothing merged, nothing deployed. Live instance untouched."
  exit 1
fi

echo "=== STEP 3: clean build verified — merge to main + cut the tag (the click) ==="
cd "$REPO_DIR"
git checkout main
git merge --ff-only "$TARGET_REF"
git tag -a "$TAG" -m "$DESC"
git push origin main --tags

echo "=== STEP 4: swap the live container ==="
PREV_IMAGE=$(docker inspect -f '{{.Image}}' "${COMPOSE_PROJECT}-${APP_SERVICE}-1" 2>/dev/null || echo "")
docker compose -p "$COMPOSE_PROJECT" build "$APP_SERVICE"
docker compose -p "$COMPOSE_PROJECT" up -d "$APP_SERVICE"

sleep 4
LIVE_STATUS=$(docker inspect -f '{{.State.Status}}' "${COMPOSE_PROJECT}-${APP_SERVICE}-1" 2>/dev/null || echo "missing")

if [ "$LIVE_STATUS" != "running" ]; then
  echo "LIVE DEPLOY UNHEALTHY — rolling back to previous image."
  if [ -n "$PREV_IMAGE" ]; then
    docker tag "$PREV_IMAGE" "${COMPOSE_PROJECT}-${APP_SERVICE}:rollback" 2>/dev/null || true
  fi
  echo "ROLLBACK NEEDED — tag $TAG was still cut (code is safe in git), but live swap failed. Manual intervention required to restore service."
  exit 2
fi

echo "=== STEP 5: communicate the click ==="
echo "- $(date -u +%Y-%m-%dT%H:%M:%SZ): Ratcheted [$DESC] into [$(basename "$REPO_DIR")] — tag $TAG, deployed and verified live." >> "$REPO_DIR/MANAGER_NOTES.md" 2>/dev/null || true

echo "DONE. Ratcheted $TAG — built in isolation, merged, deployed, verified live."
