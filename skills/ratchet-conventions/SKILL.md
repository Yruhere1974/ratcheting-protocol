---
name: ratchet-conventions
description: "Decide the stack, auth, naming and case per layer, formatter, linter, tests, logging and security tooling, then wire the enforcement (configs, pre-commit, agent hooks, CI) on an empty project. Use in Phase 1 step 5 on the chore/v0-skeleton branch."
---

# Stack & conventions

*Phase 1, step 5. Architect persona. Same style as the design grill: numbered questions, each with a recommended answer that "yes" accepts. Recommend the idiomatic default for the chosen language unless the project has a reason not to.*

---

Read the ADRs, `docs/threat-model.md` and `docs/data/README.md`. Then settle, in this order:

## 1. Stack
Language(s), framework(s), database, hosting, container base images. Justify each against the target ecosystem (e.g. .NET for Microsoft-centric clients). → **Stack ADR** with pros and cons.

## 2. Auth and secrets
Follow the checklist in `playbooks/security.md` → *The auth ADR must decide*. → **Auth ADR**, **Secrets ADR**.

## 3. Naming and case, per layer

| Layer | Decide |
|---|---|
| Code identifiers | Language norm (Python `snake_case`, TS/JS `camelCase`, C#/Java `PascalCase` types and members, Go exported `PascalCase`) |
| Database | Table and column case; singular or plural tables; key naming (`id`, `<entity>_id`) |
| API / JSON fields | `camelCase` or `snake_case`; enum value style |
| Files and folders | Case and separators per language norm |
| Environment variables | `UPPER_SNAKE_CASE`, with a project prefix |
| Branches and tags | `feature/<issue>-slug`, `fix/<issue>-slug`, `chore/slug`, `docs/slug`, `release/<yyyy.mm.dd>`, `hotfix/slug` (see `playbooks/checkin-levels.md`); tags `vYYYY.MM.DD-description` |

**Where case conversion happens:** name the single place (ORM mapping, serializer settings) where DB, code and JSON cases are translated. Nowhere else converts by hand.

**Domain names:** identifiers use the glossary terms. If code needs a term that isn't in the glossary, the glossary gets it in the same PR.

## 4. Formatting, linting, types
- One formatter, never debated (Prettier, `ruff format`, `dotnet format`, `gofmt`).
- Linter and rule set (typescript-eslint, Ruff, Roslyn analyzers + `.editorconfig`, golangci-lint), plus any custom rules the design calls for (e.g. module boundary rules).
- Strictness: TypeScript `strict`, pyright/mypy strict, C# nullable enabled, warnings as errors in CI.

## 5. Tests
Framework, where tests live, naming, how to run one test, the merge bar (all green; changed-lines coverage floor if any), how the synthetic data generator is used as fixtures.

## 6. Logging and errors
Structured logging library and format; levels and when to use each; **fields that must never be logged** (from the data dictionary's sensitivity column); error handling pattern; correlation IDs.

## 7. Git and PRs
Conventional Commits types used; PR size guidance; what the PR template requires.

## 8. Security tooling
Secret scanning (gitleaks + push protection), dependency scanning (Dependabot + the stack's audit tool or OSV-Scanner), static analysis (CodeQL or Semgrep), container scan (Trivy), dependency policy (who approves a new package).

---

## Then wire it up (on the empty project)

1. Formatter and linter configs; `.editorconfig`.
2. `.pre-commit-config.yaml`: formatter, linter, gitleaks (the `ratchet-branch` hook is already there).
3. **Agent hooks**: configure the coding agent to run the formatter and linter after each edit, so it fixes violations while it still has the context. See `references/agent-hooks.md` for the Claude Code `PostToolUse` hook and per-stack commands.
4. Fill in the stack steps in `.github/workflows/ci.yml` and `security.yml`.
5. `.github/dependabot.yml` ecosystems.
6. Write `docs/conventions.md`: the decisions above, each with a one-line *why*, pointing at the config file that enforces it.
7. Push; CI must pass on the empty project. Tag `vYYYY.MM.DD-v0-skeleton` and log the click.
