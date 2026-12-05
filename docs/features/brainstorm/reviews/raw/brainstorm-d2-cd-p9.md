<!-- persona: codebase_details | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

Detailed implementation plan (lines 308-427 of docs/designs/brainstorm.md) to add `-Mode brainstorm` and `brainstorm.schema.json` to `delegate.ps1` with Pester tests and skill docs, create the standalone `skills/brainstorm/SKILL.md` wrapping vendored `egm-brainstorm`, update `skills/feature/stages/design.md` and `skills/feature/SKILL.md` to ingest approved briefs and exclude brainstorm triggers, update project documentation (`feature-skill.md`, `README.md`, `CHANGELOG.md`, `docs/test-plan.md`, `docs/HANDOFF.md`), and group `bs-*` runs in `benchmarks/bench.py usage`.

## Verdict: ready-with-fixes

### [Blocker] docs/designs/brainstorm.md line 325; skills/delegate/scripts/delegate.ps1 lines 1447-1482

Line 325 states that non-review runs "have no `mode` key, as they have no `reviewFile`." This contradicts `skills/delegate/scripts/delegate.ps1` line 1469, where `$summaryOut` unconditionally includes `reviewFile = $reviewFile` on every run (with value `$null` on non-review runs, not an absent key). Keys omitted on inapplicable runs are instead added conditionally after the hashtable literal, like `error` (lines 1479-1480) and `waitingForAgySec` (line 1481). Following the `reviewFile` analogy (`mode = $(if ($isReview) { $Mode } else { $null })`) would emit `"mode": null` on `code` runs and fail the regression test on line 342.

**Recommendation:** Correct line 325 to reference the conditional-key pattern (`if ($isReview) { $summaryOut['mode'] = $Mode }`, like `waitingForAgySec` at line 1481) instead of `reviewFile`.

### [Major] docs/designs/brainstorm.md lines 324, 338-340; skills/delegate/scripts/delegate.ps1 lines 162, 1348-1358, 1393-1410, 1434-1445; skills/delegate/tests/fixtures/fake-agy/fake-agy.ps1 line 55

Line 324 scopes brainstorm result handling to lines 1394-1410 only and omits four codebase details: (1) Empty `agy` answers are detected at `delegate.ps1` lines 1435-1440 (`$agyNoOutputError`), which checks `-not $result -and [string]::IsNullOrWhiteSpace([string]$finalText)`. When `agy` returns `structured_output: {"report":"  "}` (as in `FAKE_AGY_RESULT=empty-report`, line 338), `$result` is truthy and `$finalText` (e.g. `"ok"` in `fake-agy.ps1:55`) can be non-whitespace, so lines 1435-1440 will not trigger unless updated for brainstorm mode. (2) Line 324 does not specify whether an `agy` brainstorm run with empty/whitespace `report` must leave `$reviewFile` as `$null` and skip falling back to `$finalText` (e.g. `"ok"`). (3) Under `Set-StrictMode -Version Latest` (`delegate.ps1:162`), lines 1351-1358 parse any `{...}` block in a Cursor report into `$result`; accessing `$result.report` without `$result.PSObject.Properties['report']` (matching line 1398 for `findings`) will throw `PropertyNotFoundException`. (4) Line 338 does not state whether `fake-agy.ps1`'s `empty-report` fixture keeps `"response":"ok"` or sets it to `""`.

**Recommendation:** Update Item 1 (line 324) to explicitly include `delegate.ps1` lines 1435-1440 (`$agyNoOutputError`), guard `$result.report` with `$result.PSObject.Properties['report']`, specify that a missing/blank `report` on an `agy` brainstorm run does not fall back to `$finalText` and leaves `$reviewFile` as `$null` while setting `$agyNoOutputError`, and specify the `response` field in `fake-agy.ps1` for `empty-report`.

### [Major] docs/designs/brainstorm.md line 322; skills/delegate/scripts/delegate.ps1 lines 1122, 1130-1132

In `skills/delegate/scripts/delegate.ps1` line 1131, the review outer prompt interpolates `$targetNote` (built at line 1122 when `-TargetFile` is passed) right after `and the target document.`. The brainstorm outer prompt quoted verbatim on line 322 omits `$targetNote`, even though lines 160 and 359 rely on `-TargetFile` to pass uncommitted or untracked files to brainstorm lenses. Implementing line 322 verbatim would silently drop the `-TargetFile` notice in brainstorm mode.

**Recommendation:** Include `$targetNote` immediately after `and a feature concept.` in the brainstorm outer prompt on line 322 (matching line 1131), and note that lines 1144-1147 still append the `agy` file-reading-tools sentence.

### [Major] docs/designs/brainstorm.md line 371 (compare line 207); skills/feature/stages/design.md lines 21-36

Item 6's Proposed Changes for the new "Starting from a brief" section in `skills/feature/stages/design.md` (line 371) omits three behavioral requirements specified in the Technical Plan (line 207): (1) `.xagent/brainstorm/<name>/concepts_brief.md` may only be used and committed if it says `Status: Approved` (a `Draft` brief is never committed, and the lead tells the user to finish or approve it first); (2) when both `docs/briefs/<name>.md` and an approved local copy exist and differ, the lead asks which to use and overwrites `docs/briefs/<name>.md` if the local copy is chosen; (3) creating `docs/briefs/` if missing before copying the local brief (stated in Item 5 line 361, omitted in Item 6).

**Recommendation:** Add the `Status: Approved` guard, the committed-vs-local conflict resolution rule, and the `docs/briefs/` directory creation step directly to Item 6 (line 371).

### [Nit] docs/designs/brainstorm.md line 341; skills/delegate/scripts/delegate.ps1 line 80

Line 341 specifies the standard-refusal test case as `-Mode brainstorm -Standard zoom-out-standard.md` without `-Profile review`. Because `-Profile` defaults to `'code'` (`delegate.ps1` line 80), omitting `-Profile review` will hit `Fail "-Mode brainstorm requires -Profile review"` instead of `Fail "-Standard does not apply to -Mode brainstorm"` when the profile check runs first.

**Recommendation:** Specify `-Profile review -Mode brainstorm -Standard zoom-out-standard.md` for that test case on line 341.

### [Nit] docs/designs/brainstorm.md line 399; docs/HANDOFF.md line 66

Line 399 instructs the implementer to add the project-mark backfill of the five existing design docs to the README-refresh item in `docs/HANDOFF.md`, but that sentence is already present at the end of `docs/HANDOFF.md` line 66 ("Also backfill the project mark into the five existing design docs (see docs/designs/brainstorm.md file 12).").

**Recommendation:** Note in Item 12 that the backfill sentence is already present in `docs/HANDOFF.md` line 66 (or instruct updating it rather than adding a duplicate).

