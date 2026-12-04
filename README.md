# Ratcheting Protocol

An operating model for building software with AI agents, where progress only moves forward: every working feature, quality baseline and security baseline is locked in, like the click of a ratchet.

It combines:
- the **Ratcheting** rules (GitFlow, tags as clicks, explicit handoffs),
- the **BMad Method** personas (Analyst, Architect, Developer, Scrum Master, Guardian, Challenger),
- Matt Pocock's **Real Engineering Loop** and **Software Factory** ideas (see `reference/`),
- a phased model where rigor grows with the codebase's age and the team's size.

## Layout

```
RATCHETING.md           Core rules, phase map, check-in levels. Every agent reads this every session.
MANAGER_NOTES.md        This repo's own handoff notes.
ratchet.yml             This repo's own mode (phase, check-in level).
playbooks/              Read when you reach that phase or topic.
  modes.md                Tracking the mode in ratchet.yml and knowing when to switch
  checkin-levels.md       Work types (branch prefix → process), spikes, previews, check-in levels 0/1/2, releases, hotfixes
  phase-1-discovery.md    Sources → SMEs → data → grill → conventions → PRD → big swing → v0 gate
  phase-2-slicing.md      Issues, vertical slices, pickup rule, logging
  phase-3-brownfield.md   Brakes, quality/CVE ratchets, AFK agents, taking over a codebase
  scaling-team.md         Going from one developer to many
  security.md             The security thread through all phases
  deploy-ratchet.md       Isolated build-verify-merge-tag-swap
  infra.md                Infrastructure: one discovery, two build tracks, the contract
skills/                 ratchet-* skills (SKILL.md + references/templates). Installed into each project's
                        .claude/skills/, with /ratchet:<name> commands generated for Gemini CLI.
templates/              Copied into each new project by tools/new-project.sh.
templates-infra/        Overlay for infrastructure repos (--profile infra): plan/apply/drift workflows, infra/ layout.
tools/
  new-project.sh          Scaffold a project from templates/
  setup-repo.sh           Apply a check-in level's GitHub setup: rulesets, merge settings, labels, security, Projects board
  setup-labels.sh         Create the protocol's GitHub labels in a repo (also run by setup-repo.sh)
  ratchet-status.sh       Mode, switch signals and drift; --whereami (which process applies); PR and pre-commit checks
  ratcheted-deploy.sh     The Deploy Ratchet, plus --preview environments for any branch
reference/              Infographics: The Ratcheting Protocol, its process flow, Software Factory, Real Engineering Loop
```

## Starting a project

```bash
tools/new-project.sh /path/to/new-project "Project Name"
cd /path/to/new-project
git init -b main && git checkout -b develop
# then, once the GitHub repo exists and main + develop are pushed:
.ratchet/tools/setup-repo.sh owner/repo --dry-run   # preview
.ratchet/tools/setup-repo.sh owner/repo             # level comes from ratchet.yml
```

Then fill in the owners in `ratchet.yml`, install the pre-commit hooks, write the Intent in `MANAGER_NOTES.md`, and follow `playbooks/phase-1-discovery.md`.

At any point, `.ratchet/tools/ratchet-status.sh` shows the project's mode, whether a switch is recommended, and any drift. On a working branch, `.ratchet/tools/ratchet-status.sh --whereami` says exactly which process applies.

An infrastructure repo? Add `--profile infra` to both commands (`new-project.sh --profile infra …`, `setup-repo.sh … --profile infra`) and read `playbooks/infra.md`.

Taking over an existing codebase instead? Copy the templates the same way, set the phase to 3, and start at *Taking over a codebase* in `playbooks/phase-3-brownfield.md`.

## Versioning the protocol

The protocol is ratcheted like code: changes go through `develop`, and each release is tagged `vYYYY.MM.DD-description`. Each project records the version it follows at the top of its `MANAGER_NOTES.md`, so you can see which projects are behind when the protocol changes.

Recommended: mark this GitHub repo as a **template repository**, so new projects can also be created from it in the GitHub UI.
