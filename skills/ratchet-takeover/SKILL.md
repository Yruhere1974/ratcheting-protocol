---
name: ratchet-takeover
description: "Adopt the Ratcheting Protocol on an existing codebase: scaffold with --existing, baseline every scanner and the linter, reconstruct the knowledge (docs, people, recovered ADRs), map the modules, add characterization tests, then open the board. Use when the lead brings an existing system under the protocol."
disable-model-invocation: true
---

# Takeover

An existing system starts in **Phase 3** (Brownfield Rigor), usually at check-in Level 1. The goal of the first weeks is to know what you have and lock in today's baseline, so nothing gets worse while you learn it.

## 1. Scaffold
From the protocol repo:
```bash
tools/new-project.sh --existing <repo_dir> "<Name>"
```
It keeps every existing file, appends the protocol's ignore rules to an existing `.gitignore`, and sets `ratchet.yml` to Phase 3, Level 1. Review the diff and commit it on `chore/adopt-ratchet`. Then `tools/setup-repo.sh <owner/repo> --dry-run`, and for real once the lead agrees. Run `tools/ratchet-status.sh`; if more than one writer is active, the lead should switch to Level 2 (`ratchet-mode-switch` skill).

## 2. Baseline the risks
Run every scanner and the linter; record the results, don't fix them yet:
- Secrets (gitleaks over the full history). **Any real secret found: rotate it first**, before anything else.
- Dependencies (OSV-Scanner or the stack's audit tool), container images (Trivy), IaC (Trivy config / Checkov).
- Lint with the chosen rules, as a **baseline file** (new violations fail; the count may only fall).
Triage: critical and KEV-listed vulnerabilities become `security` issues with deadlines; the rest go into `docs/security-exceptions.md` with owners and expiry dates.

## 3. Reconstruct the knowledge
- Register existing docs, READMEs, tickets and wikis as sources and extract them (`ratchet-source-extract` skill).
- Interview the people who know the system, including ops (`ratchet-sme-interview` skill).
- Write ADRs for the important decisions you discover, with status **Recovered**.
- Start `docs/glossary.md` from the names the code and the people actually use.
- Write `docs/threat-model.md` for the system as it is, and `deploy/requirements.yml` for what it needs to run.

## 4. Map the modules
Draw the current boundaries and interfaces (a short `docs/architecture.md` is enough). Mark the deep modules and the tangles. Run the `ratchet-architecture-review` skill for a first list of improvements.

## 5. Make the first change areas testable
Before changing any area, add **characterization tests** that pin down its current behavior, including the odd parts. Commit them on `chore/` branches. Only then change behavior.

## 6. Wire conventions for new code
Use the `ratchet-conventions` skill, with baselines for the old code, so new code meets the bar and old code can't get worse.

## 7. Open the board
Turn the triaged findings, the improvement list and the first requested changes into issues (`ratchet-slice-prd` skill), and start the slice loop.
