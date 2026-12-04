# Threat model

- **Last reviewed:** YYYY-MM-DD by [Guardian / name]
- **Update when:** a trust boundary, role, integration or data class changes.

## Roles and permissions
From SME capture. Every row has negative tests.

| Role | Can | Cannot | Source |
|---|---|---|---|
| [Clerk] | [view orders; create refund request] | [approve refunds; see other regions' customers] | [interview @22:40] |

## Data classes
See the sensitivity column in `docs/data/README.md`. Restricted data here: [list].

## Trust boundaries

| # | Boundary | Who/what crosses it | Authn | Authz enforced at |
|---|---|---|---|---|
| B1 | Browser ↔ API | Users | OIDC via [IdP] | API policy layer |
| B2 | API ↔ Database | App identity | Managed identity | DB roles |
| B3 | CI/CD ↔ Hosts | Designated deployer | [method] | [where] |

## Threats (STRIDE)
Keep only threats that are plausible for this system.

| ID | Boundary | STRIDE | Threat | Control | Implemented in | Test |
|---|---|---|---|---|---|---|
| T1 | B1 | Elevation | User calls an admin endpoint directly | Server-side role check | [module] | [test name] |

## Criticality analysis (NIST RA-9)

| Component | Impact if compromised | Criticality |
|---|---|---|

## Guardian notes
[Controls rejected as over-engineering, and why (NIST SA-8(7)).]

## SecOps Challenger audit notes
[Date — PR/issue — finding — outcome]
