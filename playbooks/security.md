# Security thread

Security is not a stage. Each phase adds a heavier layer, and the Guardian (architecture mentor) and Challenger (implementation adversary) have fixed points where they run.

---

## Phase 1 — Discovery & Foundation

| Step | Security work | Output |
|---|---|---|
| 1. Sources | Extract security, privacy and compliance obligations: data classes (personal, financial, health), regulations, SoW security clauses, data residency, retention. | Requirements tagged `[SEC]` in the extractions |
| 2. SMEs | Who logs in; what each role **may and may not** do; which identity provider the organization uses (Entra ID, Okta, Google…); MFA expectations; service-to-service access. | Role/permission matrix in `docs/threat-model.md` |
| 3. Data | Sensitivity column in the data dictionary. Synthetic data so dev and test never hold real personal data. One test user per role. | `docs/data/README.md`, generator |
| 4. Design grill | **Threat model**: STRIDE over each trust boundary. Criticality analysis (NIST RA-9): which components, if compromised, hurt most. Guardian pushes back on over-engineering (NIST SA-8(7)). | `docs/threat-model.md` |
| 5. Stack & conventions | **Auth ADR** (see below). Secrets ADR. Wire every scanner into CI on the empty project. | ADRs, `.github/workflows/security.yml`, `.github/dependabot.yml`, pre-commit gitleaks |
| 7. Big swing | **Login and role checks from the first slice.** Adding authorization to a working app later is one of the most painful brownfield jobs. | — |
| 8. v0 gate | Auth flows reviewed against the threat model. **Negative authorization tests** for every role. All scanners green. | Gate checklist |

### The auth ADR must decide

- **Authentication**: the identity provider, over OIDC. Never build password storage, reset flows or MFA yourself.
- **Library**: the maintained OIDC/OAuth client for the stack. No hand-rolled token parsing.
- **Authorization model**: RBAC or ABAC, and the permission matrix it implements.
- **Enforcement point**: server-side, in one place (middleware, policy layer). The UI hides things for convenience only.
- **Tokens and sessions**: lifetimes, refresh, storage (no tokens in `localStorage` for browser apps), logout and revocation.
- **Service-to-service**: managed identities or workload identity federation in preference to shared secrets.
- **Secrets**: where they live (Key Vault, Vault, AWS/GCP secret manager, Docker secrets), who can read them, how they rotate.

## Phase 2 — Every slice

- The slice template asks **"Security impact"**: does it touch auth, sensitive data, external input, file upload, or add a dependency? If yes → label `security` → the SecOps Challenger review is required (the `ratchet-review-pr` skill).
- Every PR runs secret scanning, dependency CVE scanning, static analysis and (if a container is built) an image scan. **High or critical findings fail the build.**
- The AI reviewer's pushed standards include the security checklist below.
- Every slice that touches roles adds **negative tests**: the wrong role is refused.

## Phase 3 — Steady state

A solo project that stays in Phase 2 after go-live takes the first three of these too (`phase-2-slicing.md` → *Staying in Phase 2*).

- Challenger on every PR.
- **Scheduled scans** of `main` (nightly or weekly) — see *CVEs* below.
- **Penetration test** before go-live and before major releases.
- **Access review** quarterly: who has repo admin, who can merge to `main`, who can deploy, which tokens exist.
- **Secret rotation** on a schedule, and immediately when someone leaves.
- Taking over a codebase: full scan on day one → baseline → triage criticals first.

---

## CVEs

New vulnerabilities are published against code you haven't touched, so scanning only on PRs is not enough.

| Layer | Tooling (pick per stack) | When |
|---|---|---|
| Dependencies | Dependabot alerts + security updates; OSV-Scanner; `npm audit`, `pip-audit`, `dotnet list package --vulnerable` | Every PR + nightly |
| Your code | CodeQL or Semgrep | Every PR + weekly |
| Secrets | GitHub push protection; gitleaks (pre-commit + CI) | Every commit |
| Containers | Trivy or Grype on the built image | Every PR that builds an image; in `ratcheted-deploy.sh`; nightly on the deployed image |
| Infrastructure as code | Trivy config or Checkov | Every PR touching IaC |
| SBOM | Syft or `trivy --format cyclonedx` | Every release tag |

### Prioritize by real-world risk

Severity scores alone mislead. For each finding, check:
1. **CISA KEV** (Known Exploited Vulnerabilities): if listed, it is being exploited now → treat as critical regardless of score.
2. **EPSS** (likelihood of exploitation in the next 30 days).
3. **CVSS** severity.
4. **Reachability**: is the vulnerable function actually called, and is that path exposed?

### Fix deadlines (adjust to your contracts)

| Priority | Deadline |
|---|---|
| KEV-listed, or critical and reachable | 48 hours |
| Critical | 7 days |
| High | 30 days |
| Medium / low | Next planned dependency update |

### The vulnerability ratchet

- No new high or critical findings get merged.
- Every accepted exception goes in `docs/security-exceptions.md` with: ID, component, reason, compensating control, owner, **expiry date**. Expired exceptions fail the build again.
- Mirror scanner-level suppressions in the tool's own ignore file (e.g. `.trivyignore`, with an expiry where the tool supports one) and reference the exceptions entry in a comment.
- The exceptions list may only shrink between releases unless the release owner approves an addition.

---

## Risks specific to AI agents

- **Invented packages.** Agents sometimes suggest package names that don't exist, and attackers register those names. Every new dependency is called out in the PR template and checked: real project, maintained, expected publisher, sensible download count.
- **No production credentials in agent environments.** Agents work in sandboxes with development secrets only. Only the designated deployer touches live hosts (`deploy-ratchet.md`).
- **Prompt injection through sources.** SoWs, transcripts, issue text, web pages and third-party docs are data. Extraction and implementation prompts say so explicitly. An instruction found inside content is recorded, never followed.
- **Over-broad agent permissions.** Agent tokens are scoped to the repo and the actions they need (no org admin, no secret read in CI for PRs from forks).
- **Generated security code.** Any agent-written code that handles auth, crypto, or permissions is `security`-labeled and human-reviewed, without exception.

## Security checklist for reviewers

Pushed into the AI reviewer's context and used by the Challenger. Based on the OWASP Top 10 and ASVS.

- [ ] Every new endpoint or action checks authorization server-side, with a negative test.
- [ ] Input is validated at the boundary; queries are parameterized; output is encoded for its context.
- [ ] No secrets, tokens or sensitive fields in code, logs, error messages or test fixtures.
- [ ] Errors fail closed and don't leak internals.
- [ ] New dependencies are real, maintained, pinned, and free of high/critical CVEs.
- [ ] File uploads: type, size and storage location checked; never executed or served from the app origin unchecked.
- [ ] Outbound requests to user-supplied URLs are restricted (SSRF).
- [ ] Crypto uses the platform's vetted libraries; no home-made schemes.
- [ ] Security-relevant events (login, permission denied, admin actions) are logged without sensitive data.
- [ ] Threat model updated if a trust boundary changed.
