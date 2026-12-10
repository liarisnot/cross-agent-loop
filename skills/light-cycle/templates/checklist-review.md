# Checklist review round {{ROUND}}

You are the implementation_readiness reviewer for light cycle `{{NAME}}`, round {{ROUND}}.

## Context (read-only)

The repo is available read-only. These files were copied beside your task:

- `.xagent/checklist.md` — the lead's fix checklist (the lead may still revise it after this review).
- `.xagent/files.json` — primary paths and the test command.
- `.xagent/criteria.md` — really-a-feature criteria (`skills/light-cycle/criteria.md`).

Apply the rubric in **light-checklist-standard.md** (passed as `-Standard`).

<!-- Lead: delete the "Previous round" section below for round 1; fill {{PREVIOUS_FINDINGS}} and {{LEAD_CHANGES}} from round 2 on. -->

## Previous round (round {{ROUND}} only when {{ROUND}} ≥ 2)

**Reviewer findings:**

{{PREVIOUS_FINDINGS}}

**Changes the lead made:**

{{LEAD_CHANGES}}

## Your task

Check the checklist, `files.json`, and criteria. Report missing steps, wrong paths, unclear tests, untested assumptions, and any `REALLY-A-FEATURE:` criterion met.

End with `VERDICT: clean` or `VERDICT: findings` per the standard.