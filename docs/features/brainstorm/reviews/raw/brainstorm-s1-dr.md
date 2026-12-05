<!-- persona: drift_report | agent: cursor | model: grok-4.7-medium -->
I'll read the reviewer task and the diff, then write the full review from that persona.The design is next; the diff is large, so I'll map its files and then compare them section by section.The design lists thirteen files. I'll read those diffs and check anything the design does not mention.## Missing

- The design stage never tells the lead to withhold the brief from design-review lenses when that brief is the draft's Context File. Design: Technical Plan, "Changes to `feature`" (the brief is not given to the review lenses; Step 6.1 is the lead's check, not a goldfish's). Code: `skills/feature/stages/design.md` lines 37–45, where "not used … in review" is only the adopted-design-doc case.
- The concept file instructions never say GoldfishContext paths are relative to the repo root. Design: Terms, "GoldfishContext" (one repo-root-relative path per line), and Technical Plan, "The concept file". Code: `skills/brainstorm/SKILL.md` lines 43–49.

## Added

- The diff adds a compiled bytecode file the design does not call for. Design: Detailed Implementation Plan, file 13 (`benchmarks/bench.py` only; `REPORT.md` is not committed in this feature). Code: `.xagent/final.diff` binary file `benchmarks/__pycache__/bench.cpython-314.pyc`.

## Changed

- Name and create can propose a short name taken from the request even when a brief matches, and it treats a brief's title as a match. Design: Detailed Implementation Plan, file 6, "Name and create" (if a brief matches the request or the user names one, propose that brief's `Name:`). Code: `skills/feature/stages/design.md` line 13.
- An `agy` brainstorm run that ends SUCCESS with no `report` property and an empty response is stored as `agy: no output` (or `agy: no output (denied: …)`), because that error is applied first. Design: `delegate.ps1 -Mode brainstorm`, and Detailed Implementation Plan, file 1, result handling (empty or whitespace report text fails with `brainstorm: empty report` for `agy` and Cursor alike, and does not fall back to the final text). Code: `skills/delegate/scripts/delegate.ps1` lines 1471–1522; locked by `skills/delegate/tests/DelegateLaunch.Tests.ps1` lines 3441–3454.
- Every concept file is told to include a `GoldfishContext (read-only):` heading, including when the user named no files. Design: Technical Plan, "The concept file" (the GoldfishContext list is included only if any). Code: `skills/brainstorm/SKILL.md` lines 43–49.
- `docs/HANDOFF.md` still describes this work as a future unrouted brainstorm stage in the same file that records it done: the versioning item still points at "the brainstorm-stage feature" (line 64), the vendored-EGM item still says `egm-brainstorm` is "not routed yet" (line 65), and the open product question still schedules egm-lite as "a process feature after the brainstorm stage" (line 97) beside a new next-feature bullet. Design: Detailed Implementation Plan, file 12 (replace the brainstorm-stage next-feature entry with the done state; the egm-lite entry becomes the next item and says to brainstorm it with the new skill). Code: `docs/HANDOFF.md` lines 64–68 and line 97.
