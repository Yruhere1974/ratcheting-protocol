---
name: ratchet-spike
description: "Answer one design unknown with a time-boxed, throwaway spike/ branch, record the answer in an ADR, and archive the branch as a tag so the code never merges. Use when the design grill, an infra decision or a slice hits a question nobody can answer from the sources."
---

# Spike

A spike answers **one question**. Its code is thrown away; its answer is kept in an ADR. The `ratchet-status` PR check refuses any `spike/` branch, so spike code can't slip into `develop`.

## 1. Frame it
Write down, before any code:
- **The question**, answerable yes/no or with a number: "Can the vendor API page past 10,000 rows?"
- **The decision it unblocks**: which branch of the design grill, or which issue.
- **The time box**: usually half a day, never more than two days.

If the question can be answered by reading docs or asking the SME, do that instead.

## 2. Branch
```bash
git checkout develop && git pull
git checkout -b spike/<topic>
git commit --allow-empty -m "spike: <the question> (time box: <duration>)"
```

## 3. Build only enough to answer
No tests, no polish, no conventions beyond what's needed to run it. Use synthetic or sandbox data only, never production credentials. Stop when the question is answered or the time box runs out; "we couldn't tell in the time box" is a valid answer and also goes in the ADR.

## 4. Record the answer
Write `docs/adr/NNNN-<topic>.md` from the ADR template:
- Context: the question and why it mattered.
- Decision: what the spike showed and what we'll do.
- Consequences, and **a link to the archive tag** (below).

Commit the ADR on `develop` (Level 0) or on a `docs/` branch with a PR (Level 1+). Never on the spike branch.

## 5. Archive and delete
```bash
git tag archive/<topic> spike/<topic>
git push origin archive/<topic>
git push origin --delete spike/<topic>   # if it was pushed
git branch -D spike/<topic>
```

## 6. Hand back
Tell the owner the answer in one line, name the ADR, and resume the design grill (or the issue) that was waiting on it.
