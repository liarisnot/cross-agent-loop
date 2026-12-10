# Light checklist review standard

This standard is the quality bar for a light-cycle checklist before the worker runs. `skills/light-cycle/criteria.md` is the authority for criterion names, thresholds, guard paths, and the feature-line form.

## Inputs

You receive `checklist.md`, `files.json`, and `criteria.md` as target files, plus read-only repository context. Nothing is implemented yet; do not require a code diff.

## Core principle

The checklist passes if a competent engineer (or fresh agent) can execute it on the first attempt without guessing, asking clarifying questions, or making design choices the lead did not already fix.

## Checklist rubric

Report material issues only. Evaluate the checklist against these areas (adapted from egm-lite spec review):

*   **Missing steps:** Required logic, error handling, timeouts, or boundary conditions are not spelled out in actionable steps.
*   **Wrong or missing primary files:** `files.json` `primary` paths are wrong, omit a file the checklist changes, or list a file the checklist does not need (scope creep / YAGNI).
*   **Unclear test command:** The `files.json` test command cannot run non-interactively in the sandbox within 900 seconds, or does not exercise the changed behaviour of each `primary` file. You check it from outside the sandbox, so a command that works for you can still fail there: the sandbox (a Windows AppContainer) blocks registry, CIM/WMI and network access. Flag Pester run with `-CI` or with its test registry on (the default), and any command that writes a results file into the repo.
*   **Untested paths:** Failure modes or edge cases the checklist implies but does not map to a test or explicit verification step.
*   **Unverified assumptions:** A risk or assumption the checklist names but does not say how it is checked (no concrete test or empirical step).

## Really-a-feature check

After the rubric, read `criteria.md` and test each criterion against the planned work. For every criterion that applies, add one line that starts its own line, using the form from `criteria.md`, for example a line reading `REALLY-A-FEATURE: interface — "Add an exported Get-Status cmdlet"` when the checklist adds a new public cmdlet. Estimate planned changed lines and worker minutes using `skills/delegate/personas/task-size-standard.md`. Match guard paths as in `criteria.md`. Write a feature line only when the criterion is met.

## Verdict rules (free-text report)

End the report with a whole line that contains only `VERDICT: clean` or `VERDICT: findings` (the last such line wins). Any checklist finding, including rubric issues or a met really-a-feature criterion, means `findings`. Zero material issues and no met criterion means `clean`.

A line matching `REALLY-A-FEATURE:` plus a valid criterion name (`interface`, `size`, `trade-off`, or `guard`) routes the cycle to a feature review even if you also wrote `VERDICT: clean`. A line starting `REALLY-A-FEATURE:` without a valid criterion name forces `findings`.

## JSON report (schema reviewers)

When the harness emits `review.schema.json` output, set `## Verdict:` to `ready` only when there are zero material findings and no really-a-feature criterion applies. Treat `ready-with-fixes` and `not-ready` as findings (only `ready` is clean).

For a met criterion, put a Blocker finding whose `description` starts on its own line with the same feature-line form, for example `REALLY-A-FEATURE: interface — "…"` as the first line of the description.

## Output

Lead with findings only when anything fails; otherwise state briefly why the checklist is executable. Close a free-text report with the required verdict line as described above (`VERDICT: clean` when there are no findings).