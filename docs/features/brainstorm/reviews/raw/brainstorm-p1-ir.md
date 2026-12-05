<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
I'll read the task file first.

Now let me check the repo files the plan touches, to verify the briefs are actionable.

Let me verify the helper scoping in the test file and a couple of remaining details.

## Review: `docs/features/brainstorm/plan.md`

Read against `docs/designs/brainstorm.md` (files 1–13, Order), `skills/delegate/scripts/delegate.ps1`, `DelegateLaunch.Tests.ps1`, `fixtures/fake-agy/fake-agy.ps1`, `fixtures/fake-cursor/index.js`, `skills/feature/stages/design.md`, `skills/feature/SKILL.md`, `bench.py`, `docs/HANDOFF.md`.

The shape is right: three phases, one script task before the text that names its command line, two disjoint-file tasks in phase 2, docs last, lead steps (junction, routing check, host suite, live trial) called out as non-tasks. What follows is what would still stop two workers from landing the same thing.

---

**1. Severity: Blocker**
**Affected scope:** `delegate-mode` — Files column; design file 3 (Cursor tests); `skills/delegate/tests/fixtures/fake-cursor/index.js`

**Finding & Guidance:** The task must prove two Cursor behaviours — "a Cursor run with `-Mode brainstorm` whose reply is plain Markdown writes that text as the `reviewFile` body", and "a Cursor brainstorm run with an empty reply has `ok: false`". Neither is reachable with the fixture as it stands. `fixtures/fake-cursor/index.js` can only emit the worker result object:

```js
const result = JSON.stringify({ status: 'done', summary: 'fake', files_changed: [], tests_run: [], open_questions: [] });
```

so for every Cursor run `$finalText` is that JSON string and `$result` is its parsed form with no `report` property. A test asserting the body equals some Markdown would have to assert the JSON text instead, or the fixture has to change — and `skills/delegate/tests/fixtures/fake-cursor/index.js` is not in the task's Files, so `feature.ps1 verify` reports it `outOfScope` and the lead hits a problem stop for a file the brief never authorised.

Add that file to the Files column and specify the change exactly: a `FAKE_CURSOR_REPLY` variable (`markdown` → the fixed line the test asserts; `empty` → `result: ""`), with the current default path byte-identical. Without this the task cannot satisfy its own acceptance criteria inside its allowlist.

---

**2. Severity: Blocker**
**Affected scope:** `delegate-mode` — "Tests in a new Describe 'brainstorm mode'"; test-column filter `"brainstorm mode*"`

**Finding & Guidance:** The new Describe needs an agy run and a Cursor run, and the brief says nothing about where it sits or what it reuses. That is the exact kind of choice that produces two different files:

- The agy helpers (`Invoke-AgyCase`, `Get-AgyEnv`, `Read-FakeAgyLog`, `Write-AgyUsageFile`) are defined inside `Describe 'agy candidates'`'s `BeforeAll`, and the state they read (`$script:AgyRepo`, `$script:AgyLogin`, `$script:AgyModelsPath`, `$script:FakeAgyLog`) is set there. The top-level `BeforeAll` re-`Invoke-Expression`s every function in the file, so the functions are visible file-wide — but only after `agy candidates` has run. A Describe placed before it gets `$null` repos and fails.
- `$script:NsRepo` / `$script:NsLog` (the Cursor-side repo) are created in `Describe 'unsandboxed delegate'` and torn down in its `AfterAll` via `Remove-LaunchTree`, so they cannot be borrowed.
- Every Cursor-dependent Describe in the file carries `BeforeDiscovery { Get-LaunchSkipReason -Kind Cursor }` plus `-Skip:$script:XxxSkip` on each `It`. A new Describe without that wiring does not skip in the sandbox; it throws in `BeforeAll` (`New-FakeCursorRoot` needs a real `%LOCALAPPDATA%\cursor-agent\versions`), the acceptance command goes red, and a worker's likely "fix" is to weaken or delete the test.

State in the brief: place the Describe immediately after `Describe 'agy candidates'`; reuse `Invoke-AgyCase`, `Get-AgyEnv` and `$script:AgyRepo` for the agy cases; create its own repo with `New-LaunchRepo` plus its own log folder under `$TestDrive` for the Cursor cases and clean it in `AfterAll` with `Remove-LaunchTree`; mirror the `BeforeDiscovery`/`-Skip` pattern with `Get-LaunchSkipReason -Kind Cursor`; pass `-NoSandbox` and `FAKE_CURSOR_ARGS_FILE` on the Cursor cases, the latter for the two "no launch" assertions.

---

**3. Severity: Major**
**Affected scope:** `delegate-mode` — "when the text is empty or whitespace ... fails with ok false, error 'brainstorm: empty report'"; `delegate.ps1` lines 1434–1448

**Finding & Guidance:** The error string is fixed, but not where it plugs in, and the surrounding logic has three competing error paths: `$agyQuotaStopError`, `$agyNoOutputError`, and `$runOk` (which is computed from `$agyNoOutputError`, not from either error string). A worker who sets `$summaryOut['error']` directly will mask `quota stop:`; a worker who does not add a term to `$runOk` gets `ok: true` with no report — the one outcome the design explicitly forbids ("A lens is never left with `ok: true` and no report"). And the rule as written is unconditional, so a *timed-out* brainstorm run (empty text, `ok: false` already) would be relabelled `brainstorm: empty report`, hiding the timeout from the lead's failed-run ladder.

Specify: a new `$brainstormEmptyError`, set only when `-not $timedOut -and $exitCode -eq 0 -and -not $violation`; added to the `elseif` chain **after** `$agyNoOutputError`; and `-not $brainstormEmptyError` added to `$runOk`. Say that a timed-out or non-zero-exit brainstorm run keeps today's summary (no new `error`). Also say that the guard `if ($isReview -and ($finalText -or $result))` at line 1394 becomes brainstorm-aware, since in brainstorm mode the body is computed before the emptiness decision and `reviewFile` must stay `$null` with no fallback to `$finalText`.

---

**4. Severity: Major**
**Affected scope:** Phase 1 row and task `delegate-mode`; "Phase tests run through `-SandboxRun`" in the plan header

**Finding & Guidance:** `feature.ps1 verify` runs the task's test command through `delegate.ps1 -SandboxRun`. Inside that container, `Get-LaunchSkipReason -Kind Cursor` returns `'%LOCALAPPDATA%\cursor-agent\versions is unreadable'` (the run home replaces `LOCALAPPDATA`), so every Cursor case in the new Describe self-skips — which is where the `Mode: BRAINSTORM` task-file assertion, the "no `Target Standard` / no `Harness context`" assertions, the Cursor plain-body test, the Cursor empty-reply test and both refusal tests live. The agy cases run only because they pass `-NoSandbox`. So the phase-1 gate can go green having exercised almost none of the change, and the plan only schedules a host run for phase 3 ("the last phase's full suite is run once on the host").

Say explicitly that the `delegate-mode` task's acceptance check is run once on the host (`feature.ps1 verify -OnHost -Quote "<the user's words>"`, which logs its own `host run:` decision), as `docs/HANDOFF.md` already records for the delegate tests that read `D:\`. The container run stays for iteration only. Right now the plan states the opposite and implies a checkpoint that does not check.

---

**5. Severity: Major**
**Affected scope:** `brainstorm-skill` — Test column

**Finding & Guidance:** The brief for this task is the largest text deliverable in the feature: Step 2 and Resume "implement the Technical Plan sections 'The concept file', 'Lenses and runs', 'The brief', 'Resume' and 'Finalize and handoff' in full". The acceptance check is eight substrings (`name: brainstorm`, the launch line, `lenses.txt`, `.not-run.md`, `Status: Approved`, `docs: brief <name>`, `-Mode`, and the absence of `disable-model-invocation`). A 25-line stub satisfies all of them. The phase test is `scripts/test.ps1 -Fast`, which asserts nothing about skill text, and the live trial that would catch a thin Step 2 is at sign-off, after phase 3.

The task cannot be proven by machine, but it can be cheaply anchored. Add these `Contains` checks, which only appear if the sections were actually written: `concepts_brief.md`, `## Lens Runs`, `## Dropped Findings`, `sandbox: no free slot`, `-From 2`, `agy: busy`, `-Cleanup -Profile review` and `<work dir>/r<k>/lenses.txt`. That is four or five more clauses on the same one-liner and it turns the gate from "a file exists" into "the four Technical Plan sections exist".

---

**6. Severity: Nit**
**Affected scope:** `brainstorm-skill` — Test column vs. brief; design file 5 launch line

**Finding & Guidance:** The expected substring is `-TaskFile <work dir>/r<k>/concept.md`, i.e. the placeholder form. The design says `<work dir>` is "written out from `<repo>`, an absolute path". A worker that follows the design and writes an absolute example (`D:/repo/.xagent/brainstorm/<name>/r<k>/concept.md`) fails a test it was told nothing about. Say in the brief that the launch line appears verbatim with the `<work dir>` placeholder and that the absolute-path instruction is separate prose.

---

**7. Severity: Nit**
**Affected scope:** `feature-text` — Test column; design file 7

**Finding & Guidance:** `Contains('(that is the brainstorm skill)')` is satisfied by the frontmatter description sentence alone (design file 7 appends it there), so the `Must not fire` row — the other half of the change — is unproven. Worse, file 7 quotes the row text as `"(that is the `brainstorm` skill)"` with backticks around `brainstorm`; a worker copying the design prose literally writes `(that is the \`brainstorm\` skill)`, which no assertion notices. State the row text literally without backticks (matching the plain style of the existing row at `skills/feature/SKILL.md:151`) and add one assertion for the row-specific phrasing, e.g. `Contains('let''s brainstorm X')`.

---

**8. Severity: Nit**
**Affected scope:** `feature-text` — Depends on column; `docs-report` — Test column; Phase 3

**Finding & Guidance:** Two small inconsistencies. (a) `feature-text` is marked "depends on `delegate-mode`", but the design's Order item 3 says the `feature` changes are "Independent of 1–2" and the phase text says they can run in parallel. Since phase 1 merges first it blocks nothing, but the row misstates the seam; drop it or say why. (b) `docs-report` lists six files and its acceptance check covers five of them — `docs/HANDOFF.md` is never read, so the entry replacement, the junction step and the "egm-lite is next" rewrite are unverified even though they are the only machine-readable record of what was installed. Add `-not (...).Contains('Next feature: a brainstorm stage')` and `Contains('skills/brainstorm')` for HANDOFF, and `Contains('The `brainstorm` skill')` for the README section, since `Contains('skills/brainstorm')` there is satisfied by the layout row alone.

---

**9. Severity: Nit**
**Affected scope:** `delegate-mode` — size; phase 1

**Finding & Guidance:** One task carries ~12 touch points in `delegate.ps1`, a new schema, a fake-agy branch, a fake-cursor branch, and eight new Pester cases with their own fixture setup — at or above the 20-minute / 600-line calibration in `skills/delegate/SKILL.md`. It is genuinely cohesive (script plus the tests that prove it; splitting script from tests would leave a part that proves nothing), so it should stay whole, but say so in the brief. `docs/HANDOFF.md` records three "go back to plan" cycles caused by preflight size gates on exactly this kind of task; naming "keep whole, it is one cohesive unit" up front avoids a fourth.

---

### Checked and sound

- The `-Mode` parameter, both early `Fail`s and their order, the skipped `standards.json` lookup, the `Mode: BRAINSTORM` line, the removed standard and harness paragraphs, the exact concept heading, the `$targetNote` placement in the outer prompt, the `agy` schema swap, and `mode` being attached after the `$summaryOut` literal with no `mode: null` — each names the file and the mechanism.
- Task order respects interfaces: nothing text-side references `-Mode brainstorm` before phase 1 is merged; phase 2's two tasks touch disjoint files; phase 3 trails the behaviour it documents.
- `brainstorm.schema.json`'s content is given verbatim, so the `agy` half has no open choice.
- The `bench.py` change is scoped tightly enough (one grouping key, no model table, no `agy` note) that it cannot collide with the README-refresh item in `docs/HANDOFF.md`.
- `-Mode review` byte-for-byte preservation is stated and covered by the regression bullets; no existing test asserts the exact summary key set, so adding `mode` is safe.
