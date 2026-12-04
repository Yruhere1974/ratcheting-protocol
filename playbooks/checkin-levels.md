# Work types and check-in levels

Two things decide how a piece of work is done and merged:

1. **The work type**, named by the **branch prefix**. It selects the process: which prompt, which checks, how it merges.
2. **The check-in level** (`checkin_level` in `ratchet.yml`). It sets how strict merging is, and follows how many writers work at once.

Add the issue's labels (`afk`/`hitl`, `security`, domain) and you have the whole answer. **`tools/ratchet-status.sh --whereami`** prints it for the current branch:

```
Mode:    Phase 2 · Level 2 (team flow)
Branch:  fix/57-null-due-date  → work type: fix
Issue:   #57 Due date crashes when empty
         labels: hitl, security, domain:logic · assigned: alice
Do:      reproduce first: a failing regression test, then the fix (skill ratchet-implement-slice)
Checks:  ci, security, ratchet-status; the PR must add or change a test
Merge:   squash into develop, after an independent approval (not the person who drove the work)
Extra:   security label → SecOps Challenger review required (skill ratchet-review-pr)
Extra:   hitl → work it with the owner; the agent doesn't merge it
```

Agents run it during *Sync first*, so every session starts by knowing which process it's in.

---

## Work types

### Step 1: what are you doing?

| You are… | Branch | Cut from |
|---|---|---|
| Exploring an unknown; the code will be thrown away | `spike/<topic>` | `develop` |
| Building the Phase 1 foundation (one branch per attempt) | `swing/<variant>` | `develop` |
| Adding behavior from an issue | `feature/<issue>-slug` | `develop` |
| Fixing a bug that isn't live yet | `fix/<issue>-slug` | `develop` (or a `release/*` branch) |
| Fixing something live and urgent | `hotfix/<slug>` | `main` |
| Changing tooling, CI, dependencies or the mode | `chore/<slug>` | `develop` |
| Changing documentation only | `docs/<slug>` | `develop` |
| Stabilizing a release (Level 2) | `release/<yyyy.mm.dd>` | `develop` |

Lowercase, hyphens, issue number first: `feature/42-points-on-dashboard`. Prefixes match Conventional Commit types, so branches and history read the same way. Dependabot's own branches are always allowed.

### Step 2: the work type sets the process

| Type | Process | Must have (enforced in the PR check) | Merge |
|---|---|---|---|
| `spike/` | Time-boxed. The question goes in the first commit message. | An ADR or note recording the answer | **Never.** Archive it as a tag. |
| `swing/` | Phase 1 step 7 big swing | Story coverage table; full CI. Refused after Phase 1. | The chosen swing: merge commit into `develop` after the v0 gate. The others: archived. |
| `feature/` | the `ratchet-implement-slice` skill | Acceptance tests first | Squash into `develop` |
| `fix/` | the `ratchet-implement-slice` skill, **reproduce first** | **A new or changed test** in the PR | Squash into `develop` |
| `hotfix/` | Smallest possible change, from `main` | **A new or changed test**; image scan in the deploy ratchet | Deploy ratchet fast-forwards `main`; back-merge to `develop` |
| `chore/` | Tooling, CI, dependencies, `ratchet.yml` | Dependency changes get the `security` label automatically; `ratchet.yml` changes get `hitl` | Squash into `develop` |
| `docs/` | Docs only | **Only documentation files** in the PR | Squash into `develop` |
| `release/` | Release owner only; fixes only | Deploy ratchet against it | Deploy ratchet fast-forwards `main`; back-merge to `develop` |

Any PR that changes a dependency manifest (`package.json`, lockfiles, `requirements*.txt`, `pyproject.toml`, `*.csproj`, `go.mod`, `Dockerfile`…) gets the `security` label, whatever its type. The test-file pattern can be tuned with `test_paths:` in `ratchet.yml`.

### Spikes

Use a spike when the design grill hits a question nobody can answer from the sources: an awkward integration, a performance limit, the client's identity provider behaving oddly.

1. `git checkout -b spike/<topic> develop`. The first commit message states the question and the time box (`spike: can we page the vendor API past 10k rows? (time box: half a day)`).
2. Build only enough to answer the question. No tests or polish required.
3. Write the answer into an ADR (or the design grill's notes), linking the spike's archive tag.
4. Archive and delete: `git tag archive/<topic> spike/<topic> && git push origin archive/<topic> && git push origin --delete spike/<topic>`.

Spikes never merge; the PR check refuses them. That keeps throwaway code out of the foundation.

### Previews

Any branch can be run as a **preview**, so SMEs, QA and the owner can use it before it merges:

```bash
tools/ratcheted-deploy.sh --preview      <repo_dir> origin/swing/a <project> <service>
tools/ratcheted-deploy.sh --preview-down <repo_dir> origin/swing/a <project>
```

A preview runs in its own worktree and compose project, on ports set by `RATCHET_PREVIEW_OVERRIDE`. Nothing is merged, tagged or deployed live. Previews run on the development or preview host, never the live host. Tear a preview down when its branch merges or is archived.

---

## Check-in levels

**What triggers team procedure is how many writers there are at once, not how many people are on the team.** Two agent sessions in parallel worktrees collide on the same files exactly as two developers would.

| Level | Name | When | In one line |
|---|---|---|---|
| **0** | Direct | Phase 1, one owner | Small doc and setup commits straight to `develop`; skeleton, spikes and swings on branches |
| **1** | Solo branches | Phase 2+, one writer at a time | Every change on a typed branch, PR, self-merge after CI |
| **2** | Team flow | 2+ concurrent writers (people, or one person running parallel agents) | Protected branches, independent review, squash merges, release and hotfix branches |

`tools/ratchet-status.sh` recommends the level from the signals; the lead switches it (see `modes.md`). Phase 2 and later never run at Level 0.

### Level 0 — Direct

- Discovery documents (sources register, extractions, glossary, ADRs, PRD drafts) may be committed straight to `develop`.
- **`chore/v0-skeleton`**: the tooling, CI, linters and auth wiring from Phase 1 step 5 go in their own PR, so they're reviewed on their own terms and the swing's diff shows only product code.
- **`spike/`** branches for risky unknowns, as above.
- **`swing/<variant>`** branches for the big swing, one per attempt (Phase 1 step 7).
- Never commit to `main`. The `v0-skeleton` and `v0` clicks reach `main` by fast-forward (or `tools/ratcheted-deploy.sh`).

### Level 1 — Solo branches

1. Pick up the issue and assign it to yourself (the lock).
2. `git checkout develop && git pull && git checkout -b feature/<n>-slug` (or the right type from the table).
3. Small commits in Conventional Commit form.
4. PR into `develop` with `Closes #<n>`. CI, security CI and the ratchet-status check must pass.
5. Self-merge with **squash**: one commit per issue on `develop`, so each small click can be reverted cleanly. Delete the branch. `security` and `hitl` work waits for the owner's review.
6. Big click: `develop` fast-forwards to `main` and is tagged (by `tools/ratcheted-deploy.sh` if it deploys).

The pre-commit hook (`ratchet-branch`) refuses commits made directly on `develop` or `main` from Level 1 up. On GitHub, `tools/setup-repo.sh <owner/repo> --level 1` makes `develop` require a PR and the required checks, and blocks force pushes and deletion on both branches.

### Level 2 — Team flow

Everything in Level 1, plus:

**Protection** (GitHub rulesets on `develop` and `main`, applied by `tools/setup-repo.sh <owner/repo> --level 2 --deploy-key-bypass`):
- Pull request required; no direct pushes; no force pushes or deletions.
- Required checks: `ci`, `security`, `ratchet-status`.
- At least one approval, from **someone who didn't drive the work**. For agent-written PRs, the person who ran the agent does not count as the independent reviewer on `security` or `hitl` work.
- Code Owner review required (`CODEOWNERS`).
- Stale approvals dismissed when new commits are pushed.
- Branches must be up to date with `develop` before merging, or use GitHub's **merge queue**, which tests each PR against the latest `develop` for you.

**Working rhythm:**
- **Short-lived branches.** Aim to merge within one or two days. Long branches cause most conflicts; if a slice takes longer, it was too big — split it.
- **Rebase on `develop`** before asking for review, and again if it moved a lot. Never rebase a branch someone else is also working on.
- **One worktree per branch** for parallel agent sessions (`git worktree add ../repo-42 -b feature/42-slug origin/develop`), so sessions never share a working copy.
- **WIP limit:** no more than two open PRs per developer.
- The author merges after approval (squash), unless the PR touches `main`, CI, `CODEOWNERS`, `ratchet.yml` or the protocol files: those are merged by the lead.

**Releases** (the release owner):
1. Cut `release/<yyyy.mm.dd>` from `develop` when the set of slices for the release is merged.
2. Only fixes go onto the release branch (`fix/` PRs into `release/*`).
3. Optionally run a preview of it for final acceptance.
4. Run the deploy ratchet against it: `ratcheted-deploy.sh <repo> origin/release/<date> ...`. It verifies in isolation, fast-forwards `main`, tags, and swaps.
5. Merge `main` back into `develop` **with a merge commit** (never squash a back-merge: it breaks the ancestry the next release needs). Delete the release branch.

**Hotfixes** (the release owner or the on-call developer):
1. `hotfix/slug` from `main`; reproduce with a failing test; smallest fix; PR with review as usual.
2. Deploy ratchet against `origin/hotfix/slug`; tag.
3. Merge `main` back into `develop` and any open `release/*`, with merge commits.

---

## Merge strategy summary

| From → into | Strategy | Why |
|---|---|---|
| `feature/`, `fix/`, `chore/`, `docs/` → `develop` | Squash | One revertible commit per issue |
| Chosen `swing/` → `develop` | Merge commit | Keep the big swing's history for later archaeology |
| `spike/`, losing `swing/` | Never merged; archived as `archive/<name>` tags | Keep the learning, not the code |
| `develop` or `release/*` → `main` | Fast-forward (deploy ratchet) | `main` only ever holds verified states |
| `hotfix/*` → `main` | Fast-forward (deploy ratchet) | Same |
| `main` → `develop` / `release/*` | Merge commit | Keep the shared ancestry |

**Avoid** long-lived environment branches (`staging`, `prod`): they drift and invite merging back and forth. Tags, previews and the deploy ratchet do that job.

## Agents and the levels

Agents read `ratchet.yml`, run `--whereami`, and follow it:
- Level 0: may commit discovery documents to `develop`; everything else on a typed branch.
- Level 1+: always on a typed branch; never commit on `develop` or `main`.
- Level 2: rebase on `develop` before opening the PR; never merge their own PR on `security` or `hitl` work; one worktree per session.
- If the branch type doesn't fit the work any more (a fix turned into a feature, a spike turned out to be the real thing), stop and say so. Rename the branch or start the right one; never quietly change process.
