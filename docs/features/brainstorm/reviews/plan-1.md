# Plan review round 1: `brainstorm`

Target: `docs/features/brainstorm/plan.md` (first import). Lenses from `status.reviewRuns`, run 2026-12-04 through `delegate.ps1 -Profile review` in the sandbox.

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| brainstorm-p1-cm | comprehension | cursor/composer-2.5 | none |
| brainstorm-p1-ir | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |

Built from `raw/brainstorm-p1-cm.md` and `raw/brainstorm-p1-ir.md`.

## Findings and resolution

| # | Sev | Finding | Lens | Resolution |
|---|---|---|---|---|
| B1 | Blocker | Fake Cursor can only return the worker JSON; the Cursor brainstorm tests need a fixture file the task may not touch | ir | Fixed: `fixtures/fake-cursor/index.js` added to `delegate-mode` with a `FAKE_CURSOR_REPLY` switch (a deviation from design file 3, stated in the summary) |
| B2 | Blocker | New Describe's placement, helpers and skip wiring unspecified | ir | Fixed: after `agy candidates`, reuse its helpers, own Cursor repo, `Get-LaunchSkipReason` pattern |
| M1 | Major | Where `brainstorm: empty report` plugs into the error chain and `$runOk`; timeouts must not be relabelled | ir | Fixed: `$brainstormEmptyError`, after `$agyNoOutputError`, in `$runOk`, only on a clean exit |
| M2 | Major | In the container the Cursor cases self-skip, so the phase-1 gate proves little | ir | Fixed: `delegate-mode` verified once on the host (`verify -OnHost`, user approval) |
| M3 | Major | Text-task checks too weak (skill sections, section order, HANDOFF unchecked, README section, CHANGELOG lines) | cm, ir | Fixed: more `Contains` checks, a section-order check for `stages/design.md`, HANDOFF checked including the removed entry |
| M4 | Major | File 4 moved out of the design's step 1 while saying "no deviations" | cm | Fixed: `skills/delegate/SKILL.md` back in `delegate-mode` |
| N | Nit | `feature-text` needlessly depends on `delegate-mode`; "files 2-5" wording; launch-line placeholder; Must-not-fire row text with backticks; keep `delegate-mode` whole | cm, ir | Fixed: `feature-text` moves to phase 1 beside `delegate-mode`; wording; placeholder rule; plain row text; size note in the summary |

Not applied: the plan intro's harness context (cm nit 9): the summary now says why the host run is needed. `delegate-mode` brief density (cm nit 8): the design is in the repo and cited.

The plan was re-imported with these fixes and reviewed again (round 2).
