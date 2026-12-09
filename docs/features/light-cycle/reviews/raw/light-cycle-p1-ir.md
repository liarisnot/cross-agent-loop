<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
## Review: `docs/features/light-cycle/plan.md` — Implementation Readiness

The plan is unusually well-specified for this repo: per-task acceptance filters, explicit dependencies, a phase order that never leaves the tree unbuildable, and a declared-deviations line. It is not yet executable without decisions, though. Two findings are hard contradictions that will make a named acceptance command fail no matter what the worker does, and about a dozen leave an interface or a rule for the worker to invent — most of them in `cycle-core`, where the design leaves the *state machine* implied rather than written.

---

### Blockers

**1. Severity: Blocker — `workguard-move` (plan.md:19; design file 1, lines 525-537)**
`Resolve-Repository` cannot move "unchanged". Its body reads feature.ps1's script-level `$Repo` and `$Cwd` (feature.ps1:94-105) — it takes no parameters at all. In a module those variables resolve in the module's own session state, which is empty, so `if ($Repo)` is false and the function falls through to `(Get-Location).Path`: `feature.ps1 new -Repo <other repo>` would silently operate on the *current directory's* repo, with no error. Worse, this is invisible to the suite — `Invoke-Feature` always pushes the repo as the working directory (TestHelpers.ps1:24-33), so every existing test passes while real `-Repo` use breaks. Fix: state in the task that `Resolve-Repository` gains `-Repo` and `-Cwd` parameters (the design already needs the parameterised form for light-cycle.ps1's "resolves `-Repo` to a full path"), and that `$repoRoot = Resolve-Repository` at feature.ps1:3773 becomes `Resolve-Repository -Repo $Repo -Cwd $Cwd`. Add one test that runs `new -Repo <path>` from a *different* working directory.

**2. Severity: Blocker — `workguard-move` (plan.md:19)**
The brief says the moved set is "… plus every private function they call", and separately that `Get-FeatureFunctionScript` keeps being used "only for functions still in feature.ps1 (`Get-OverlapKey`, `Test-OverlapKeysOverlap`, `Test-CachePath`, …)". The one extra private function the discovery step will find *is* `Test-CachePath`: `Test-MergeBlockingPorcelainLine` calls it (feature.ps1:2606). So the brief both moves it and says it stays. The task's own filter runs `cache path*`, and that Describe loads `Test-CachePath` through `Get-FeatureFunctionScript` (feature.Tests.ps1:273), which parses feature.ps1 only — it throws `function not found: Test-CachePath`. State plainly: `Test-CachePath` moves too (it is still callable from feature.ps1 through the module), and the `cache path (unit)` block switches to `Import-Module`. That also removes the only guesswork left in the "find them with Select-String" step.

**3. Severity: Blocker — `bench-groups` (plan.md:78)**
The acceptance command embeds the expected group values inside a PowerShell double-quoted string:

```
assert g({'taskId': 'lc-fix-a-w'}) == '`light-cycle: fix-a`'
```

PowerShell consumes the backticks as escapes (`` `l `` → `l`), so Python receives `'light-cycle: fix-a'` and asserts against an implementation that must return the backticked form bench.py's `by_feature` produces (f"`{r['feature']}`"). The command can never pass on Windows. Fix: build the expected values without literal backticks — e.g. `q = chr(96)` then `q + 'light-cycle: fix-a' + q` — or run the check from a file via `-TargetFile`/`python -B check.py`. (Note the same hazard would bite any future acceptance line that needs a backtick; the rest of the table is single-quoted and safe.)

---

### Majors

**4. Severity: Major — `cycle-schemas` + `cycle-core` + `cycle-test-merge` (plan.md:38, 40, 42)**
The design writes `"at": "<time>"`, `"at": "<UTC ISO time>"` and nothing more. `cycle-schemas` must choose a JSON-Schema `pattern`/`format` for `stop.at`, `approved.at`, `runs[].at` and `tests[].at`, and `cycle-core`/`cycle-test-merge` must emit values that schema accepts. That is an interface between three tasks left unpinned — the exact failure the plan's own Phase 2 preamble says it is avoiding ("Schemas first: they are the interface both script tasks write against"). Fix: pin the format in `cycle-schemas` (e.g. `^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$`, matching feature.ps1's `Write-FeatureJsonFile`) and repeat it in the two later briefs.

**5. Severity: Major — `cycle-core` (plan.md:40)**
`approve` must store and print `title`, and D10 defines it precisely: first non-empty line of `checklist.md`, leading `#`/spaces stripped, cut by `Limit-CommitMessage`, empty title refused. But the brief's reading list is "D3-D5, Cycle files, Phases, Record checks, Output fields, Run ids, Caps, Collisions, Failure handling" — **D10 is not in it**. A worker following the brief will invent a title rule (trim? full first line? 72 chars?) and the merge commit message and the diff-review contract diverge. Add D10 to the list.

**6. Severity: Major — `cycle-core` + `cycle-test-merge` (plan.md:40, 42)**
`nextRunId` is never defined for any phase, yet `record` refuses unless `taskId` "is the next expected id for the step" and `status` must print `nextRunId`. The design gives the id *names* only. Undecided: during `executing` (is it `-w`, since fix-ups reuse `-w`?), during `diff-review` after a `findings` review (again `-w`?) versus after a `clean` review (no run follows — `null`? `-d<k+1>`?). Also undecided: does `nextRunId` follow `counters` or `runs[]` when a failed run consumed an id? Write the mapping as a table (`phase` → `nextRunId`, including `null`).

**7. Severity: Major — `cycle-core` (plan.md:40)**
Two functions are named but never placed: `Test-PrimaryPath` ("approve validates files.json plus the script path rules (Test-PrimaryPath)") and the D6 guard-path check, which both `approve` (reject a `primary` guard path) and `merge` check 8 need. The files list offers only light-cycle.ps1 for `cycle-core`, so it must live there — say so, and say whether the guard list is a file-top constant (like the caps) or a literal in the function. Otherwise `cycle-test-merge`, whose files are light-cycle.ps1 only, may find it in a place it cannot edit.

**8. Severity: Major — `cycle-schemas`, `light-skill` (plan.md:33, 55; standard "Target Scope & File Boundary")**
Three `files` entries are directory globs whose contents are fully known in advance: `skills/light-cycle/schemas/` (two files, both named in the brief), `skills/light-cycle/tests/fixtures/` (13 files, all named in the brief), `skills/light-cycle/templates/` (three files, named in the brief). The standard permits a glob only for generated output. List the exact paths; the fixture glob in particular lets `cycle-schemas` add unreviewed files that later tasks then write tests against.

**9. Severity: Major — Phase 1 and Phase 2 gates (plan.md:11, 29)**
The gates use `scripts/test.ps1 -Fast`, which excludes `-Tag 'Slow'`. Phase 1 rewrites both merge flows, and essentially every test that covers them is Slow: `feature.ps1 merge` (feature.Tests.ps1:2471), `feature.ps1 finish` (:3421), `feature.ps1 lock` (:660), and the new open-cycle tests will be tagged by analogy. So the phase-1 checkpoint would pass while the merge rewrite is untested. The design's P1 gate has no `-Fast`. Either drop `-Fast` for Phase 1/2 or state explicitly that the new WorkGuard/light-cycle tests carry no `Slow` tag (the worker-sandbox review found exactly this failure mode before: "a worker will tag it Slow by analogy and its acceptance command will never run it").

**10. Severity: Major — Phase 4 gate (plan.md:1, 72)**
"Phase tests 1-3 run … through `-SandboxRun`; phase 4 runs the full suite, whose delegate tests need one host run." The full suite *includes* `skills/delegate/tests`, which needs the host, so a sandboxed phase-4 gate cannot pass — and the design says every gate runs through `-SandboxRun`. Pin it: e.g. phase 4 = `-SandboxRun` over `skills/feature/tests, skills/light-cycle/tests` plus one host run of `skills/delegate/tests`, with the host command written out.

**11. Severity: Major — `workguard-move` (plan.md:15, 19)**
Scope is over the single-task budget: ~300 lines moved verbatim, a new lock with stack semantics, a new test file with two Describes, edits to three existing test blocks, and a `scripts/test.ps1` change — for `code-hard`, on an acceptance command that also runs the Slow-heavy `new`/`merge`/`finish`/`lock` Describes (a 1,840-line `code-hard` task hit its timeout on 2026-11-14 per `skills/delegate/SKILL.md`). There is a clean seam: (a) the pure move + test rewiring, (b) `Enter-WorkLock`/`Exit-WorkLock` + `WorkGuard locks` tests. Split it; `workguard-helpers` already proves the module is testable standalone.

**12. Severity: Major — every `code-hard` task (plan.md:15, 34, 35)**
No launch timeout is given. `delegate.ps1 -TimeoutSec` defaults to 900 s; the lead must be told what to pass (the worker-sandbox review's guidance to add "the lead launches this task with `-TimeoutSec N`" applies unchanged). `cycle-core`'s acceptance runs seven subprocess-heavy Describes over git repos; 900 s is optimistic.

**13. Severity: Major — `workguard-move` (plan.md:19)**
"the same `CreateNew` open" misdescribes the source. `Enter-FeatureLock` (feature.ps1:959-996) does `Test-Path` → `ReadAllText` → `WriteAllText`; there is no `[IO.File]::Open(..., CreateNew)` anywhere in the repo. The design (Risks, "Lock races") asserts CreateNew too. So the worker must decide whether to port the existing body faithfully (task says "the body of …") or introduce CreateNew (design says CreateNew, and it changes the takeover path: a stale file must be deleted/recreated, and the three existing lock tests at feature.Tests.ps1:661-698 exercise that path). Decide and write it: either "keep today's Test-Path/WriteAllText exactly, CreateNew is out of scope for this task", or "switch to CreateNew and delete a stale file before retrying", plus the test that proves the new branch.

**14. Severity: Major — `cycle-core` (plan.md:40)**
"a `New-FakeRun` helper as file 12 says" does not say which file it lives in. `skills/feature/tests/TestHelpers.ps1` is the natural home and is dot-sourced by the new suite — and it is *not* in `cycle-core`'s files, so a worker that puts it there is blocked or edits out of scope. Say "in `light-cycle.Tests.ps1`" (file 12 lists it among the test file's own setup).

**15. Severity: Major — `cycle-schemas` (plan.md:1, 38)**
The header says "Deviations from the locked design: none intended; bench.py's grouping…". But `cycle-schemas` deliberately moves two `files.json` rules out of the schema — "Path rules beyond the pattern (no `..` segment, no trailing `/`, forward slashes) are the script's job, not the schema's" — while design file 6 lists "no `..` segment and no trailing `/`" *as schema requirements*. Both are expressible in JSON Schema (`pattern: "^(?!.*(^|/)\\.\\.(/|$)).*[^/]$"`). Either implement them in the schema or record this as a second declared deviation with the reason; leaving it undeclared means the two tasks writing against this schema may disagree about who rejects what.

---

### Nits

**16. Nit — `cycle-test-merge` (plan.md:42).** A binary file's `--numstat` row is `-\t-\tpath`. Decide whether it counts 0, is skipped, or is refused, for checks 5, 6 and 9. The design only says "A binary file must be in `primary`".

**17. Nit — `cycle-core` (plan.md:40).** `stop` "creates `<work>` if it is missing" and also takes `<work>/.lock`; the order (create directory, then lock, then write) is not stated, and the lock file lives inside the directory being created.

**18. Nit — `workguard-move` (plan.md:19).** `Exit-WorkLock -Path` semantics are undefined for the cases the stack implies: wrong path (not the top of stack), a path never entered, and an already-deleted file. For a stack, "throw" vs "remove top anyway" is a real behavioural choice; one line in the brief settles it. Also worth stating that `Enter-WorkLock` creates the lock file's parent directory — `new` on a fresh repo takes `.xagent/work.lock` before `Enter-FeatureLock` ever creates `.xagent/`.

**19. Nit — `cycle-test-merge` (plan.md:42).** The filter omits `light-cycle schemas*`, `start*`, `record*`, `approve*`, `status*`, `stop*`, so a regression introduced while editing shared helpers (`Test-PrimaryPath`, guard check, envelope helpers) in the same file is invisible to that task. The Phase 2 gate catches it, but only if #9/#10 are fixed.

**20. Nit — `workguard-move` (plan.md:19).** Adding `skills/light-cycle/tests` to `scripts/test.ps1`'s `$candidates` has no test: the `scripts/test.ps1` Describe (feature.Tests.ps1:4147) only covers `-Fast`, tag exclusion and the empty-path message. Either accept it as untested and say so, or add one assertion that a plain run picks the folder up once it exists.

**21. Nit — live-skill mitigation (plan.md:1).** The "re-run the task's test and `feature.ps1 status` after each phase-1 merge" rule covers Phase 1 only, but `doctor-rule` (Phase 2) also rewrites feature.ps1 and `skill-routing` (Phase 3) rewrites live `feature/SKILL.md` and `brainstorm/SKILL.md` in the junctioned checkout. Extend the rule to those merges.

**22. Nit — `feature-guard` (plan.md:23).** The new work-lock busy text (`another session is working in this repo`) and the release order (feature lock, then work lock) are asserted nowhere; `WorkGuard locks` covers `Enter-WorkLock` in isolation only. One test holding `.xagent/work.lock` from a live pid and expecting `new` to refuse with that text is cheap.

**23. Nit — `light-docs` (plan.md:76).** The acceptance only greps `skills/light-cycle` and the "two permission rules" sentence (which is live — README.md:198 currently reads "the two permission rules"). The `## Layout` row, the Installation junction line and the CUJ rows in `docs/test-plan.md` are unverified. One more grep per item would pin them.
