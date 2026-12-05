<!-- persona: codebase_details | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

Detailed Implementation Plan for the standalone `brainstorm` skill: adds `-Mode brainstorm` to `delegate.ps1` (with Pester tests and `delegate/SKILL.md` docs), creates `skills/brainstorm/SKILL.md` wrapping vendored `egm-brainstorm` over non-Claude `delegate.ps1` lenses, updates `feature`'s `design.md` and `SKILL.md` to ingest concepts briefs and exclude brainstorm routing, and updates project docs (`feature-skill.md`, `README.md`, `CHANGELOG.md`, `test-plan.md`, `HANDOFF.md`).

## Verdict: not-ready

### [Blocker] docs/designs/brainstorm.md:307 (and 139); skills/delegate/scripts/delegate.ps1:1172-1178; docs/designs/model-roles.md:83; docs/test-plan.md:25

Item 1 removes `--json-schema` and the schema copy in the `agy` launch branch (`skills/delegate/scripts/delegate.ps1:1174-1176`) while keeping `--mode plan`. Probe P1 (`docs/designs/model-roles.md:83`, `docs/test-plan.md:25`) explicitly showed that `agy -p ... --output-format json --mode plan` without `--json-schema` does not return the answer in `response`: it writes an `implementation_plan.md` artifact into `~\.gemini\antigravity-cli\brain\<id>\` and asks for approval instead of answering. Probe P2 added `--json-schema` specifically to prevent this. Because `design_critic` is a core brainstorm lens mapped to `judge-c`, whose first candidate is `agy` (`skills/delegate/models.json:17,35`), this path runs every round and will hit P1.

**Recommendation:** Probe `agy -p ... --mode plan` without `--json-schema` on a brainstorm prompt before implementation, or specify a minimal brainstorm JSON schema (e.g. `{ "report": "string" }`) or alternative read-only `agy` flag that guarantees the report is returned in `response`/`structured_output` rather than triggering Antigravity plan-artifact mode.

### [Blocker] docs/designs/brainstorm.md:306, 316; skills/delegate/scripts/delegate.ps1:866-880, 897-986, 999-1000

Item 1 specifies placing `-Mode brainstorm` validation "beside the existing `-Profile review requires -Persona` check". In `skills/delegate/scripts/delegate.ps1:999-1000`, that check is inside `if ($isReview)`, so a check placed beside it never runs for `-Profile code`, `code-hard`, or `council`. Even placed immediately outside `if ($isReview)` near line 999, it would execute after `-TaskFile` validation (lines 878-880), role resolution (lines 897-902), `Invoke-DelegateCursorListModels` (line 937, which spawns `cursor-agent.ps1 --list-models`), and `Get-DelegateAgyPrecheckSkip` / `Wait-DelegateAgyMutex` (lines 918-934, 977-986), contradicting test #2 (line 316) that `-Profile code -Mode brainstorm` fails immediately and starts no agent.

**Recommendation:** Place `if ($Mode -eq 'brainstorm' -and -not $isReview) { Fail '-Mode brainstorm requires -Profile review' }` in the early parameter-validation block at `skills/delegate/scripts/delegate.ps1:866-877`, before `-TaskFile` validation and role resolution.

### [Blocker] docs/designs/brainstorm.md:311-317; skills/delegate/tests/fixtures/fake-agy/fake-agy.ps1:55; skills/delegate/scripts/delegate.ps1:1349, 1398-1408

Item 2 lists only `skills/delegate/tests/DelegateLaunch.Tests.ps1` in Target Files, but test #1 (line 315) requires verifying that with the fake `agy`, a brainstorm run's arguments contain no `--json-schema` and its plain `response` text becomes the `reviewFile` body. In `skills/delegate/tests/fixtures/fake-agy/fake-agy.ps1:55`, `-p` unconditionally prints `"structured_output":{"findings":[],"verdict":"ready"}` regardless of `--json-schema`. Because `delegate.ps1:1349` reads `$j.structured_output` into `$result` and `delegate.ps1:1398-1408` overwrites `$body` with `## Verdict: ready` whenever `$result` has a `findings` property, the test cannot exercise plain `response` output without modifying `fake-agy.ps1`, which is missing from the Target Files allowlist.

**Recommendation:** Add `skills/delegate/tests/fixtures/fake-agy/fake-agy.ps1` (Modify) to Target Files and specify updating it to omit `structured_output` when `--json-schema` is not present in `$args` (or via a `FAKE_AGY_RESULT` branch).

### [Major] docs/designs/brainstorm.md:307 (and 139); skills/delegate/scripts/delegate.ps1:1348-1358, 1394-1410

In `skills/delegate/scripts/delegate.ps1:1351-1358`, any `{...}` JSON span in `$finalText` is parsed into `$result`, and lines 1398-1408 replace `$body` with review-mode Markdown (`## Verdict: ...`) whenever `$result` has a `findings` property. In brainstorm mode, a Markdown report containing a JSON example with a `findings` key (or any `structured_output`) would have its Markdown body overwritten and lost.

**Recommendation:** Specify gating the `$result.PSObject.Properties['findings']` Markdown-rewriting block at `skills/delegate/scripts/delegate.ps1:1398` on `$Mode -eq 'review'` (skipping it when `$Mode -eq 'brainstorm'`).

### [Major] docs/designs/brainstorm.md:308, 319-322; skills/delegate/scripts/delegate.ps1:1382, 1447-1482; skills/delegate/SKILL.md:72

Item 1 (line 308) adds `mode` to the summary JSON for review runs without specifying whether non-review runs (`code`, `code-hard`, `council`) omit the `mode` key (like `error` and `waitingForAgySec` at `delegate.ps1:1479-1481`) or emit `mode: null` (like `seat`, `feature`, `role` at `delegate.ps1:1451-1458`), leaving a schema choice to the implementer. Additionally, Item 3 (`skills/delegate/SKILL.md`, line 322) updates the parameter table but omits adding `mode` to the summary JSON key list on `skills/delegate/SKILL.md:72`.

**Recommendation:** State explicitly whether `mode` is omitted or `null` for non-review profiles in `$summaryOut` (and confirm `runs.jsonl` at line 1382 is unchanged), and add `mode` to the summary JSON key list in Item 3 (`skills/delegate/SKILL.md:72`).

### [Major] docs/designs/brainstorm.md:335, 343 (and 190, 196); skills/feature/scripts/feature.ps1:1012-1014

Items 4 and 5 specify copying the approved brief to `docs/briefs/<name>.md` and running a path-only `git commit` (`git commit -m "docs: brief <name>" -- docs/briefs/<name>.md`, lines 190, 196, 335, 343). For a newly created, untracked file, `git commit -- <path>` fails unless `git add -- docs/briefs/<name>.md` is executed first (as `Invoke-FeatureCommit` does in `skills/feature/scripts/feature.ps1:1012-1014`).

**Recommendation:** Specify `git add -- docs/briefs/<name>.md` immediately before `git commit -m "docs: brief <name>" -- docs/briefs/<name>.md` in both `skills/brainstorm/SKILL.md` (Item 4) and `skills/feature/stages/design.md` (Item 5).

### [Nit] docs/designs/brainstorm.md:307; skills/delegate/scripts/delegate.ps1:1003-1012, 1104-1112

Item 1 (line 307) places skipping the standard lookup under "In the review prompt build (today lines 1104-1112)", but the `standards.json` lookup and `Test-Path $stdFile` check actually happen earlier at `skills/delegate/scripts/delegate.ps1:1003-1012`. Skipping only inside lines 1104-1112 would still read `standards.json` and fail at line 1011 if a nonexistent `-Standard` is passed.

**Recommendation:** Reference `skills/delegate/scripts/delegate.ps1:1003-1012` explicitly as the block to gate on `$Mode -ne 'brainstorm'`.

### [Nit] docs/designs/brainstorm.md:313, 315; skills/delegate/tests/DelegateLaunch.Tests.ps1:2307

Item 2 (line 313) describes its Type/Scope as "Pester tests, using the existing fake-Cursor harness", but test #1 (line 315) also exercises the fake-`agy` harness (`Invoke-AgyCase` and `fixtures/fake-agy/fake-agy.ps1`, `DelegateLaunch.Tests.ps1:2307`).

**Recommendation:** Update Item 2's Type/Scope to reference both the fake-Cursor and fake-`agy` harnesses.

