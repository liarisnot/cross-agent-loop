<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a REVIEW of `docs/designs/light-cycle.md`. I'll read the design and the listed context, then check the codebase for reuse.The design is loaded. Next I’ll check the cited scripts and whether `WorkGuard`, family checks, and schemas already exist.The third skill matches the problem. Small changes should not pay the full `feature` cost, and `delegate` has no recorded approval or merge gate. That is the gap in the overview and in `docs/HANDOFF.md`. Alternatives A–K are real rejections. D2 correctly reuses `Get-RoleFamily` in `skills/delegate/scripts/Roles.psm1` instead of a new `models.json` family field. An `lc-` group in `benchmarks/bench.py` matches the existing `bs-` special case in `by_feature`. The findings are places that add a second mechanism beside one that already works, or that specify a launch the current scripts refuse.

## Findings

### 1. Reviews invent a second reviewer stack

**Severity:** Blocker

**Affected scope:** Terms (Goldfish); Decisions D5; Components (`-Profile review`); Routing and phases table (`record`); Detailed plan files 7, 9, and 10.

**Simplicity rationale:** A review run cannot be started as specified. `delegate.ps1` rejects `-Profile review` with no `-Persona`:

```1011:1013:skills/delegate/scripts/delegate.ps1
$personaFile = $null; $stdFile = $null
if ($isReview) {
    if (-not $Persona) { Fail "-Profile review requires -Persona (one of: $((Get-ChildItem (Join-Path $skillDir 'personas') -Filter *.md | Where-Object { $_.Name -ne 'README.md' -and $_.Name -notlike '*-standard.md' } | ForEach-Object BaseName) -join ', '))" }
```

`models.json` gives the `review` profile no default role. `Get-DefaultRole` throws `profile 'review' has no default role` unless `-Persona` maps through `lenses` or `-Role` names an existing role. Every current caller (`stages/design-review.md`, `build.md`, `signoff.md`) passes `-Persona`. The non-goal that forbids a new model role is right; the design still has to name an existing persona or role. `judge-a` is Grok, which is already a different family from the `code` worker (`composer-2.5`).

The same stack already produces the verdict D5 re-parses by hand. On a review, `delegate.ps1` prepends the persona and that persona's standard, then treats the task file as the document under review. When the model returns `review.schema.json` (`ready`, `ready-with-fixes`, `not-ready`), the script rewrites the review file to a `## Verdict:` heading and drops any other ending (`delegate.ps1` around the review-file write). `agy` reviews are always schema-bound, and `agy` is a legal read-only fallback. A missing custom last line is defined as `findings`, so a clean schema review can never record `clean`, and `feature` is not a value in that schema at all.

Reuse the existing contract: pick one persona (or `-Role` on an existing role), keep the checklist or diff as the target document, and map `## Verdict:` plus a Blocker finding when a really-a-feature criterion is met. The custom templates and the `VERDICT:` line are a second protocol the runner will overwrite or refuse.

### 2. `WorkGuard.psm1` copies the lock and leaves the move unbounded

**Severity:** Major

**Affected scope:** Decision D1; Technical Plan components; Detailed plan file 1 (`Enter-WorkLock`, the moved function list).

**Simplicity rationale:** A shared module is the small way to let `light-cycle.ps1 start` and `feature.ps1 new` / `finish` answer the same two questions. `Invoke-MergeNoFfOrAbort` is the right extraction: `Invoke-MergeFeature` and `Invoke-FinishFeature` each run `git merge --no-ff`, list conflict paths, and `merge --abort`. Callers should keep their own follow-up (finish still clears `signed-off` and switches branches).

The rest of the move is larger than that need. `Get-InProgressFeatures` is the only feature question the cycle asks, and it does pull `Get-FeatureList` and the stage helpers. `Invoke-GitRepo` is not part of that export. It is the script-local git wrapper, about ten lines, used throughout `feature.ps1` (dozens of call sites). "Whatever private helpers they call" reads as an invitation to move that wrapper into the module and retie the whole script. Leave `Invoke-GitRepo` in `feature.ps1`. Give the module its own private copy.

`Enter-WorkLock` copies `Enter-FeatureLock` (`feature.ps1` around 959–1005): same pid and start-time liveness test, new path `.xagent/work.lock`. One function with a lock-path parameter covers both. The repo lock has to stay the outer lock. `new` and `finish` already take `.xagent/features/<name>/.lock` inside those commands. The opposite order deadlocks.

### 3. Changelog is required and also forbidden

**Severity:** Major

**Affected scope:** The guarded merge, checks 6 and 7; `files.json` `envelope.changelog` (Cycle files and file 6).

**Simplicity rationale:** Two switches describe one policy, and together they cannot succeed. Check 6 allows `CHANGELOG.md` only when `envelope.changelog` is on. Check 7 fails the merge when the repo has a `CHANGELOG.md` and that file did not change. With the flag off, a missing edit fails check 7 and an edit fails check 6. The flag does not opt out.

This repo's changelog rule lives in `docs/HANDOFF.md` (add an `[Unreleased]` entry when a change merges). The skill is also for other repos. A mandatory changelog on every repo that happens to contain that file is a local release habit turned into a gate. Keep a single rule: the checklist opts in by listing `CHANGELOG.md` or by setting the envelope flag, and the merge allows the file only in that case. Do not also demand the edit whenever the file exists.

### 4. `record` does not enforce the phase diagram

**Severity:** Major

**Affected scope:** Phases diagram and the command table (`record`); skill invariants in file 7 ("no worker before `approve`").

**Simplicity rationale:** The script is the gate that skill prose is not allowed to be. `merge` checks the phase. `record` does not. Nothing in the refusal column stops `record -Step worker` during `checklist` or `checklist-review`, and that step fast-forwards `fix/<name>` to the worker branch. The lead can spend a worker run, and land it on the cycle branch, before the only planned approval. The invariant stays a sentence in `SKILL.md`.

The small fix is a refusal: worker records only in `executing`, checklist-review records only in `checklist-review`, diff-review records only in `diff-review`. That is one check on the command that already moves the branch, not a new phase machine.

### 5. Envelope path rule is a second allow-list

**Severity:** Nit

**Affected scope:** Terms (File list); Decision D7; guarded merge check 6; `files.schema.json` `envelope.fixtures`.

**Simplicity rationale:** `primary` is already the list of paths the change may touch. D7 adds a location rule, then a substring rule ("name contains `test`"), then an extra glob array. The substring matches any file whose name happens to contain those letters (`greatest.ps1`, `contest.md`) as long as it sits in the right folder, and it misses test files that do not use that spelling. `envelope.fixtures` is a third way to widen scope for layouts nobody has hit yet.

Put unexpected test and fixture paths in `primary` when the checklist knows them. Keep the envelope to the one case D7 is for: a new test file in a primary file's folder or in that folder's `test`, `tests`, or `fixtures` subfolder, under the line cap. Match a real test suffix or prefix, not a substring. Drop the fixtures globs until a cycle needs a path that rule cannot name.

### 6. An unreadable cycle record wedges both skills

**Severity:** Nit

**Affected scope:** File 1 `Get-OpenCycles`; command table `stop`; CUJ 4.

**Simplicity rationale:** A `cycle.json` that fails to parse counts as open, so `light-cycle.ps1 start` and `feature.ps1 new` both refuse. `stop` is specified only as "moves to `stopped`", which assumes a record it can update. The recovery is then a hand delete of a gitignored folder, on the same path the user is told to use the script for. `stop` should write `stopped` (or remove the record) when the file is missing or unreadable, so one corrupt file cannot block the other skill.
