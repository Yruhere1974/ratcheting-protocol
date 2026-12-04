#!/usr/bin/env bash
# ratchet-status.sh — the repo's mode (phase + check-in level), the signals for switching, and drift.
# See playbooks/modes.md. It recommends; it never changes ratchet.yml.
#
# Usage:
#   ratchet-status.sh [--markdown] [--strict]           report (--strict: exit 1 if any drift error)
#   ratchet-status.sh --whereami                        which process applies to the current branch and issue
#   ratchet-status.sh --pr-checks <head> <base>         PR check: branch name + work-type rules on the diff;
#                                                       prints "LABEL: <name>" lines for CI to apply
#   ratchet-status.sh --pr-branch <head> <base>         PR check: branch name only
#   ratchet-status.sh --check-state-change <base_ref>   PR check: the mode only ratchets up (down needs an ADR)
#   ratchet-status.sh --precommit                       pre-commit hook: block commits the level forbids
#
# Optional: the GitHub CLI (gh), authenticated, adds PR authors, AFK share and branch-protection checks.

set -euo pipefail

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "ratchet-status: not inside a git repository" >&2; exit 2; }
STATE="$ROOT/ratchet.yml"

# --- ratchet.yml reading (flat scalars, optionally indented; history entries are skipped) -------------
yget() { # yget <key> <file>
  [ -f "$2" ] || return 0
  sed -n -E "s/^[[:space:]]*$1:[[:space:]]*\"?([^\"#]*[^\"#[:space:]])\"?[[:space:]]*(#.*)?$/\1/p" "$2" | head -n1
}
history_count() { grep -cE '^[[:space:]]*-[[:space:]]*\{' "$1" 2>/dev/null || true; }
history_last()  { grep -E '^[[:space:]]*-[[:space:]]*\{' "$1" 2>/dev/null | tail -n1 || true; }

load_state() {
  PHASE="$(yget phase "$STATE")";          PHASE="${PHASE:-1}"
  LEVEL="$(yget checkin_level "$STATE")";  LEVEL="${LEVEL:-0}"
  PROD="$(yget production "$STATE")";      PROD="${PROD:-false}"
  UNATT="$(yget unattended_agents "$STATE")"; UNATT="${UNATT:-false}"
  AIREV="$(yget ai_review "$STATE")";       AIREV="${AIREV:-false}"
  PROFILE="$(yget profile "$STATE")";       PROFILE="${PROFILE:-app}"
  PROTO="$(yget protocol "$STATE")"
  THR_W="$(yget concurrent_writers "$STATE")"; THR_W="${THR_W:-2}"
  THR_AFK="$(yget afk_share "$STATE")";       THR_AFK="${THR_AFK:-0.5}"
  SINCE="$(history_last "$STATE" | sed -n -E 's/.*date:[[:space:]]*([0-9-]+).*/\1/p')"
}

# --- work types -------------------------------------------------------------------------------------
# The branch prefix names the work type, and the work type selects the process (playbooks/checkin-levels.md).
work_type() {
  case "$1" in
    spike/*) echo spike ;;     swing/*) echo swing ;;     feature/*) echo feature ;;
    fix/*) echo fix ;;         hotfix/*) echo hotfix ;;   chore/*) echo chore ;;
    docs/*) echo docs ;;       release/*) echo release ;; dependabot/*) echo dependabot ;;
    develop|main) echo integration ;;
    *) echo unknown ;;
  esac
}

TEST_RE_DEFAULT='(^|/)(tests?|__tests__|specs?)/|(^|/)test_[^/]*$|_test\.[a-z]+$|\.(test|spec)\.[a-z]+$|Tests?\.(cs|java|kt)$'
DEP_RE='(^|/)(package\.json|package-lock\.json|pnpm-lock\.yaml|yarn\.lock|requirements[^/]*\.txt|pyproject\.toml|poetry\.lock|uv\.lock|Pipfile(\.lock)?|[^/]*\.csproj|packages\.lock\.json|Directory\.Packages\.props|go\.mod|go\.sum|Cargo\.(toml|lock)|Gemfile(\.lock)?|pom\.xml|build\.gradle(\.kts)?|Dockerfile[^/]*)$'
DOC_RE='(^docs/|\.md$|\.rst$|\.adoc$|^\.github/ISSUE_TEMPLATE/|\.(png|jpe?g|svg|gif)$)'

# --- mode rules -------------------------------------------------------------------------------------
# Which head branches may open a PR into which base, per check-in level and phase.
branch_allowed() { # branch_allowed <head> <base> <level> <phase>; prints the reason if not allowed
  local head="$1" base="$2" level="$3" phase="${4:-1}"
  case "$head" in
    spike/*)
      echo "spike/ branches never merge. Record what you learned in an ADR, then archive it: git tag archive/${head#spike/} origin/$head && git push origin archive/${head#spike/} && delete the branch."
      return 1 ;;
    swing/*)
      if [ "$phase" -ge 2 ]; then echo "swing/ branches are for the Phase 1 big swing only (this repo is in Phase $phase). Use feature/<issue>-slug."; return 1; fi
      if [ "$base" != "develop" ]; then echo "A swing merges into develop, after the v0 gate."; return 1; fi
      return 0 ;;
  esac
  [ "$level" -ge 1 ] || return 0
  case "$head" in dependabot/*) return 0 ;; esac
  local work='^(feature|fix)/[0-9]+-[a-z0-9][a-z0-9-]*$'
  local misc='^(chore|docs)/[a-z0-9][a-z0-9.-]*$'
  local hotfix='^hotfix/[a-z0-9][a-z0-9.-]*$'
  local release='^release/[0-9]{4}\.[0-9]{2}\.[0-9]{2}([a-z0-9.-]*)?$'
  case "$base" in
    main)
      if [[ "$head" =~ $hotfix || "$head" =~ $release ]]; then return 0; fi
      if [ "$level" -eq 1 ] && [ "$head" = "develop" ]; then return 0; fi
      echo "At Level $level only $( [ "$level" -eq 1 ] && echo 'develop, ' )release/* and hotfix/* branches go into main."
      return 1 ;;
    *)
      if [[ "$head" =~ $work || "$head" =~ $misc ]]; then return 0; fi
      # Back-merges into develop after a release or hotfix.
      if [[ "$head" = "main" || "$head" =~ $release || "$head" =~ $hotfix ]]; then return 0; fi
      echo "Branch '$head' doesn't follow the Level $level naming: feature/<issue>-slug, fix/<issue>-slug, chore/slug or docs/slug (lowercase)."
      return 1 ;;
  esac
}

# Process guidance per work type: three lines (Do / Checks / Merge). P = path prefix to the protocol docs.
process_for() { # process_for <type> <level>
  local t="$1" level="$2" review
  case "$level" in
    0) review="no review gate at Level 0" ;;
    1) review="self-merge after CI (security/hitl work waits for the owner's review)" ;;
    *) review="after an independent approval (not the person who drove the work)" ;;
  esac
  case "$t" in
    spike)
      echo "Do:      time-box it; write the question at the top of the first commit; record the answer in an ADR (${P}playbooks/checkin-levels.md → Spikes)"
      echo "Checks:  none required; it never merges"
      echo "Merge:   never. Archive: git tag archive/<topic> && push the tag, then delete the branch" ;;
    swing)
      echo "Do:      Phase 1 step 7 big swing (${P}playbooks/phase-1-discovery.md); keep the story coverage table in the PR"
      echo "Checks:  ci, security; v0 gate checklist; compare against the other swing/ branches"
      echo "Merge:   the chosen swing merges into develop with a merge commit after the v0 gate; archive the others" ;;
    feature|fix)
      if [ "${PROFILE:-app}" = "infra" ]; then
        echo "Do:      change the IaC; the plan in the PR is the test; never apply (skill ratchet-infra-plan)"
        echo "Checks:  plan (posted on the PR), security, ratchet-status; destroys/replacements need the owner's approval"
        echo "Merge:   squash into develop, $review; the pipeline applies dev + staging, production on a tag with a reviewer"
      elif [ "$t" = "feature" ]; then
        echo "Do:      acceptance tests first, then code (skill ratchet-implement-slice)"
        echo "Checks:  ci, security, ratchet-status"
        echo "Merge:   squash into develop, $review"
      else
        echo "Do:      reproduce first: a failing regression test, then the fix (skill ratchet-implement-slice)"
        echo "Checks:  ci, security, ratchet-status; the PR must add or change a test"
        echo "Merge:   squash into develop, $review"
      fi ;;
    hotfix)
      echo "Do:      smallest possible change from main, with a regression test (${P}playbooks/checkin-levels.md → Hotfixes)"
      echo "Checks:  ci, security, ratchet-status; image scan in the deploy ratchet"
      echo "Merge:   deploy ratchet fast-forwards main and tags; then merge main back into develop and any release/* (merge commit)" ;;
    chore)
      echo "Do:      tooling, CI, dependencies or mode changes; dependency changes get the security label"
      echo "Checks:  ci, security, ratchet-status; new packages verified as real and maintained"
      echo "Merge:   squash into develop, $review" ;;
    docs)
      echo "Do:      documentation only; glossary/ADR rules still apply"
      echo "Checks:  ratchet-status; the PR may only touch docs"
      echo "Merge:   squash into develop, $review" ;;
    release)
      echo "Do:      release owner only; fixes only (fix/ PRs into this branch)"
      echo "Checks:  ci, security; deploy ratchet against origin/<this branch>"
      echo "Merge:   deploy ratchet fast-forwards main and tags; merge main back into develop (merge commit)" ;;
    dependabot)
      echo "Do:      review the changelog; treat as a dependency change"
      echo "Checks:  ci, security"
      echo "Merge:   squash into develop, $review" ;;
    integration)
      if [ "$level" -ge 1 ]; then
        echo "Do:      don't commit here at Level $level. Pick the work type and branch: spike/ swing/ feature/ fix/ hotfix/ chore/ docs/ (${P}playbooks/checkin-levels.md → Work types)"
      else
        echo "Do:      Level 0: small doc and setup commits may go straight to develop; the big swing goes on swing/<variant>"
      fi
      echo "Checks:  -"
      echo "Merge:   -" ;;
    *)
      echo "Do:      this branch name doesn't name a work type. Rename it: git branch -m <type>/<issue>-slug (${P}playbooks/checkin-levels.md → Work types)"
      echo "Checks:  the ratchet-status PR check will refuse it from Level 1 up"
      echo "Merge:   -" ;;
  esac
}

# --- modes ------------------------------------------------------------------------------------------
# Path prefix to the protocol docs: .ratchet/ in projects, nothing in the protocol repo itself.
P=""; [ -d "$ROOT/.ratchet/playbooks" ] && P=".ratchet/"

detect_gh() { # sets REPO and GH (1 if the GitHub CLI is usable for this repo)
  REPO="${GITHUB_REPOSITORY:-}"
  if [ -z "$REPO" ]; then
    local url; url="$(git remote get-url origin 2>/dev/null || true)"
    REPO="$(printf '%s' "$url" | sed -n -E 's#.*github\.com[:/]([^/]+/[^/.]+)(\.git)?$#\1#p')"
  fi
  GH=0
  if [ -n "$REPO" ] && command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then GH=1; fi
}

MODE="report"; MARKDOWN=0; STRICT=0
case "${1:-}" in
  --whereami)           MODE="whereami" ;;
  --pr-checks)          MODE="pr-checks"; HEAD_REF="${2:?head branch required}"; BASE_REF="${3:?base branch required}" ;;
  --pr-branch)          MODE="pr-branch"; HEAD_REF="${2:?head branch required}"; BASE_REF="${3:?base branch required}" ;;
  --check-state-change) MODE="state-change"; BASE_REF="${2:?base ref required}" ;;
  --precommit)          MODE="precommit" ;;
  *) for a in "$@"; do case "$a" in --markdown) MARKDOWN=1 ;; --strict) STRICT=1 ;; *) echo "unknown option: $a" >&2; exit 2 ;; esac; done ;;
esac

if [ "$MODE" = "precommit" ]; then
  [ -f "$STATE" ] || exit 0
  load_state
  BR="$(git symbolic-ref --short HEAD 2>/dev/null || true)"
  if [ "$LEVEL" -ge 1 ] && { [ "$BR" = "develop" ] || [ "$BR" = "main" ]; }; then
    echo "ratchet: check-in Level $LEVEL — don't commit directly on '$BR'. Create feature/<issue>-slug or fix/<issue>-slug and open a PR." >&2
    exit 1
  fi
  exit 0
fi

if [ "$MODE" = "pr-branch" ] || [ "$MODE" = "pr-checks" ]; then
  [ -f "$STATE" ] || { echo "No ratchet.yml; branch rules not enforced."; exit 0; }
  load_state
  FAILED=0
  if msg="$(branch_allowed "$HEAD_REF" "$BASE_REF" "$LEVEL" "$PHASE")"; then
    echo "✔ '$HEAD_REF' → '$BASE_REF' is allowed at Phase $PHASE, check-in Level $LEVEL."
  else
    echo "✖ $msg"; FAILED=1
  fi
  [ "$MODE" = "pr-branch" ] && exit "$FAILED"

  # Work-type rules on the PR's changed files.
  BASE_COMMIT="origin/$BASE_REF"; git rev-parse --verify -q "$BASE_COMMIT" >/dev/null || BASE_COMMIT="$BASE_REF"
  CHANGED="$(git diff --name-only "$BASE_COMMIT...HEAD" 2>/dev/null || true)"
  TYPE="$(work_type "$HEAD_REF")"
  TEST_RE="$(yget test_paths "$STATE")"; TEST_RE="${TEST_RE:-$TEST_RE_DEFAULT}"
  case "$TYPE" in
    fix|hotfix)
      if [ "$PROFILE" = "infra" ]; then echo "✔ infra profile: the plan posted by infra-plan is this $TYPE/ PR's test."
      elif printf '%s\n' "$CHANGED" | grep -qE "$TEST_RE"; then echo "✔ $TYPE/ PR adds or changes a test."
      else echo "✖ A $TYPE/ PR must add or change a test that reproduces the bug (test paths: ratchet.yml test_paths)."; FAILED=1; fi ;;
    docs)
      NONDOC="$(printf '%s\n' "$CHANGED" | grep -vE "$DOC_RE" | grep . || true)"
      if [ -z "$NONDOC" ]; then echo "✔ docs/ PR only touches documentation."
      else echo "✖ A docs/ PR may only touch documentation. Move these to a chore/ or feature/ branch:"; printf '    %s\n' $NONDOC; FAILED=1; fi ;;
  esac
  if printf '%s\n' "$CHANGED" | grep -qE "$DEP_RE"; then
    echo "⚠ Dependency manifest changed: verify every new package is real, maintained and from the expected publisher."
    echo "LABEL: security"
  fi
  if printf '%s\n' "$CHANGED" | grep -qx 'ratchet.yml'; then echo "LABEL: hitl"; fi
  exit "$FAILED"
fi

if [ "$MODE" = "whereami" ]; then
  [ -f "$STATE" ] || { echo "No ratchet.yml at the repo root; this repo isn't on the Ratcheting Protocol yet."; exit 0; }
  load_state
  LEVEL_NAME=("direct" "solo branches" "team flow")
  BR="$(git symbolic-ref --short HEAD 2>/dev/null || echo '(detached)')"
  TYPE="$(work_type "$BR")"
  echo "Mode:    Phase $PHASE · Level $LEVEL (${LEVEL_NAME[$LEVEL]:-?})"
  echo "Branch:  $BR  → work type: $TYPE"
  if [ "$TYPE" = "swing" ] && [ "$PHASE" -ge 2 ]; then echo "⚠        swing/ is for Phase 1 only; this repo is in Phase $PHASE."; fi
  LABELS=""
  ISSUE="$(printf '%s' "$BR" | sed -n -E 's#^(feature|fix)/([0-9]+)-.*#\2#p')"
  if [ -n "$ISSUE" ]; then
    detect_gh
    if [ "$GH" -eq 1 ]; then
      INFO="$(gh issue view "$ISSUE" --repo "$REPO" --json title,labels,assignees --jq '"\(.title)|\([.labels[].name] | join(", "))|\([.assignees[].login] | join(", "))"' 2>/dev/null || true)"
      if [ -n "$INFO" ]; then
        LABELS="$(printf '%s' "$INFO" | cut -d'|' -f2)"
        echo "Issue:   #$ISSUE $(printf '%s' "$INFO" | cut -d'|' -f1)"
        echo "         labels: ${LABELS:-none} · assigned: $(printf '%s' "$INFO" | cut -d'|' -f3 | sed 's/^$/nobody — assign it before working (the lock)/')"
      else
        echo "Issue:   #$ISSUE (not found or not readable)"
      fi
    else
      echo "Issue:   #$ISSUE (install and authenticate gh to see its labels)"
    fi
  fi
  process_for "$TYPE" "$LEVEL"
  case ", $LABELS," in *", security,"*) echo "Extra:   security label → SecOps Challenger review required (skill ratchet-review-pr)" ;; esac
  case ", $LABELS," in *", hitl,"*) echo "Extra:   hitl → work it with the owner; the agent doesn't merge it" ;; esac
  case ", $LABELS," in *", afk,"*) echo "Extra:   afk → may run unattended; stop and switch to hitl on any design question" ;; esac
  exit 0
fi

if [ "$MODE" = "state-change" ]; then
  [ -f "$STATE" ] || { echo "No ratchet.yml."; exit 0; }
  TMP="$(mktemp)"; trap 'rm -f "$TMP"' EXIT
  if ! git show "$BASE_REF:ratchet.yml" > "$TMP" 2>/dev/null; then echo "✔ ratchet.yml is new in this PR."; exit 0; fi
  load_state
  OLD_PHASE="$(yget phase "$TMP")"; OLD_PHASE="${OLD_PHASE:-1}"
  OLD_LEVEL="$(yget checkin_level "$TMP")"; OLD_LEVEL="${OLD_LEVEL:-0}"
  OLD_AIREV="$(yget ai_review "$TMP")"; OLD_AIREV="${OLD_AIREV:-false}"
  # Brakes before accelerators: unattended agents need Phase 3's review layers in place first.
  if [ "$UNATT" = "true" ] && [ "$PHASE" -lt 3 ]; then
    echo "✖ unattended_agents: true needs Phase 3 first (its review layers are the brakes). Switch to Phase 3 in this PR, or leave it false."; exit 1
  fi
  if [ "$OLD_AIREV" = "true" ] && [ "$AIREV" != "true" ]; then
    if [ "$(history_count "$STATE")" -le "$(history_count "$TMP")" ] || ! history_last "$STATE" | grep -qiE 'ADR[- ]?[0-9]+|docs/adr/'; then
      echo "✖ ai_review turned off. That lowers rigor: add a history entry whose 'why' references an ADR."; exit 1
    fi
  fi
  if [ "$OLD_PHASE" = "$PHASE" ] && [ "$OLD_LEVEL" = "$LEVEL" ]; then echo "✔ Mode unchanged (Phase $PHASE, Level $LEVEL)."; exit 0; fi
  if [ "$(history_count "$STATE")" -le "$(history_count "$TMP")" ]; then
    echo "✖ Mode changed (Phase $OLD_PHASE→$PHASE, Level $OLD_LEVEL→$LEVEL) without a new history entry in ratchet.yml."; exit 1
  fi
  if [ "$PHASE" -lt "$OLD_PHASE" ] || [ "$LEVEL" -lt "$OLD_LEVEL" ]; then
    if ! history_last "$STATE" | grep -qiE 'ADR[- ]?[0-9]+|docs/adr/'; then
      echo "✖ Rigor went down (Phase $OLD_PHASE→$PHASE, Level $OLD_LEVEL→$LEVEL). Moving down needs an ADR: reference it in the history entry's 'why'."; exit 1
    fi
  fi
  echo "✔ Mode change recorded: Phase $OLD_PHASE→$PHASE, Level $OLD_LEVEL→$LEVEL."
  exit 0
fi

# --- report -----------------------------------------------------------------------------------------
LINES=(); ERR=0; REC=0
add()  { if [ "$MARKDOWN" -eq 1 ]; then LINES+=("- $1 $2"); else LINES+=("  $1 ${2//\*\*/}"); fi; }
ok()   { add "✔" "$1"; }
info() { add "·" "$1"; }
rec()  { add "⚠" "$1"; REC=$((REC + 1)); }
err()  { add "✖" "$1"; ERR=$((ERR + 1)); }
section() { if [ "$MARKDOWN" -eq 1 ]; then LINES+=("" "### $1"); else LINES+=("" "$1"); fi; }

if [ ! -f "$STATE" ]; then
  echo "✖ No ratchet.yml at the repo root. Create it from the protocol templates (tools/new-project.sh --existing)."
  [ "$STRICT" -eq 1 ] && exit 1 || exit 0
fi
load_state

LEVEL_NAME=("direct" "solo branches" "team flow")
PHASE_NAME=("" "Discovery & Foundation" "Slicing" "Brownfield Rigor")

detect_gh

ref_exists() { git rev-parse --verify -q "$1" >/dev/null 2>&1; }
DEVREF=""; for r in origin/develop develop; do if ref_exists "$r"; then DEVREF="$r"; break; fi; done

# Signals ---------------------------------------------------------------------------------------------
section "Signals"

V0_TAG="$(git tag -l '*-v0' | sort | tail -n1)"
SKEL_TAG="$(git tag -l '*-v0-skeleton' | sort | tail -n1)"
if [ -n "$V0_TAG" ]; then ok "v0 tag present ($V0_TAG)"; else info "No v0 tag yet"; fi

NOW="$(date +%s)"; CUTOFF=$((NOW - 7 * 86400))
BRANCH_AUTHORS="$(git for-each-ref refs/remotes/origin refs/heads --format='%(refname:short)|%(committerdate:unix)|%(authoremail)' \
  | awk -F'|' -v c="$CUTOFF" '$1 !~ /^(origin|origin\/HEAD|origin\/main|origin\/develop|main|develop)$/ && $2 >= c { print $3 }' \
  | sort -u | grep -c . || true)"
PR_AUTHORS=0
if [ "$GH" -eq 1 ]; then
  PR_AUTHORS="$(gh pr list --repo "$REPO" --state open --limit 200 --json author --jq '.[].author.login' 2>/dev/null | sort -u | grep -c . || true)"
fi
WT="$(git worktree list --porcelain | grep -c '^worktree ' || true)"; EXTRA_WT=$((WT > 1 ? WT - 1 : 0))
AUTHORS=$((BRANCH_AUTHORS > PR_AUTHORS ? BRANCH_AUTHORS : PR_AUTHORS))
WRITERS="$AUTHORS"
if [ "$EXTRA_WT" -gt 0 ]; then WRITERS=$(( (AUTHORS > 0 ? AUTHORS : 1) + EXTRA_WT )); fi
WDETAIL="$BRANCH_AUTHORS branch author(s) in 7 days, $( [ "$GH" -eq 1 ] && echo "$PR_AUTHORS open-PR author(s)" || echo "PR authors unknown (no gh)" ), $EXTRA_WT extra local worktree(s)"
if [ "$WRITERS" -ge "$THR_W" ]; then
  if [ "$LEVEL" -lt 2 ]; then rec "$WRITERS concurrent writers ($WDETAIL) → **Level 2 (team flow) recommended**"
  else ok "$WRITERS concurrent writers ($WDETAIL); Level 2 in place"; fi
else
  info "$WRITERS concurrent writer(s) ($WDETAIL); Level 2 at $THR_W"
fi

CONTRIB=0
if [ -n "$DEVREF" ]; then CONTRIB="$(git log "$DEVREF" --since='30 days ago' --format=%ae | sort -u | grep -c . || true)"; fi
info "$CONTRIB contributor(s) on develop in the last 30 days"

AFK_PCT=""
if [ "$GH" -eq 1 ]; then
  TOTAL="$(gh issue list --repo "$REPO" --state closed --label slice --limit 500 --json number --jq 'length' 2>/dev/null || echo 0)"
  AFK="$(gh issue list --repo "$REPO" --state closed --label slice --label afk --limit 500 --json number --jq 'length' 2>/dev/null || echo 0)"
  if [ "${TOTAL:-0}" -gt 0 ]; then
    AFK_PCT="$(awk -v a="$AFK" -v t="$TOTAL" 'BEGIN { printf "%.0f", 100 * a / t }')"
    AFK_THR_PCT="$(awk -v x="$THR_AFK" 'BEGIN { printf "%.0f", 100 * x }')"
    if awk -v p="$AFK_PCT" -v t="$THR_AFK" 'BEGIN { exit !(p / 100 >= t) }'; then
      info "AFK share of closed slices: ${AFK_PCT}% ($AFK of $TOTAL). Agents could work afk issues unattended; that's optional, and doing it means Phase 3 first"
    else
      info "AFK share of closed slices: ${AFK_PCT}% ($AFK of $TOTAL); unattended agents become an option at ${AFK_THR_PCT}%"
    fi
  else
    info "No closed slices yet"
  fi
else
  info "AFK share unknown (needs gh)"
fi
info "production: $PROD · unattended agents: $UNATT · AI review on every PR: $AIREV"

# Recommendations from signals
# Phase 3 is for more hands (a second regular contributor, or unattended agents). Real users or a high
# AFK share alone don't call for it: a solo project can stay in Phase 2 for good, with the production
# practices below (playbooks/phase-2-slicing.md → Staying in Phase 2).
if [ "$PHASE" -eq 1 ] && [ -n "$V0_TAG" ]; then rec "v0 is tagged → **Phase 2 (and Level 1) recommended**"; fi
if [ "$PHASE" -eq 2 ]; then
  if [ "$CONTRIB" -ge 2 ]; then rec "$CONTRIB regular contributors on develop → **Phase 3 (Brownfield Rigor) recommended**"
  elif [ "$PROD" = "true" ]; then ok "Real users and one regular contributor: Phase 2 can stay, with the production practices"
  fi
fi
if [ "$PHASE" -eq 3 ] && [ "$LEVEL" -lt 2 ]; then
  if [ "$CONTRIB" -ge 2 ]; then rec "$CONTRIB regular contributors in Phase 3 → **Level 2 recommended**"
  elif [ "$UNATT" = "true" ]; then rec "Unattended agents are concurrent writers → **Level 2 recommended**"
  fi
fi

# Production practices: from Phase 3, or from production: true in Phase 2. Asked once, then quiet.
if [ "$PHASE" -ge 3 ] || { [ "$PHASE" -eq 2 ] && [ "$PROD" = "true" ]; }; then
  WHY="$([ "$PHASE" -ge 3 ] && echo "Phase 3" || echo "Real users depend on it")"
  if [ "$AIREV" != "true" ]; then
    rec "$WHY → **AI adversarial review on every PR** (ratchet-review-pr), then set ai_review: true in ratchet.yml"
  fi
  SEC="$ROOT/.github/workflows/security.yml"
  if [ -f "$SEC" ] && ! grep -qE '^[[:space:]]*schedule:' "$SEC"; then
    rec "$WHY → **scheduled security scans** (security.yml has no schedule; new CVEs appear in code nobody touched)"
  fi
fi

# Drift -----------------------------------------------------------------------------------------------
section "Drift (declared mode vs. what the repo shows)"
DRIFT_BEFORE=$((ERR + REC))

INSTALLED=""
if [ -f "$ROOT/.ratchet/VERSION" ]; then INSTALLED="$(cat "$ROOT/.ratchet/VERSION")";
elif [ -f "$ROOT/RATCHETING.md" ]; then INSTALLED="$(grep -m1 -o 'v[0-9]\{4\}\.[0-9]\{2\}\.[0-9]\{2\}' "$ROOT/RATCHETING.md" || true)"; fi
if [ -n "$PROTO" ] && [ -n "$INSTALLED" ] && [ "$PROTO" != "$INSTALLED" ]; then rec "ratchet.yml says protocol $PROTO but $INSTALLED is installed"; fi

if [ "$PHASE" -ge 2 ] && [ "$LEVEL" -eq 0 ]; then err "Level 0 (direct commits) is for Phase 1 only; Phase $PHASE needs Level 1 or 2"; fi
if [ "$PHASE" -ge 2 ] && [ -z "$V0_TAG" ]; then rec "Phase $PHASE declared but no *-v0 tag found"; fi
if [ "$UNATT" = "true" ] && [ "$PHASE" -lt 3 ]; then
  err "unattended_agents: true in Phase $PHASE: the review layers come first (brakes before accelerators). Switch to Phase 3, or stop the agents and set it to false"
fi

if [ "$PROFILE" = "infra" ] && { [ -n "$SKEL_TAG" ] || [ "$PHASE" -ge 2 ]; } \
   && grep -l "RATCHET: backend not configured" "$ROOT"/infra/envs/*/backend.tf >/dev/null 2>&1; then
  err "infra: an environment still has no remote state backend (infra/envs/*/backend.tf), but the skeleton should be done"
fi
if [ "$PROFILE" = "infra" ] && [ "$PHASE" -ge 2 ] && [ "$PROD" = "true" ] && [ ! -d "$ROOT/infra/envs/production" ]; then
  err "infra: production: true but there is no infra/envs/production"
fi

CI="$ROOT/.github/workflows/ci.yml"
if [ -f "$CI" ] && grep -q "Stack not configured" "$CI" && { [ -n "$SKEL_TAG" ] || [ "$PHASE" -ge 2 ]; }; then
  err "ci.yml still has the 'Stack not configured' guard, but the stack should be wired by now"
fi

CO="$ROOT/.github/CODEOWNERS"
if [ -f "$CO" ] && grep -qE '@(LEAD|SECURITY_OWNER|ARCHITECT)\b' "$CO"; then
  if [ "$LEVEL" -ge 2 ]; then err "CODEOWNERS still has placeholder owners (needed at Level 2)"; else info "CODEOWNERS has placeholder owners (fill in before Level 2)"; fi
fi

if [ "$LEVEL" -ge 2 ]; then
  if [ "$GH" -eq 1 ]; then
    for b in develop main; do
      # Rulesets (what setup-repo.sh applies) are readable with plain read access; classic protection needs admin.
      rules="$(gh api "repos/$REPO/rules/branches/$b" --jq '[.[].type] | join(",")' 2>/dev/null || true)"
      if printf '%s' "$rules" | grep -q 'pull_request'; then ok "Ruleset on $b requires pull requests ($rules)"; continue; fi
      out="$(gh api "repos/$REPO/branches/$b/protection" 2>&1 >/dev/null || true)"
      if [ -z "$out" ]; then ok "Branch protection on $b"
      elif printf '%s' "$out" | grep -qi "not protected\|not found"; then err "Level 2 needs pull-request rules on $b, and they're off (run setup-repo.sh --level 2)"
      else info "Couldn't verify branch protection on $b (classic protection needs admin read access)"; fi
    done
  else
    info "Branch protection not checked (needs gh)"
  fi
fi

NOTES="$ROOT/MANAGER_NOTES.md"
if [ "$PROD" != "true" ] && [ -f "$NOTES" ] && grep -q "verified live" "$NOTES"; then
  rec "Live deploys are logged but production is false: set production: true if real users depend on it"
fi

[ $((ERR + REC)) -eq "$DRIFT_BEFORE" ] && ok "No drift found"

# Output ----------------------------------------------------------------------------------------------
TITLE="$( [ "$PROFILE" = infra ] && echo 'Infra · ' || true)Phase $PHASE (${PHASE_NAME[$PHASE]:-?}) · Level $LEVEL (${LEVEL_NAME[$LEVEL]:-?})${SINCE:+ · since $SINCE}"
if [ "$MARKDOWN" -eq 1 ]; then echo "## Ratchet status: $TITLE"; else echo "$TITLE"; fi
printf '%s\n' "${LINES[@]}"
echo
if [ "$ERR" -eq 0 ] && [ "$REC" -eq 0 ]; then
  echo "No change recommended."
else
  echo "$REC recommendation(s), $ERR drift error(s). The lead switches modes with a PR to ratchet.yml that adds a history entry (moving down needs an ADR)."
fi
[ "$MARKDOWN" -eq 1 ] && { echo; echo "_Generated by \`ratchet-status.sh\`. See the modes playbook for how to switch._"; }

if [ "$STRICT" -eq 1 ] && [ "$ERR" -gt 0 ]; then exit 1; fi
exit 0
