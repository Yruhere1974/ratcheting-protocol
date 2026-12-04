---
name: ratchet-slice-prd
description: "Turn PRD stories or gate findings into small vertical-slice GitHub issues with blockers, hitl/afk mode, security and domain labels, under epics. Use at the v0 gate and whenever the board runs low."
---

# Slice the PRD into issues

*Phase 2 entry, then whenever the board runs low. Scrum Master persona. Requires the GitHub CLI (`gh`) authenticated for the repo, and labels created with `tools/setup-labels.sh`.*

---

Read `docs/prd.md`, the v0 gate findings in `MANAGER_NOTES.md`, `docs/conventions.md`, and the open issues (`gh issue list --state open --limit 200`).

## 1. Propose before creating

Draft the slices as a table and **show it to the owner before creating anything**:

| # | Title | Epic | Stories | Blocked by | Mode | Security | Domain |
|---|---|---|---|---|---|---|---|

Rules for each slice:
- **Vertical.** It crosses every layer it needs and ends in something a person can see or a test can prove. Reject "create schema", "build service layer" or "add endpoints" slices.
- **Small.** One session, one PR reviewable in one sitting. Split anything bigger.
- **Cites story IDs** (`US-07`) or the v0 finding it addresses. A story may need several slices; a slice may advance two stories.
- **Blockers explicit.** Prefer an order where a shared prerequisite lands first and independent slices can then run in parallel.
- **Mode:** `hitl` if it still involves a design decision or UX judgment; `afk` only if it follows an existing pattern and its acceptance tests are unambiguous. When unsure, `hitl`.
- **Security impact:** auth, sensitive data, external input, file handling, or a new dependency → `security`.
- **Domain:** `domain:infra`, `domain:logic` or `domain:content`. Never mix domains in one slice.
- **Shallow board:** at most 3–5 open slices per epic. Leave the rest of the PRD unsliced.

## 2. Create, after the owner approves

For each epic that doesn't exist yet:
```bash
gh issue create --title "Epic: <area>" --label epic --body-file <epic-body.md>
```

For each slice, write the body following `.github/ISSUE_TEMPLATE/slice.yml` (What's visible when done / Stories / Acceptance tests / Blocked by / Security impact / Out of scope), then:
```bash
gh issue create --title "<verb-first title>" \
  --label slice --label <afk|hitl> --label <domain:...> [--label security] \
  --body-file <slice-body.md>
```

Then link each slice under its epic as a **sub-issue**, and record its blockers with GitHub's **blocked by** relationship (in the issue's sidebar, or via the GitHub API if the CLI version supports it). Also keep the `Blocked by #n` line in the body, so agents reading the text see it.

## 3. Report

List the created issues with their numbers, the dependency order, and which ones are unblocked now. Update the PRD's story table with the slice numbers.
