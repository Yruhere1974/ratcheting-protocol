---
name: ratchet-retro
description: "Run a retrospective that improves the system, not just the code: gather what each review layer caught and what slipped through (bugs, incidents, failed deploys, reverted PRs), find the rule, prompt, lint rule, test or check that would have caught each, and turn them into issues. Use after every release from Phase 2 on, and after any incident or hotfix."
---

# Retro

The question for every escape is not "who made the mistake" but **"which part of the system should have caught it, and why didn't it?"** Agents will repeat a mistake forever unless a rule, a check or a prompt changes.

## 1. Gather the evidence (since the last retro or release)
- Merged PRs and their review comments: what did the AI reviewer, the Challenger and the human each catch? (`gh pr list --state merged --search "merged:>YYYY-MM-DD"`)
- Bugs and hotfixes opened since (`gh issue list --label bug`), and any reverted commits.
- Failed CI runs that took more than one attempt to fix.
- Deploy outcomes: verification failures (exit 1), unhealthy swaps (exit 2).
- Drift, new vulnerability exceptions, lint-baseline changes.
- Anything the team or SMEs flag.

## 2. Classify each escape
Fill `templates/retro.md`. For each escape, name the earliest layer that **should** have caught it:

| Layer | Typical fix |
|---|---|
| Sources / SME capture | A question added to the interview guide; a glossary term |
| Design / ADR | An ADR, or a clearer module boundary |
| Slice | A better acceptance test in the slice template |
| Conventions | A new lint rule, a boundary rule, a type constraint |
| Tests | A missing test pattern; mutation testing on a fragile module |
| Review | A line added to the reviewer's pushed standards or the security checklist |
| Prompt / skill | A change to the skill the agent followed |
| Deploy / infra | A health check, a contract field, a preview step |

Prefer fixes that **enforce** over fixes that remind. ("Enforced, not remembered.")

## 3. Also keep
What worked well and should stay, so changes don't break it.

## 4. Act
- Each agreed fix becomes an issue (`chore/` or `docs/` work), labeled and assigned, with the escape linked.
- Protocol-level fixes (a skill, a playbook) go to the protocol repo as an issue, so every project benefits.
- Record the retro in `MANAGER_NOTES.md` → *Handoff* (one line plus the link to the retro file in `docs/retros/`).
