#!/usr/bin/env bash
# new-project.sh — scaffold a project that follows the Ratcheting Protocol.
#
# Usage:
#   new-project.sh <target_dir> "<Project Name>"             new, empty project
#   new-project.sh --existing <target_dir> "<Project Name>"  add the protocol to an existing codebase (Phase 3)
#   new-project.sh --upgrade <target_dir>                    refresh RATCHETING.md, .ratchet/ and the skills to this version
#   add --profile infra (before the target) for an infrastructure repo: plan/apply/drift workflows, infra/ layout
#
# What it does:
#   - copies RATCHETING.md to the project root, playbooks/ and tools/ into .ratchet/, and the ratchet-* skills
#     into .claude/skills/ (plus /ratchet:<name> commands for Gemini CLI in .gemini/commands/ratchet/)
#     (rewriting paths so the copied docs point at .ratchet/...)
#   - copies templates/ (docs, .github, agent entry files, configs) without overwriting existing files
#   - stamps the project name, protocol version, phase and date into MANAGER_NOTES.md

set -euo pipefail

MODE="new"; PROFILE="app"
while [ $# -gt 0 ]; do
  case "$1" in
    --existing) MODE="existing"; shift ;;
    --upgrade)  MODE="upgrade";  shift ;;
    --profile)  PROFILE="${2:?--profile needs a value (app or infra)}"; shift 2 ;;
    *) break ;;
  esac
done
case "$PROFILE" in app|infra) ;; *) echo "--profile must be app or infra" >&2; exit 1 ;; esac

TARGET="${1:?target dir required}"
NAME="${2:-}"
[ "$MODE" = "upgrade" ] || [ -n "$NAME" ] || { echo "Project name required" >&2; exit 1; }

PROTO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(grep -m1 -o 'v[0-9]\{4\}\.[0-9]\{2\}\.[0-9]\{2\}' "$PROTO_DIR/RATCHETING.md")"
TODAY="$(date +%Y-%m-%d)"

mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

if [ "$MODE" = "new" ] && [ -n "$(ls -A "$TARGET" 2>/dev/null)" ]; then
  echo "$TARGET is not empty. Use --existing to add the protocol to an existing codebase." >&2
  exit 1
fi

rewrite_paths() {
  # Inline code (`tools/x`) and command lines in code blocks (tools/x at a line start or after a space or bracket).
  sed -E -e 's#`playbooks/#`.ratchet/playbooks/#g' \
         -e 's#`tools/#`.ratchet/tools/#g' \
         -e 's#(^|[ (])tools/(ratchet|setup|new-project)#\1.ratchet/tools/\2#g'
}

# Replace a literal string in a file without relying on GNU/BSD sed -i differences.
replace_in_file() {
  local file="$1" from="$2" to="$3"
  [ "$from" = "$to" ] && return 0
  # Scan forward through the rest of the line, so a replacement that contains the search text can't loop.
  awk -v f="$from" -v t="$to" '{ out = ""; s = $0; while ((i = index(s, f)) > 0) { out = out substr(s, 1, i - 1) t; s = substr(s, i + length(f)) } print out s }' \
    "$file" > "$file.tmp" && mv "$file.tmp" "$file"
}

# Point a file's protocol version (MANAGER_NOTES.md line or ratchet.yml key) at this protocol's version.
stamp_version() {
  sed -E -e "s/Ratcheting Protocol v[0-9]{4}\.[0-9]{2}\.[0-9]{2}/Ratcheting Protocol $VERSION/" \
         -e "s/^protocol: v[0-9]{4}\.[0-9]{2}\.[0-9]{2}/protocol: $VERSION/" "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

install_protocol() {
  echo "Installing protocol $VERSION into $TARGET"
  rewrite_paths < "$PROTO_DIR/RATCHETING.md" > "$TARGET/RATCHETING.md"
  rm -rf "$TARGET/.ratchet"
  mkdir -p "$TARGET/.ratchet"
  for dir in playbooks tools; do
    mkdir -p "$TARGET/.ratchet/$dir"
    for f in "$PROTO_DIR/$dir"/*; do
      [ -f "$f" ] || continue
      case "$f" in
        *.md) rewrite_paths < "$f" > "$TARGET/.ratchet/$dir/$(basename "$f")" ;;
        *)    cp "$f" "$TARGET/.ratchet/$dir/" ;;
      esac
    done
  done
  chmod +x "$TARGET/.ratchet/tools/"*.sh 2>/dev/null || true
  printf '%s\n' "$VERSION" > "$TARGET/.ratchet/VERSION"
  install_skills
}

# Skills: protocol-owned, so ratchet-* skills are replaced on every install/upgrade; other skills are left alone.
# Claude Code reads .claude/skills/<name>/SKILL.md. Gemini CLI gets a thin /ratchet:<name> command per skill
# that points at the same SKILL.md, so both tools follow one set of instructions.
install_skills() {
  local sdir="$TARGET/.claude/skills" gdir="$TARGET/.gemini/commands/ratchet" s name short desc f rel
  mkdir -p "$sdir" "$gdir"
  rm -rf "$sdir"/ratchet-* "$gdir"/*.toml
  for s in "$PROTO_DIR/skills"/*/; do
    name="$(basename "$s")"
    while IFS= read -r -d '' f; do
      rel="${f#"$s"}"
      mkdir -p "$(dirname "$sdir/$name/$rel")"
      case "$f" in
        *.md) rewrite_paths < "$f" > "$sdir/$name/$rel" ;;
        *)    cp "$f" "$sdir/$name/$rel" ;;
      esac
    done < <(find "$s" -type f -print0)
    short="${name#ratchet-}"
    desc="$(sed -n 's/^description: //p' "$s/SKILL.md" | head -n1 | sed 's/^"//; s/"[[:space:]]*$//; s/\\/\\\\/g; s/"/\\"/g')"
    cat > "$gdir/$short.toml" <<EOF
description = "$desc"
prompt = """
Read the skill at .claude/skills/$name/SKILL.md, and the files in that folder it refers to, then follow it.

Request: {{args}}
"""
EOF
  done
  echo "  $(ls -d "$sdir"/ratchet-* | wc -l | tr -d ' ') skills installed in .claude/skills (Gemini CLI: /ratchet:<name>)"
}

if [ "$MODE" = "upgrade" ]; then
  OLD="$(cat "$TARGET/.ratchet/VERSION" 2>/dev/null || echo unknown)"
  install_protocol
  [ -f "$TARGET/MANAGER_NOTES.md" ] && stamp_version "$TARGET/MANAGER_NOTES.md"
  if [ -f "$TARGET/ratchet.yml" ]; then
    stamp_version "$TARGET/ratchet.yml"
  else
    echo "  No ratchet.yml yet: copy it from the protocol's templates/ratchet.yml and set the current phase and level."
  fi
  echo "Upgraded $OLD -> $VERSION. Review the diff, then commit it as one click (on a chore/ branch from Level 1 up)."
  exit 0
fi

install_protocol

# Copy templates without overwriting anything that already exists.
# Infra profile: the templates-infra overlay goes first (so its files win), then the shared templates,
# minus the app-only files an infra repo doesn't use.
copied=0; skipped=0
copy_tree() { # copy_tree <source root> [skip-regex]
  local root="$1" skip="${2:-}" src rel dest
  while IFS= read -r -d '' src; do
    rel="${src#"$root/"}"
    if [ -n "$skip" ] && [[ "$rel" =~ $skip ]]; then continue; fi
    dest="$TARGET/$rel"
    if [ -e "$dest" ]; then
      echo "  skip (exists): $rel"; skipped=$((skipped + 1))
    else
      mkdir -p "$(dirname "$dest")"
      cp "$src" "$dest"; copied=$((copied + 1))
    fi
  done < <(find "$root" -type f -print0)
}
if [ "$PROFILE" = "infra" ]; then
  copy_tree "$PROTO_DIR/templates-infra"
  copy_tree "$PROTO_DIR/templates" '^(\.github/workflows/ci\.yml|deploy/requirements\.yml|docs/data/README\.md)$'
else
  copy_tree "$PROTO_DIR/templates"
fi

# An existing .claude/settings.json was kept: the SessionStart hook has to be merged by hand.
if ! grep -q 'ratchet-status.sh' "$TARGET/.claude/settings.json" 2>/dev/null; then
  echo "  NOTE: .claude/settings.json already existed. Merge the SessionStart hook from the protocol's templates/.claude/settings.json into it."
fi

# An existing .gitignore was kept: make sure it still keeps raw sources and secrets out of git.
if ! grep -q '^docs/sources/raw/' "$TARGET/.gitignore" 2>/dev/null; then
  { echo; echo "# Ratcheting Protocol"; grep -v '^#' "$PROTO_DIR/templates/.gitignore" | grep -v '^$'; } >> "$TARGET/.gitignore"
  echo "  appended protocol ignore rules to existing .gitignore"
fi

mkdir -p "$TARGET/docs/sources/raw" "$TARGET/docs/sources/extractions" "$TARGET/docs/sources/interviews"
touch "$TARGET/docs/sources/extractions/.gitkeep" "$TARGET/docs/sources/interviews/.gitkeep"

NOTES="$TARGET/MANAGER_NOTES.md"
if [ -f "$NOTES" ] && grep -q '\[Project Name\]' "$NOTES"; then
  replace_in_file "$NOTES" "[Project Name]" "$NAME"
  stamp_version "$NOTES"
fi

STATE="$TARGET/ratchet.yml"
if [ -f "$STATE" ] && grep -q 'YYYY-MM-DD' "$STATE"; then
  stamp_version "$STATE"
  if [ "$MODE" = "existing" ]; then
    replace_in_file "$STATE" "phase: 1              # 1" "phase: 3              # 1"
    replace_in_file "$STATE" "checkin_level: 0      # 0" "checkin_level: 1      # 0"
    replace_in_file "$STATE" "- { date: YYYY-MM-DD, phase: 1, level: 0, by: \"@LEAD\", why: \"Project start\" }" \
      "- { date: $TODAY, phase: 3, level: 1, by: \"@LEAD\", why: \"Protocol adopted on an existing codebase\" }"
  else
    replace_in_file "$STATE" "date: YYYY-MM-DD" "date: $TODAY"
  fi
fi

echo
echo "Done: $copied template files copied, $skipped skipped."
echo "Next:"
echo "  1. cd \"$TARGET\" && git init -b main && git add -A && git commit -m 'chore: adopt Ratcheting Protocol $VERSION' && git checkout -b develop"
echo "  2. Create the GitHub repo, push main and develop, then run: .ratchet/tools/setup-repo.sh <owner/repo>$([ "$PROFILE" = infra ] && echo ' --profile infra')  (add --dry-run first to preview)"
echo "  3. Fill in the owners in ratchet.yml, then pip install pre-commit && pre-commit install --hook-type pre-commit --hook-type commit-msg"
[ "$PROFILE" = infra ] && echo "  Infra: configure remote state and OIDC first (infra/README.md → Before the first PR)."
echo "  4. Write the Intent in MANAGER_NOTES.md and follow $( [ "$MODE" = existing ] && echo '.ratchet/playbooks/phase-3-brownfield.md' || echo '.ratchet/playbooks/phase-1-discovery.md' )"
