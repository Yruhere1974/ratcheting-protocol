#!/usr/bin/env bash
# setup-repo.sh — apply the Ratcheting Protocol's GitHub setup to a repository, for its check-in level.
#
# Usage:
#   setup-repo.sh <owner/repo> [options]
#
# Options:
#   --level 0|1|2          check-in level to apply (default: checkin_level from ./ratchet.yml, else 1)
#   --checks "a,b,c"       required status checks (default: ci,secrets,dependencies,filesystem-and-config,mode-rules)
#   --merge-queue          Level 2: use GitHub's merge queue on develop (needs an org-owned repo and a supporting plan)
#   --admin-bypass         let repository admins bypass the rules (solo owners who push the deploy log by hand)
#   --deploy-key-bypass    let deploy keys bypass the rules on main ONLY (the designated deployer fast-forwards main;
#                          back-merges into develop go by PR, so the deployer never needs write access to develop)
#   --project              create (or reuse) a GitHub Projects board for the repo and link it
#   --template             mark the repo as a template repository (for the protocol repo itself)
#   --profile app|infra    infra: required checks become plan,secrets,dependencies,filesystem-and-config,mode-rules and
#                          the staging and production environments are created (production needs a reviewer)
#                          (default: profile from ./ratchet.yml, else app)
#   --reviewer <login>     infra: who approves production applies (repeatable; default: you)
#   --skip-security        don't touch Dependabot / secret scanning / vulnerability reporting
#   --dry-run              print what would change; change nothing
#
# Idempotent: re-running updates the protocol's rulesets ("ratchet: main", "ratchet: develop") in place.
# Run it again whenever ratchet.yml's checkin_level changes. Needs the GitHub CLI (gh), authenticated as a repo admin.
# --project also needs the "project" token scope:  gh auth refresh -s project

set -euo pipefail

REPO="${1:-}"
[[ "$REPO" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || { sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
shift
OWNER="${REPO%%/*}"

LEVEL=""; CHECKS=""; PROFILE=""; REVIEWERS=()
MERGE_QUEUE=0; ADMIN_BYPASS=0; DEPLOY_KEY_BYPASS=0; PROJECT=0; TEMPLATE=0; SECURITY=1; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --level) LEVEL="${2:?}"; shift ;;
    --checks) CHECKS="${2:?}"; shift ;;
    --merge-queue) MERGE_QUEUE=1 ;;
    --admin-bypass) ADMIN_BYPASS=1 ;;
    --deploy-key-bypass) DEPLOY_KEY_BYPASS=1 ;;
    --project) PROJECT=1 ;;
    --template) TEMPLATE=1 ;;
    --profile) PROFILE="${2:?}"; shift ;;
    --reviewer) REVIEWERS+=("${2:?}"); shift ;;
    --skip-security) SECURITY=0 ;;
    --dry-run) DRY=1 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done

if [ -z "$LEVEL" ]; then
  if [ -f ratchet.yml ]; then
    LEVEL="$(sed -n -E 's/^checkin_level:[[:space:]]*([0-9]).*/\1/p' ratchet.yml | head -n1)"
    echo "Using checkin_level $LEVEL from ./ratchet.yml"
  fi
  LEVEL="${LEVEL:-1}"
fi
case "$LEVEL" in 0|1|2) ;; *) echo "--level must be 0, 1 or 2" >&2; exit 2 ;; esac
if [ -z "$PROFILE" ] && [ -f ratchet.yml ]; then
  PROFILE="$(sed -n -E 's/^profile:[[:space:]]*([a-z]+).*/\1/p' ratchet.yml | head -n1)"
fi
PROFILE="${PROFILE:-app}"
case "$PROFILE" in app|infra) ;; *) echo "--profile must be app or infra" >&2; exit 2 ;; esac
if [ -z "$CHECKS" ]; then
  if [ "$PROFILE" = "infra" ]; then CHECKS="plan,secrets,dependencies,filesystem-and-config,mode-rules"
  else CHECKS="ci,secrets,dependencies,filesystem-and-config,mode-rules"; fi
fi

OKS=(); WARNS=()
ok()   { if [ "$DRY" -eq 1 ]; then echo "  ✔ (would) $*"; else echo "  ✔ $*"; fi; OKS+=("$*"); }
warn() { echo "  ⚠ $*"; WARNS+=("$*"); }
say()  { printf '\n== %s ==\n' "$*"; }

# api <METHOD> <path> [json-body] — honours --dry-run for anything but GET; returns gh's exit code
API_OUT=""
api() {
  local method="$1" path="$2" body="${3:-}"
  if [ "$DRY" -eq 1 ] && [ "$method" != "GET" ]; then
    echo "  [dry-run] $method $path"
    [ -n "$body" ] && printf '%s\n' "$body" | sed 's/^/    /'
    API_OUT=""; return 0
  fi
  if [ -n "$body" ]; then
    API_OUT="$(printf '%s' "$body" | gh api -X "$method" "$path" -H "Accept: application/vnd.github+json" --input - 2>&1)"
  else
    API_OUT="$(gh api -X "$method" "$path" -H "Accept: application/vnd.github+json" 2>&1)"
  fi
}

plan_hint() { # explain the usual reasons a settings call is refused
  case "$API_OUT" in
    *"Upgrade to GitHub Pro"*|*"upgrade"*|*"not available"*|*"Advanced Security"*|*"403"*)
      echo "not available on this repo's plan (private repos need a paid plan for this)" ;;
    *) printf '%s' "$API_OUT" | head -n1 ;;
  esac
}

# ---------------------------------------------------------------------------------------------------
say "Preflight"
command -v gh >/dev/null || { echo "GitHub CLI (gh) not found: https://cli.github.com" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "gh is not authenticated: run  gh auth login" >&2; exit 1; }
api GET "repos/$REPO" || { echo "Can't read $REPO: $API_OUT" >&2; exit 1; }
IS_ADMIN="$(gh api "repos/$REPO" --jq '.permissions.admin' 2>/dev/null || echo false)"
PRIVATE="$(gh api "repos/$REPO" --jq '.private' 2>/dev/null || echo unknown)"
OWNER_TYPE="$(gh api "repos/$REPO" --jq '.owner.type' 2>/dev/null || echo unknown)"
[ "$IS_ADMIN" = "true" ] || { echo "You need admin rights on $REPO to apply these settings." >&2; exit 1; }
HAS_DEVELOP=0; gh api "repos/$REPO/branches/develop" >/dev/null 2>&1 && HAS_DEVELOP=1
HAS_MAIN=0; gh api "repos/$REPO/branches/main" >/dev/null 2>&1 && HAS_MAIN=1
echo "  $REPO · private: $PRIVATE · owner: $OWNER_TYPE · level: $LEVEL · main: $([ $HAS_MAIN = 1 ] && echo yes || echo no) · develop: $([ $HAS_DEVELOP = 1 ] && echo yes || echo no)$([ $DRY = 1 ] && echo ' · DRY RUN')"
[ "$HAS_MAIN" = 1 ] || warn "No main branch yet: push main before rules can protect it"
[ "$HAS_DEVELOP" = 1 ] || warn "No develop branch yet: push develop (git push -u origin develop) and re-run"

# ---------------------------------------------------------------------------------------------------
say "Repository settings"
TEMPLATE_JSON=""; [ "$TEMPLATE" -eq 1 ] && TEMPLATE_JSON=', "is_template": true'
DEFAULT_JSON=""; [ "$HAS_DEVELOP" -eq 1 ] && DEFAULT_JSON=', "default_branch": "develop"'
SETTINGS="{
  \"has_issues\": true,
  \"allow_squash_merge\": true,
  \"allow_merge_commit\": true,
  \"allow_rebase_merge\": false,
  \"allow_auto_merge\": true,
  \"delete_branch_on_merge\": true,
  \"squash_merge_commit_title\": \"PR_TITLE\",
  \"squash_merge_commit_message\": \"PR_BODY\"${DEFAULT_JSON}${TEMPLATE_JSON}
}"
if api PATCH "repos/$REPO" "$SETTINGS"; then
  ok "Squash and merge commits allowed, rebase merges off, branches deleted after merge"
  [ "$HAS_DEVELOP" -eq 1 ] && ok "Default branch: develop (PRs target it by default)"
  [ "$TEMPLATE" -eq 1 ] && ok "Marked as a template repository"
else
  warn "Repository settings: $(plan_hint)"
fi

# ---------------------------------------------------------------------------------------------------
say "Labels"
if [ "$DRY" -eq 1 ]; then
  echo "  [dry-run] $(dirname "$0")/setup-labels.sh $REPO"
else
  if bash "$(dirname "$0")/setup-labels.sh" "$REPO" >/dev/null; then ok "Protocol labels created or updated"; else warn "Labels: setup-labels.sh failed"; fi
fi

# ---------------------------------------------------------------------------------------------------
if [ "$SECURITY" -eq 1 ]; then
  say "Security features"
  if api PUT "repos/$REPO/vulnerability-alerts"; then ok "Dependabot alerts on"; else warn "Dependabot alerts: $(plan_hint)"; fi
  if api PUT "repos/$REPO/automated-security-fixes"; then ok "Dependabot security updates on"; else warn "Dependabot security updates: $(plan_hint)"; fi
  if api PUT "repos/$REPO/private-vulnerability-reporting"; then ok "Private vulnerability reporting on (SECURITY.md points here)"; else warn "Private vulnerability reporting: $(plan_hint)"; fi
  SA='{"security_and_analysis": {"secret_scanning": {"status": "enabled"}, "secret_scanning_push_protection": {"status": "enabled"}}}'
  if api PATCH "repos/$REPO" "$SA"; then ok "Secret scanning and push protection on"
  else warn "Secret scanning / push protection: $(plan_hint). gitleaks in pre-commit and CI still covers this."; fi
fi

# ---------------------------------------------------------------------------------------------------
say "Branch rules for check-in Level $LEVEL"

checks_json() { # required_status_checks rule; $1 = strict (true|false)
  local list="" c
  IFS=',' read -r -a arr <<< "$CHECKS"
  for c in "${arr[@]}"; do c="$(echo "$c" | tr -d ' ')"; [ -n "$c" ] && list="${list:+$list, }{\"context\": \"$c\"}"; done
  printf '{"type": "required_status_checks", "parameters": {"strict_required_status_checks_policy": %s, "required_status_checks": [%s]}}' "$1" "$list"
}
pr_json() { # pull_request rule; $1 approvals, $2 code owners, $3 dismiss stale, $4 last-push approval
  printf '{"type": "pull_request", "parameters": {"required_approving_review_count": %s, "require_code_owner_review": %s, "dismiss_stale_reviews_on_push": %s, "require_last_push_approval": %s, "required_review_thread_resolution": false}}' "$1" "$2" "$3" "$4"
}
MQ_JSON='{"type": "merge_queue", "parameters": {"merge_method": "SQUASH", "grouping_strategy": "ALLGREEN", "max_entries_to_build": 5, "max_entries_to_merge": 5, "min_entries_to_merge": 1, "min_entries_to_merge_wait_minutes": 5, "check_response_timeout_minutes": 60}}'
BASE_RULES='{"type": "deletion"}, {"type": "non_fast_forward"}'

bypass_json() { # bypass_json <branch>
  local list=""
  [ "$ADMIN_BYPASS" -eq 1 ] && list='{"actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "always"}'
  # The deployer's key may move main and nothing else.
  [ "$DEPLOY_KEY_BYPASS" -eq 1 ] && [ "$1" = "main" ] && list="${list:+$list, }{\"actor_id\": null, \"actor_type\": \"DeployKey\", \"bypass_mode\": \"always\"}"
  printf '[%s]' "$list"
}

rules_for() { # rules_for <branch>
  local b="$1"
  case "$LEVEL:$b" in
    0:*)        printf '%s' "$BASE_RULES" ;;
    1:main)     printf '%s' "$BASE_RULES" ;;
    1:develop)  printf '%s, %s, %s' "$BASE_RULES" "$(pr_json 0 false false false)" "$(checks_json false)" ;;
    2:main)     printf '%s, %s, %s' "$BASE_RULES" "$(pr_json 1 true true true)" "$(checks_json true)" ;;
    2:develop)
      if [ "$MERGE_QUEUE" -eq 1 ]; then printf '%s, %s, %s, %s' "$BASE_RULES" "$(pr_json 1 true true true)" "$(checks_json false)" "$MQ_JSON"
      else printf '%s, %s, %s' "$BASE_RULES" "$(pr_json 1 true true true)" "$(checks_json true)"; fi ;;
  esac
}

describe_rules() {
  case "$LEVEL:$1" in
    0:*|1:main) echo "no force pushes, no deletion" ;;
    1:develop)  echo "PR required (self-merge OK), required checks, no force pushes, no deletion" ;;
    2:main)     echo "PR + independent approval + Code Owners, up-to-date required checks, no force pushes; deploys need a bypass" ;;
    2:develop)  echo "PR + independent approval (not the last pusher) + Code Owners, $([ $MERGE_QUEUE = 1 ] && echo 'merge queue' || echo 'up-to-date') required checks, no force pushes" ;;
  esac
}

apply_ruleset() { # apply_ruleset <branch>
  local b="$1" name="ratchet: $1" id body
  body="{
  \"name\": \"$name\",
  \"target\": \"branch\",
  \"enforcement\": \"active\",
  \"conditions\": {\"ref_name\": {\"include\": [\"refs/heads/$b\"], \"exclude\": []}},
  \"bypass_actors\": $(bypass_json "$b"),
  \"rules\": [$(rules_for "$b")]
}"
  id="$(gh api "repos/$REPO/rulesets" --jq ".[] | select(.name == \"$name\") | .id" 2>/dev/null | head -n1 || true)"
  if [ -n "$id" ]; then api PUT "repos/$REPO/rulesets/$id" "$body"; else api POST "repos/$REPO/rulesets" "$body"; fi
  local rc=$?
  if [ "$rc" -eq 0 ]; then ok "$b: $(describe_rules "$b") $([ -n "$id" ] && echo '(updated)' || echo '(created)')"
  else warn "$b rules not applied: $(plan_hint)"; fi
}

set +e
[ "$HAS_MAIN" -eq 1 ] && apply_ruleset main
[ "$HAS_DEVELOP" -eq 1 ] && apply_ruleset develop
set -e
if [ "$LEVEL" -eq 2 ] && [ "$DEPLOY_KEY_BYPASS" -eq 0 ] && [ "$ADMIN_BYPASS" -eq 0 ]; then
  warn "Level 2 without a bypass: ratcheted-deploy.sh can't fast-forward main. Re-run with --deploy-key-bypass (the deployer's key) or merge release/hotfix PRs into main by hand."
fi
if [ "$MERGE_QUEUE" -eq 1 ] && [ "$OWNER_TYPE" != "Organization" ]; then
  warn "Merge queue needs an organization-owned repository; the develop ruleset may have been refused."
fi

# ---------------------------------------------------------------------------------------------------
# ---------------------------------------------------------------------------------------------------
if [ "$PROFILE" = "infra" ]; then
  say "Environments (infra profile)"
  # Production applies wait for a human reviewer; at Level 2 that reviewer can't be the person who pushed.
  if [ "${#REVIEWERS[@]}" -eq 0 ]; then
    me="$(gh api user --jq .login 2>/dev/null || true)"; [ -n "$me" ] && REVIEWERS=("$me")
  fi
  RJSON=""
  for r in "${REVIEWERS[@]}"; do
    rid="$(gh api "users/$r" --jq .id 2>/dev/null || true)"
    if [ -n "$rid" ]; then RJSON="${RJSON:+$RJSON, }{\"type\": \"User\", \"id\": $rid}"; else warn "Reviewer $r not found"; fi
  done
  SELF_REVIEW=false; [ "$LEVEL" -eq 2 ] && SELF_REVIEW=true
  env_create() { # env_create <name> <branch-or-tag policy name> <branch|tag> <reviewers-json>
    local name="$1" pol="$2" kind="$3" rv="$4" body
    body="{\"wait_timer\": 0, \"prevent_self_review\": $SELF_REVIEW, \"reviewers\": [${rv}], \"deployment_branch_policy\": {\"protected_branches\": false, \"custom_branch_policies\": true}}"
    if api PUT "repos/$REPO/environments/$name" "$body"; then
      api POST "repos/$REPO/environments/$name/deployment-branch-policies" "{\"name\": \"$pol\", \"type\": \"$kind\"}" >/dev/null 2>&1 || true
      ok "Environment $name: deploys only from $kind '$pol'$([ -n "$rv" ] && echo " · required reviewer(s): ${REVIEWERS[*]}$([ "$SELF_REVIEW" = true ] && echo ' (not self)')")"
    else
      warn "Environment $name: $(plan_hint)"
    fi
  }
  env_create staging develop branch ""
  [ -n "$RJSON" ] || warn "No reviewer for production: production applies would run unapproved. Pass --reviewer <login>."
  env_create production "v*" tag "$RJSON"
  echo "  Next: create the OIDC identities and repository variables (infra/README.md → Before the first PR)."
fi

if [ "$PROJECT" -eq 1 ]; then
  say "Project board"
  TITLE="${REPO#*/} board"
  NUM="$(gh project list --owner "$OWNER" --format json --jq ".projects[] | select(.title == \"$TITLE\") | .number" 2>/dev/null | head -n1 || true)"
  if [ -z "$NUM" ]; then
    if [ "$DRY" -eq 1 ]; then echo "  [dry-run] gh project create --owner $OWNER --title \"$TITLE\""; NUM="<new>"
    elif NUM="$(gh project create --owner "$OWNER" --title "$TITLE" --format json --jq '.number' 2>&1)"; then ok "Created project \"$TITLE\" (#$NUM)"
    else warn "Project: $NUM. If it mentions scopes, run: gh auth refresh -s project"; NUM=""; fi
  else
    ok "Reusing project \"$TITLE\" (#$NUM)"
  fi
  if [ -n "$NUM" ] && [ "$DRY" -eq 0 ]; then
    gh project link "$NUM" --owner "$OWNER" --repo "$REPO" >/dev/null 2>&1 && ok "Linked to $REPO" || warn "Couldn't link the project to the repo (it may already be linked)"
    HAVE_MODE="$(gh project field-list "$NUM" --owner "$OWNER" --format json --jq '.fields[] | select(.name == "Mode") | .id' 2>/dev/null || true)"
    if [ -z "$HAVE_MODE" ]; then
      gh project field-create "$NUM" --owner "$OWNER" --name "Mode" --data-type SINGLE_SELECT --single-select-options "hitl,afk" >/dev/null 2>&1 \
        && ok "Added a Mode field (hitl / afk)" || warn "Couldn't add the Mode field"
    fi
    URL="$(gh project view "$NUM" --owner "$OWNER" --format json --jq '.url' 2>/dev/null || true)"
    [ -n "$URL" ] && echo "  Board: $URL  — record it in MANAGER_NOTES.md → Key Documents"
    echo "  Turn on the project's built-in 'Auto-add to project' workflow (filter: is:issue label:slice,epic,story,bug) in the board's settings; the API can't."
  elif [ "$DRY" -eq 1 ] && [ -n "$NUM" ]; then
    echo "  [dry-run] gh project link $NUM --owner $OWNER --repo $REPO; add a Mode field (hitl / afk)"
  fi
fi

# ---------------------------------------------------------------------------------------------------
say "Summary"
echo "  ${#OKS[@]} applied, ${#WARNS[@]} warning(s)$([ $DRY = 1 ] && echo ' (dry run: nothing changed)')."
for w in "${WARNS[@]}"; do echo "  ⚠ $w"; done
echo
echo "  Check the result:  .ratchet/tools/ratchet-status.sh   (Level 2 drift checks read these rulesets)"
echo "  Required checks must match workflow job names. Defaults: $CHECKS"
