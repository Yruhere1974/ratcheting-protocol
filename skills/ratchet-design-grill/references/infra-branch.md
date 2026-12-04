# The infrastructure branch of the design grill

Infrastructure decisions are made in the same grill as the application design, because they come from the same sources and change the app (hosting changes auth, residency changes the data model, the client's change process changes release cadence). Ask these as numbered questions with recommended answers, like the rest of the grill. Facts come from the extractions and the ops SME interview; decisions come to the owner.

## 1. Who owns the infrastructure?

| Situation | Consequence |
|---|---|
| The client provides hosting; we deploy to it | No infra repo. Capture constraints and write the contract only. |
| This app needs its own infrastructure | A sibling infra repo (`new-project.sh --profile infra`), built as a second track from Phase 1 step 5 |
| A shared platform serving several apps | A separate infra project with its own Phase 1; this app consumes its contract |

Recommend the lightest option the sources allow.

## 2. Decisions

| Decision | Typical options | Recommend by default when… |
|---|---|---|
| Hosting target | Linux host + Docker Compose; Azure (App Service / Container Apps / AKS); AWS; client data centre | The client already runs it, or the smallest thing that meets the sizing |
| IaC tool | Terraform / OpenTofu; Bicep (Azure only); Pulumi; Ansible for plain hosts | The client's existing standard; Bicep for Azure-only shops; Ansible for single Linux hosts |
| Environments | dev/preview, staging, prod | dev/preview + staging by the v0 gate; prod as a Phase 2 slice before the first release |
| Workload identity | Managed identity / workload identity; service principals; static keys | Managed or federated identity; never static keys |
| Deploy identity | One pipeline identity via OIDC from GitHub Actions; a deploy key on a host | OIDC; the deploy key only for plain hosts. Agents never hold it. |
| Secrets store | Key Vault, AWS Secrets Manager, Vault, Docker secrets | The platform's native store |
| Network | Public with WAF; private endpoints; VPN to client systems | Whatever the client's firewall rules in the sources require |
| Data residency | Region(s) | From the SoW and compliance obligations, never assumed |
| Observability | Platform logs/metrics; OpenTelemetry; client SIEM | Platform native, plus structured app logs with correlation IDs |
| Backup and restore | Platform backups; snapshots; export jobs | Meets the retention rules from the data step; a restore drill in Phase 3 |
| Change process | Free; change tickets; change windows | Exactly what the client's IT policy says; it sets release cadence |
| Cost ceiling | Monthly budget | From the SoW or the owner; add a budget alert |

## 3. Trust boundaries to add to the threat model

- Pipeline ↔ cloud or host (deploy identity)
- App ↔ secrets store
- App ↔ each managed service (database, storage, queues)
- Admin access paths (who can reach production, how)

## 4. Spikes worth running

Typical infra unknowns that deserve a `spike/` branch before deciding:
- Can we get a managed identity / service principal in the client's tenant, and with what approval?
- Can the client's firewall reach the systems we integrate with?
- Will the chosen tier handle the sizing from the data step?

## 5. Output: the contract draft

Write `deploy/requirements.yml` (template in the project): ports, health endpoint, environment-variable and secret **names**, managed services, sizing. The infra track provides it; the app's deploys check against it. Changes to it later go infra-first: two linked issues, the infra PR merged before the app PR.
