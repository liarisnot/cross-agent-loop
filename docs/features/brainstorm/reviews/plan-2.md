# Plan review round 2: `brainstorm`

Target: `docs/features/brainstorm/plan.md` (second import, after `plan-1.md`). Run 2026-12-04 through `delegate.ps1 -Profile review` in the sandbox.

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| brainstorm-p2-cm | comprehension | cursor/composer-2.5 | none |
| brainstorm-p2-ir | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |

Built from `raw/brainstorm-p2-cm.md` and `raw/brainstorm-p2-ir.md`. Both confirm the round-1 Blockers are fixed. No Blocker this round; order, phases and file boundaries are sound.

## Findings and resolution

| # | Sev | Finding | Lens | Resolution |
|---|---|---|---|---|
| M1 | Major | `delegate-mode`'s `SKILL.md` edits have no check | ir | Fixed: text check chained after the Pester filter |
| M2 | Major | `docs-report` checks already pass before the edit (`CUJ 4`, `egm-lite`) | ir, cm | Fixed: pinned test-plan heading, `Next feature: egm-lite`, schema line |
| M3 | Major | `feature-text`: Must-not-fire row, description, name scan and exact mark not proven | cm, ir | Fixed: region checks on the row, the description line and "Name and create"; both halves of the mark; each check tested both ways on the current files |
| M4 | Major | `brainstorm-skill`: a stub passes; extra frontmatter keys not caught | cm, ir | Fixed: description's first and last phrases, `Status: Draft`, egm path, brief path; frontmatter must have exactly two keys (tested on a two-key and a three-key file) |
| M5 | Major | Outer prompt and the timeout/no-relabel rule untested | ir | Fixed: `.prompt.txt` assertion; failing run must not report `brainstorm: empty report` |
| M6 | Major | Narrow Pester filter vs "existing Describes pass" | cm | Fixed: worker runs the whole file once; the phase test runs the rest |
| M7 | Major | Host verify step not in a task row | cm | Kept in the summary: it is a lead step (`verify -OnHost`, needs the user's words), not worker work |
| N | Nit | `-Mode review` on other profiles; header line; fake-agy precedence; Cursor `-Model`; schema SHA; stale `personas/README.md` and test-plan schema line | ir | Fixed in the briefs; `skills/delegate/personas/README.md` (this repo's own file) added to `docs-report` |

Not applied: check-in mode explanation and per-task sandbox notes (cm nits 8, 9; lead knowledge); junction prose check (cm nit 10; the lead does the junction at sign-off). A stronger proof of the skill text than literals is the live trial at sign-off (both lenses note this).
