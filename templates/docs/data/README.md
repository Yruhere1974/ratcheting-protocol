# Data dictionary

Phase 1, step 3. Real schemas first; simulate only where real data is unavailable or too sensitive.

## Systems of record and integrations

| System | Owner | Direction | Schema source | Notes |
|---|---|---|---|---|
| [e.g. ERP] | [team] | read | [S05 export spec] | [volumes, refresh cadence] |

## Entities

### [Entity name — glossary term]

| Field | Type / format | Required | Allowed values | Sensitivity | Source | Notes on real data |
|---|---|---|---|---|---|---|
| [customer_id] | [string, 8 digits] | yes | — | internal | [S05 p.3] | [leading zeros dropped in exports] |

**Sensitivity levels:** `public` · `internal` · `confidential` (business-sensitive) · `personal` (identifies a person) · `restricted` (financial, health, government ID, credentials). Fields marked `personal` or `restricted` are never logged and never appear in fixtures with real values.

**Volumes:** [rows today, growth, peak rates]

## Synthetic data

- **Generator:** `[path/to/generator]`, seed `[fixed seed]`. Run: `[command]`.
- **Output is labeled synthetic** (`[how: file names, a flag column, a DB name suffix]`).
- **Scenarios** — each traces to a rule or exception:

| Scenario | Rule / exception | Source | Count |
|---|---|---|---|
| [Customer with two shipping addresses] | [Rule R4] | [interview 2026-11-12 @14:30] | [50] |

- **Test users:** one per role in `docs/threat-model.md`.
- **SME review:** [name, date, verdict, what was added afterwards]
