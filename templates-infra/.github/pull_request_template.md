Closes #

**Environments affected:** dev | staging | production  **Domain:** infra
<!-- Branch: feature/<n>-slug or fix/<n>-slug. The plan is posted on this PR by the infra-plan check. -->

## What changes, in plain words
<!-- Per environment: created / changed / destroyed. Copy the "Plan:" lines from the infra-plan comment. -->

## Destroys or replacements
<!-- "None", or each resource, why, and whether data is at risk. Any stateful replacement needs the owner's explicit approval below. -->

## Security impact
<!-- Identity, network exposure, secrets, permissions. Anything here → `security` label and a SecOps Challenger review. -->

## Contract
<!-- Does this provide something an app needs (deploy/requirements.yml)? Link the app issue. Infra merges and applies first. -->

## Cost
<!-- Expected monthly change, if known. -->

## Checklist
- [ ] Plan reviewed for every affected environment; no surprises
- [ ] No secrets in code or variables files; secrets come from the store
- [ ] No access widened "temporarily"
- [ ] Tags/labels on new resources (environment, owner, cost centre)
- [ ] No apply was run by hand or by an agent

## Ratchet log
Ratcheted [X] into [repo] — develop @ <sha>; applied to dev + staging by the pipeline. Remaining: <in flight>.
