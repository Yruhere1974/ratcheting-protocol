# Conventions

Decided in Phase 1 step 5 (the `ratchet-conventions` skill). **The config files are the source of truth**; this page explains why. If a convention here isn't enforced by a tool, say so and say why.

| Area | Convention | Why | Enforced by |
|---|---|---|---|
| Code naming | [e.g. C#: PascalCase types/members, camelCase locals] | Language norm | [.editorconfig + analyzers] |
| Database | [snake_case, plural tables, `<entity>_id` keys] | | [migration lint / review] |
| API / JSON | [camelCase] | | [serializer settings] |
| **Case conversion** | Only in [ORM mapping / serializer config] | One place to look | [review] |
| Domain names | Glossary terms only | Shared language | [review; glossary updated in same PR] |
| Env vars | `[PREFIX]_UPPER_SNAKE` | | [config loader validation] |
| Formatting | [formatter] | Never debated | [pre-commit + CI] |
| Linting | [linter + rule set], warnings as errors | | [pre-commit + CI + agent hook] |
| Types | [strict settings] | | [CI] |
| Tests | [framework, location, naming, run-one-test command] | | [CI] |
| Logging | [library, structured format, levels] — never log `personal`/`restricted` fields | Privacy | [lint rule / review] |
| Errors | [pattern] | | |
| Commits | Conventional Commits | Readable history, changelogs | [commit-msg hook] |
| Branches | `feature/<n>-slug`, `fix/<n>-slug`, `chore/`, `docs/`, `release/<yyyy.mm.dd>`, `hotfix/` (`.ratchet/playbooks/checkin-levels.md`) | Traceability; GitFlow | `ratchet-status` workflow + `ratchet-branch` pre-commit hook |
| Merging | Squash into `develop`; merge commits for back-merges; `main` only by fast-forward after verification | One revertible commit per issue | Branch protection (Level 2) |
| Dependencies | New packages called out in PR; [who approves] | Invented-package risk | [PR template + review] |

## Agent hooks
[How the coding agent runs the formatter and linter after each edit, e.g. Claude Code `PostToolUse` hook in `.claude/settings.json`.]
