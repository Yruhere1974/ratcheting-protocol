# Source register

Every document that informs this project is registered here before it is used. Raw files that contain client names, rates or personal details live in `docs/sources/raw/` (git-ignored) or a private store. Only this register, the extractions and the interview write-ups are committed.

**Authority** (highest first): `contract` (signed SoW, MSA) › `spec` (approved requirements) › `sme` (SME interview) › `transcript` (meeting recording) › `note` (informal notes, emails). At the same level, newer beats older.

| ID | Title | Date | Owner | Authority | Location | Sensitive? | Extracted |
|---|---|---|---|---|---|---|---|
| S01 | [e.g. Statement of Work v2] | YYYY-MM-DD | [person/org] | contract | raw/sow-v2.pdf | yes | [extractions/S01.md](extractions/S01.md) |

## Folders
- `raw/` — original files, not committed.
- `extractions/` — one file per source, produced with the `ratchet-source-extract` skill.
- `interviews/` — SME interview plans and write-ups, produced with the `ratchet-sme-interview` skill.
