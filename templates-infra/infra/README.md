# Infrastructure

This repo follows the Ratcheting Protocol's **infra profile** (`.ratchet/playbooks/infra.md`). Agents and people change code and read plans; **only the pipeline applies**.

## Layout

```
infra/
  modules/            reusable modules, one per platform concern
  envs/
    dev/              thin: calls modules with dev's values; backend.tf holds dev's remote state
    staging/
    production/
contracts/            the deploy/requirements.yml files of the apps this repo serves (copies, for reference)
```

## Flow

| When | What runs | Who approves |
|---|---|---|
| Every PR | `infra-plan`: fmt, validate, tflint, Trivy config, plan per environment posted on the PR | PR review (destroys/replacements: the owner, explicitly) |
| Merge to `develop` | `infra-apply` → dev, then staging; a second plan must be empty | — |
| Tag `v*` on `main` | `infra-apply` → production plan, **reviewer approves in the `production` environment**, apply exactly that plan | Production reviewer |
| Nightly | `infra-drift`: plan against live; drift opens an issue | — |

## Before the first PR (Phase 1 step 5)

1. Configure remote state in each `infra/envs/<env>/backend.tf` and delete the `RATCHET: backend not configured` line. CI fails until you do.
2. Create OIDC identities in the cloud: a **read-only plan** identity, a **non-production apply** identity trusted for the `staging` environment, and a **production apply** identity trusted only for the `production` environment. Store their IDs as repository variables (not secrets: OIDC needs no keys), then uncomment the login steps in the three workflows.
3. Run `.ratchet/tools/setup-repo.sh <owner/repo> --profile infra` to create the `staging` and `production` environments with a required reviewer on production.

## Using another tool

The workflows default to Terraform (OpenTofu: use `opentofu/setup-opentofu` and `tofu`). For other tools, keep the same jobs and gates and replace the commands:

| Step | Terraform / OpenTofu | Bicep (Azure) | Ansible (plain hosts) |
|---|---|---|---|
| Format | `fmt -check` | `bicep format` (then `git diff --exit-code`) | `ansible-lint` |
| Validate / lint | `validate`, `tflint` | `bicep lint`, `az bicep build` | `--syntax-check` |
| Plan | `plan -out` | `az deployment group what-if` | `--check --diff` |
| Apply | `apply tfplan` | `az deployment group create` | `ansible-playbook` |
| Drift | `plan -detailed-exitcode` | `what-if` showing changes | `--check --diff` showing changes |
| Misconfig scan | Trivy config / Checkov | Trivy config / Checkov (ARM) | — |
