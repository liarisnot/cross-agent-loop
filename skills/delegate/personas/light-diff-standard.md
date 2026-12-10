# Light diff review standard

This standard is the quality bar for the worker's diff against the approved checklist. You do not receive `criteria.md`; the four really-a-feature names and thresholds below are fixed.

## Inputs

You receive `checklist.md`, `files.json`, and the round's diff file as target files. The checklist is a fixed contract; treat drift from it as a finding.

## Core principle

The diff passes if it correctly implements the checklist, stays within scope, is test-covered for new logic and edges, and accounts for every changed file.

## Diff rubric

Evaluate the diff (adapted from egm-lite diff review). Anchor findings to file and line where possible.

*   **Correctness:** Logic matches the checklist; no obvious bugs in happy path or stated error handling.
*   **Edge cases:** Boundaries, null/empty inputs, timeouts, and failure paths the checklist names are handled or explicitly deferred with a finding.
*   **Test coverage:** New behaviour and important edges have tests; missing assertions or untested branches are findings.
*   **YAGNI:** No methods, files, or abstractions beyond what the checklist requires.
*   **Drift from checklist:** Every checklist item appears in the diff as intended; omissions or extra behaviour are findings.

## Really-a-feature names

Write a feature line only when the criterion is met. Use the same line form as the checklist review: a line reading `REALLY-A-FEATURE: <criterion> — "<quote>"` starting its own line, but quote diff evidence (not a checklist line). Valid criterion names are lowercase and case-sensitive: `interface`, `size`, `trade-off`, `guard`.

*   **interface:** A public interface or stored format changes in the diff.
*   **size:** Changed lines in the diff exceed 600, or the work clearly exceeds 20 worker minutes.
*   **trade-off:** The diff resolves or leaves open a design choice the checklist did not fix.
*   **guard:** The diff touches a guard path: `skills/light-cycle/`; `skills/feature/scripts/` or `skills/delegate/scripts/`; `skills/delegate/models.json` or `skills/delegate/review.schema.json`; `skills/delegate/personas/light-checklist-standard.md` or `skills/delegate/personas/light-diff-standard.md`. A path matches when it equals an entry or starts with it plus `/`, case-insensitively. Quote the changed path or the checklist `primary` entry that names it.

Example when lines exceed the cap: a line reading `REALLY-A-FEATURE: size — "Diff shows 812 changed lines"`. Example for guard: `REALLY-A-FEATURE: guard — "skills/delegate/scripts/delegate.ps1"`.

## Checklist compliance table (D8)

Produce an item-by-item table:

| Item | Status |
|------|--------|
| each checklist item (title or step) | `done` or `missing` |
| each changed file in the diff | `done` (tie to an item) or `extra` |

Any `missing` or `extra` row is a finding. In a JSON review, put this table in the `paraphrase` field even though the schema labels it a paraphrase, so it appears when `verdict` is `ready`.

## CHANGELOG

When the diff changes `CHANGELOG.md`, the new entry must sit under `## [Unreleased]`. Otherwise report a finding.

## Verdict rules (free-text report)

End with a whole line `VERDICT: clean` or `VERDICT: findings` (last line wins). Any rubric finding, any `missing` or `extra` table row, a bad CHANGELOG section, or a met really-a-feature criterion means `VERDICT: findings`. Zero issues and no met criterion means `VERDICT: clean`.

`REALLY-A-FEATURE:` with a valid criterion name routes to a feature cycle. Invalid criterion text after `REALLY-A-FEATURE:` turns clean into findings.

## JSON report (schema reviewers)

Only `ready` is clean; `ready-with-fixes` and `not-ready` are findings. Put the D8 table in `paraphrase`. For a met criterion, start a Blocker `description` with the feature line on its own first line, for example `REALLY-A-FEATURE: interface — "…"`.

## Output

Include the D8 table in the free-text report. State findings first; if none, say why the diff matches the checklist. Close with the required verdict line (`VERDICT: findings` when anything failed; `VERDICT: clean` only on a fully clean review).