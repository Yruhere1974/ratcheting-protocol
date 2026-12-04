#!/usr/bin/env bash
# setup-labels.sh — create (or update) the Ratcheting Protocol's issue labels in a GitHub repo.
# Usage: setup-labels.sh <owner/repo>
# Requires the GitHub CLI (gh), authenticated with access to the repo.

set -euo pipefail
REPO="${1:?owner/repo required}"
command -v gh >/dev/null || { echo "GitHub CLI (gh) not found: https://cli.github.com" >&2; exit 1; }

label() { gh label create "$1" --repo "$REPO" --color "$2" --description "$3" --force; }

# Type
label epic          5319E7 "An area of the PRD; slices hang under it as sub-issues"
label story         1D76DB "A requirement (Phase 3: new stories live in the tracker)"
label slice         0E8A16 "Thin vertical slice: one session, one reviewable PR"
label bug           D73A4A "Something that worked, or should work, doesn't"
label question      D876E3 "A decision or fact someone must supply"

# Mode
label afk           FBCA04 "An agent can do this alone: existing pattern, unambiguous tests"
label hitl          0052CC "Needs a human in the loop: design or UX judgment"

# State and risk
label blocked       B60205 "Waiting on another issue (also set the blocked-by relationship)"
label security      E11D21 "Security impact: SecOps Challenger review required"
label dependencies  0366D6 "Dependency update"
label ratchet-status FEF2C0 "Weekly mode report: switch recommended or drift found"
label deploy-failure B60205 "A deploy ratchet attempt failed (opened by ratcheted-deploy.sh)"
label drift          D93F0B "Live infrastructure differs from code (opened by infra-drift)"

# Domain (segregation rule)
label domain:infra   C5DEF5 "Infrastructure concern"
label domain:logic   BFD4F2 "Application / business logic concern"
label domain:content D4C5F9 "Content concern"

echo "Labels ready in $REPO."
