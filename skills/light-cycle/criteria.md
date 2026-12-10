# Really-a-feature criteria

A light cycle is for small fixes with no open design choices. When any criterion below applies, route the work to a feature cycle instead. Reviewers write a feature line only when a criterion is met.

## Mechanical vs judgment

- **Mechanical:** `guard` (path matches a guard entry below) and the **line** half of `size` (changed lines over 600).
- **Judgment:** `interface`, `trade-off`, and the **time** half of `size` (over 20 worker minutes).

## Line form

The reviewer puts one line that **starts** the line (nothing else on that line before the keyword). Criterion names are lowercase and case-sensitive: `interface`, `size`, `trade-off`, `guard`. The form is a line reading `REALLY-A-FEATURE: <criterion> — "<quote>"` (em dash before the quote). The checklist reviewer quotes a checklist line; the diff reviewer quotes evidence from the diff (for example the changed-line count). Write the line only when the criterion is met.

The cycle script treats any line matching `REALLY-A-FEATURE:` plus a valid criterion name as routing to a feature cycle. A line beginning `REALLY-A-FEATURE:` without a valid name turns a clean verdict into findings.

## Criteria

### interface

A public interface or stored on-disk format changes.

Example (inline, do not start a review line with this unless true): for a new exported cmdlet the line reads `REALLY-A-FEATURE: interface — "Add an exported Get-Status cmdlet"`.

### size

More than one worker-sized task: over **600** changed lines (whole-diff cap) **or** over **20** worker minutes (worker timeout). The checklist reviewer estimates lines and worker minutes from planned edits using calibration in `skills/delegate/personas/task-size-standard.md`. The diff reviewer counts changed lines in the diff.

Examples: time — `REALLY-A-FEATURE: size — "Estimated 25–30 worker minutes across four modules"`. Lines — `REALLY-A-FEATURE: size — "Planned edits exceed 600 lines in primary files"`.

### trade-off

An unresolved design trade-off that the checklist leaves for the worker to decide.

Example: `REALLY-A-FEATURE: trade-off — "Pick polling or webhooks; checklist lists both without choosing"`.

### guard

The change touches a guard path. A path matches when it equals an entry below or starts with that entry plus `/`, case-insensitively:

- `skills/light-cycle/`
- `skills/feature/scripts/` and `skills/delegate/scripts/`
- `skills/delegate/models.json` and `skills/delegate/review.schema.json`
- `skills/delegate/personas/light-checklist-standard.md` and `skills/delegate/personas/light-diff-standard.md`

For `guard`, quote the `primary` entry or checklist item that names the guarded path.

Example: `REALLY-A-FEATURE: guard — "primary: skills/light-cycle/SKILL.md"`.