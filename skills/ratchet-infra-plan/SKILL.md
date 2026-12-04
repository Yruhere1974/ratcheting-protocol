---
name: ratchet-infra-plan
description: "Implement one infrastructure slice in an infra repo: branch, change the IaC, produce and explain the plan in the PR, pass format, validate, lint, policy and misconfiguration checks, and hand the apply to the pipeline. Agents write code and plans; they never apply. Also handles contract changes (deploy/requirements.yml) infra-first. Use for any infra/ or domain:infra issue."
---

# Infra slice

In an infra repo the "test" for a change is **a plan that shows exactly the intended diff and passes the policy checks**. The apply belongs to one identity: the pipeline (via OIDC) with a human approving production. See `playbooks/infra.md`.

The repo's workflows do the heavy lifting: `infra-plan` posts the plan on every PR (and labels destroys `hitl`), `infra-apply` applies dev and staging on merge and production on a tag after a reviewer approves, `infra-drift` checks live every night.

## 1. Sync and pick up
As in `ratchet-implement-slice`: read `ratchet.yml`, run `tools/ratchet-status.sh`, assign the issue (the lock), branch `feature/<n>-slug` or `fix/<n>-slug`, run `--whereami`.

## 2. Change the code
- Follow the repo's module structure; one environment's change shouldn't edit another's files.
- Names from the glossary; tags/labels as the conventions say (owner, environment, cost centre).
- **No secrets in code or variables files.** Reference the secrets store.
- Never widen network access or permissions "temporarily".

## 3. Check locally (read-only credentials only)
| Tool | Format | Validate / lint | Plan |
|---|---|---|---|
| Terraform / OpenTofu | `terraform fmt -check` | `terraform validate`, `tflint` | `terraform plan -out=plan.tfplan` |
| Bicep | `bicep format` | `bicep lint` / `az bicep build` | `az deployment group what-if` |
| Ansible | `ansible-lint` | `--syntax-check` | `--check --diff` |

Plus the misconfiguration scan (`trivy config .` or `checkov -d .`) and any policy-as-code checks the repo defines.

If you don't have read-only credentials for planning, stop and let the pipeline produce the plan in the PR. **Never use apply-capable credentials, and never run apply.**

## 4. Open the PR with the plan explained
The PR body says, in plain words:
- What will be **created, changed and destroyed**, per environment (copy the plan summary).
- Anything **destroyed or replaced**: why, and whether data is at risk. Any replacement of a stateful resource needs the owner's explicit approval.
- Security impact: identity, network, secrets, public exposure. Any → `security` label.
- Estimated cost change, if the repo has a cost check.

## 5. Contract changes go infra-first
If the change provides something an app needs (a new secret name, a queue, a port), update `deploy/requirements.yml` in the **app** repo's issue too:
1. Infra PR (this one) merges and applies first.
2. Then the app PR that depends on it.
Link the two issues both ways.

## 6. Hand off
After merge, the pipeline applies to staging; production applies wait for the required reviewer in the GitHub environment. Report the result on the issue. If the post-apply plan isn't empty (drift or a partial apply), open a `bug` issue at once.
