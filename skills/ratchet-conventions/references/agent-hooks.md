# Agent hooks: let the coding agent run the checks itself

An agent fixes a lint error best while it still has the context, so run the formatter and linter after every edit rather than only in CI.

## Claude Code (`.claude/settings.json`)

Merge a `PostToolUse` hook into the project's settings. It runs after file edits; replace the command with the stack's fast check (format + lint on changed files only, so it stays quick):

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write|MultiEdit",
        "hooks": [
          { "type": "command", "command": "bash scripts/agent-check.sh" }
        ]
      }
    ]
  }
}
```

A typical `scripts/agent-check.sh`:

```bash
#!/usr/bin/env bash
# Fast checks after an agent edit. Non-zero exit shows the output to the agent.
set -e
# Python:      ruff format . && ruff check --fix .
# TypeScript:  npx prettier --write . >/dev/null && npx eslint . --max-warnings 0
# .NET:        dotnet format --verify-no-changes
```

Keep the project's `SessionStart` hook (it runs `ratchet-status.sh` and `--whereami`) when merging.

## Gemini CLI

Gemini CLI has its own settings and hook support depending on the version. If yours has no post-edit hook, add the same check to the `ratchet-implement-slice` step "Check", which every session already runs before opening a PR.

## Per-stack snippets

| Stack | Format | Lint | Types |
|---|---|---|---|
| Python | `ruff format` | `ruff check` | `pyright` (strict) |
| TypeScript | `prettier --check` | `eslint --max-warnings 0` (typescript-eslint) | `tsc --noEmit` (strict) |
| .NET | `dotnet format --verify-no-changes` | Roslyn analyzers, warnings as errors | nullable enabled |
| Go | `gofmt -l` | `golangci-lint run` | (compiler) |
