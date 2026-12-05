# Design review round 2: `brainstorm`

Target: `docs/designs/brainstorm.md`. EGM phases 5–9, run 2026-12-04, each lens through `delegate.ps1 -Profile review` in the sandbox. Fixes were applied after phases 5, 7 and 9. The lead did the synthesizer's job.

## Runs

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| brainstorm-d2-zo-p5 | zoom_out | cursor/grok-4.7-medium | none |
| brainstorm-d2-ic-p5 | inventive_catalyst | cursor/glm-5.2-high | none |
| brainstorm-d2-cm-p6 | comprehension | cursor/composer-2.5 | none |
| brainstorm-d2-dc-p7 | design_critic | agy/gemini-4-neon-medium | none |
| brainstorm-d2-st-p7 | structural | cursor/grok-4.7-medium | none |
| brainstorm-d2-sy-p7 | style | cursor/glm-5.2-high | none |
| brainstorm-d2-zo-p8 | zoom_out | cursor/grok-4.7-medium | none |
| brainstorm-d2-cd-p9 | codebase_details | agy/gemini-4-neon-medium | none |
| brainstorm-d2-ir-p9 | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |
| brainstorm-d2-sy-p9 | style | cursor/glm-5.2-high | none |

Built from `raw/brainstorm-d2-*.md` (ten files). Every lens ran. The two `agy` lenses ran in separate waves (dc in phase 7, cd in phase 9), the rule this round added to the design.

## Findings and resolution

Severity is the highest any lens gave.

### Blockers

| # | Finding | Lens | Resolution |
|---|---|---|---|
| B1 | `mode` key "omitted like `reviewFile`" is wrong: `reviewFile` is always present (null); following it emits `mode: null` | cd-p9 | Fixed (`931137a`): added after the literal like `waitingForAgySec` |
| B2 | An empty brainstorm report would still write a `.review.md` (the guard sees a non-null `$result`), and a Cursor run with an empty reply is `ok: true` with no report: resume breaks either way | ir-p9, cd-p9 | Fixed (`931137a`): no file, `ok: false`, `error: "brainstorm: empty report"` for both agents; tests added |
| B3 | Resume rule not total: a round with a `.not-run.md` lens is never synthesized; missing `lenses.txt` undefined | ir-p9 | Fixed (`931137a`): completeness rule, three cases plus the missing-file case |

### Majors

| # | Finding | Lens | Resolution |
|---|---|---|---|
| M1 | Two `agy` lenses do not queue: the second waits 30 s and falls back (`agy: busy`) | dc-p7, ic-p5 | Fixed (`e8be02b`): one `agy`-first lens per wave, fallback notice, NFR and Risks reworded |
| M2 | `feature` would commit a draft brief; stale committed brief preferred over a newer local one | dc-p7 | Fixed (`e8be02b`, `931137a`): `Status: Approved` only; ask when both exist |
| M3 | Lenses read `HEAD`; uncommitted files and repos with no commit | dc-p7 | Fixed (`e8be02b`): `-TargetFile`, precondition, Risks row |
| M4 | No cleanup after a `.not-run.md` | dc-p7 | Fixed (`e8be02b`) |
| M5 | Terms: egm-brainstorm steps, Step 6.1, standard, `feature.ps1 decision`, `quota stop:` | cm-p6 | Fixed (`e8be02b`) |
| M6 | Alternative E quantifiers and "noise" | sy-p7 | Fixed (`e8be02b`) |
| M7 | Briefs published in two places | zo-p8 | Dismissed (logged): kept; copies aligned instead |
| M8 | Rules restated in files 5 and 6 already disagree | zo-p8, cd-p9 | Fixed (`931137a`): files 5 and 6 implement the Technical Plan sections; file 6 has the Approved check, ask, `docs/briefs/` creation |
| M9 | Brainstorm outer prompt drops `$targetNote` | cd-p9 | Fixed (`931137a`) |
| M10 | `Name:`/`Status:` syntax not fixed across two phases | ir-p9 | Fixed (`931137a`): literal plain lines, exact prefixes |
| M11 | "`agy`-first" not derivable; reruns in waves | ir-p9 | Fixed (`931137a`): from `models.json`; `-From 2` reruns one at a time |
| M12 | `.not-run.md` has no format | ir-p9 | Fixed (`931137a`): `lens:`, `run id:`, `reason:` |
| M13 | Missing tests (Cursor body, council `mode`, empty-report assertions) | ir-p9 | Fixed (`931137a`) |
| M14 | Resume reuses a dead run's worktree at its old commit | ir-p9 | Fixed (`931137a`): `-Cleanup` before each relaunch |
| M15 | When `## Lens Runs` rows are written | ir-p9 | Fixed (`931137a`): only by synthesis, appended |
| M16 | Brief commit failure not handled | ir-p9 | Fixed (`931137a`): error shown, brief stays local |
| M17 | File 12 sentence ambiguous; backfill already in HANDOFF | sy-p9, cd-p9 | Fixed (`931137a`) |

### Nits

Fixed: `-Standard` refused explicitly; `lenses.txt` instead of a `Lenses:` line; separate-skill rationale; Risks heading, Decisions and list spacing; "Lenses and runs" split into rules (dc-p7, st-p7); cost anchor, Future Improvements trigger (sy-p7); content anchors beside line numbers (zo-p8, ir-p9); `-Profile review` in the refusal test, `fake-agy` empty `response` (cd-p9); concept skeleton, numeric round order (ir-p9); five wording nits (sy-p9).

Not applied (logged): `scratch/` and plugin-root layouts (cm-p6); Architecture as H3 and Alternatives D/G layout (st-p7); `runs.jsonl` mode (dc-p7, covered by file 13); project mark in the backfill (zo-p8 #4, option (c)).

## State after round 2

No Blocker or Major is open. Round 2 was not clean either: phase 9 found three Blockers, all in the Detailed Implementation Plan's state and result rules, now pinned down. The specification part (phases 5–8) found no Blockers.
