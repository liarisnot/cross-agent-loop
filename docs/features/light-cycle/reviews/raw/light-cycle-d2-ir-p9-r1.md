<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
## Review: `docs/designs/light-cycle.md` (lines 1–717) — Implementation Readiness

Assessed as the engineer who has to sit down and write files 1–19 in the given phase order, with only this document and the repo. Findings are ordered by severity.

---

### 1. Severity: Blocker
**Affected scope:** File 1 (`WorkGuard.psm1`, lines 465–487), File 4 (`feature.Tests.ps1`, lines 512–518), Phase P1 gate (line 457)

**Finding & Guidance:** Moving `Normalize-ScopePath`, `Convert-ScopeGlobToRegex` and `Test-PathInScope` out of `feature.ps1` breaks the existing suite that P1's gate requires to pass. `skills/feature/tests/feature.Tests.ps1` lines 171–230 do:

```173:177:skills/feature/tests/feature.Tests.ps1
        . (Get-FeatureFunctionScript -Name @(
                'Normalize-ScopePath', 'Convert-ScopeGlobToRegex', 'Test-PathInScope',
                'Get-OverlapKey', 'Test-OverlapKeysOverlap'
            ))
```

`Get-FeatureFunctionScript` (TestHelpers.ps1 lines 92–107) parses `feature.ps1`'s AST and throws `function not found: Normalize-ScopePath` once those three are module members. File 4's change list adds three new tests but says nothing about this block, so the plan's own P1 gate ("`Invoke-Pester skills/feature/tests` passes") is red with no instruction for fixing it.

The plan must state one of: (a) extend File 4 to re-source the path-rules block from `WorkGuard.psm1` (e.g. add a `Get-WorkGuardFunctionScript`/`Import-Module` variant in `TestHelpers.ps1`, which then also becomes a modified file in the P1 allowlist), or (b) keep the three functions duplicated in `feature.ps1` and have it call the module's copies. Pick one and put it in File 1/File 4/`TestHelpers.ps1` explicitly — right now the implementer would have to invent it, and the second option silently changes the file count for P1.

---

### 2. Severity: Blocker
**Affected scope:** File 2 `Get-DoctorPermissionRules` (line 498), File 4 doctor test (line 518), Phase P1 gate (line 457)

**Finding & Guidance:** P1's gate is "`feature.ps1 doctor` prints the three permission rules", but the third rule is added "when that file exists beside `feature`" and `skills/light-cycle/scripts/light-cycle.ps1` is File 5, created in **P2**. At P1 `Get-DoctorPermissionRules` (feature.ps1 lines 3164–3172) returns two entries, so the gate cannot pass. The matching test in File 4 ("`doctor` lists the `light-cycle.ps1` rule when the file exists") is worse: `feature.Tests.ps1` invokes the real `feature.ps1` from `$PSScriptRoot`, so the test can only observe the repo's actual tree — it cannot create the file without touching the real `skills/light-cycle/`.

Decide and write down: either move the doctor rule + its test to P2 (and make P1's gate "prints the two rules as today"), or create a placeholder path in P1. Also give the test a mechanism — e.g. move the path computation into a `Get-DoctorPermissionRules -LightScript <path>` parameter the test can pass, which is itself a File 1/File 2 signature change that should be listed.

---

### 3. Severity: Blocker
**Affected scope:** [Cycle files](#cycle-files) (lines 195–205), [Output fields](#output-fields) (lines 246–255), File 5 (lines 522–533), File 6 (lines 535–545), File 12 fixtures (lines 616–627)

**Finding & Guidance:** The plan describes `cycle.json` and the `delegate.ps1` hand-off in prose but never fixes the machine contract, so the implementer must design it. Missing, concretely:

- `counters`: "checklist rounds, worker runs, diff reviews and tests" (line 200) — no property names. `record`, `merge` check 10, `status.counters` and the schema all key off these names.
- `runs[]`: "step, run id, agent, model, family, the commit the run saw, verdict, `ok`, error, and … the two file hashes" (line 203) — no property names, no nullability rules (e.g. `verdict`/`commit` for a worker run), no shape for `step`.
- `tests[]`: "commit, status, exit code, time" (line 205) — same problem, and merge check 4 tests `status: ran` against a name nobody has fixed.
- `status.runsLeft` (line 255) — the formula is never given (12 minus what? the prompt count? recorded runs?).
- The `delegate.ps1` summary fields `record` consumes (`taskId`, `reviewFile`, `ok`, `timedOut`, `sessionId`, `model`, `baseSha`) are only implied by the Record-checks bullets; `summary-worker-ok.json`/`summary-review-ok.json` (lines 621) cannot be written from the document.
- The worker branch and worktree: D3 says the worktree is `xagent/lc-<name>-w` (line 84), but `delegate.ps1` places worker worktrees at `<repoParent>\<repoName>.xagent\<TaskId>`, and `record -Step worker`, `test`, and `status.workerWorktree` all need the path. Neither the derivation (repo parent + repo leaf + `.xagent` + `<taskId>`) nor the rule "take `worktree`/`branch` from the summary, model/family only from `runs.jsonl`" is stated.

Write out the full JSON shape of `cycle.json` and `files.json` (property names, types, required, null-allowed) in the design itself, not "the fields in Cycle files". Otherwise three separate implementers — the script, the schema, the fixtures — will invent three incompatible records.

---

### 4. Severity: Blocker
**Affected scope:** `test` row of the Phases table (line 229), [Caps](#caps) (lines 315–316), [Failure handling](#failure-handling) (lines 330–339), File 5 `test` (line 529)

**Finding & Guidance:** `test` is specified only for the happy path: "Only `status: ran` with exit code 0 passes", and the Caps table says a timeout "counts as a failed test". Every other outcome of `delegate.ps1 -SandboxRun` is unmapped, and one of them is certain to happen on the first real cycle:

- `status: environment-missing` — a worker that adds a dependency, or any environment that changed since the single approval-time `-SandboxEnv -Base fix/<name>`. As written this becomes "a failed test", which sends the cycle back to a worker that cannot fix it, burning the 3 worker runs and the 12-run cap, and ends in a stop. The design must say this is a stop with the `proposal.text` shown to the user (or a documented `-Apply` step), not a test failure.
- `sandbox: no free slot` (`-SandboxRun` prints `{ok:false,error}` with exit 1) — Failure handling covers the *review/worker* case ("pause and tell the user") but `test` has no rule; the implementer must decide whether it stores a result at all.
- `ok: false` for any other `sandbox:` reason — same question.
- Whether a `timeout`/`environment-missing` result consumes the "one result per worker commit" slot (line 316), i.e. whether `test` can be re-run on the same tip after the environment is built.

State explicitly: which `status`/`error` values produce a stored `tests[]` row, which produce a refusal, which move the phase to `executing`, and which stop the cycle.

---

### 5. Severity: Blocker
**Affected scope:** `stop` row (line 231), File 5 `stop` (line 533), File 6 `cycle.schema.json` (lines 536–541)

**Finding & Guidance:** "`stop` … with a missing or unreadable `cycle.json`, writes a fresh record in `stopped`" is inconsistent with "`cycle.json` is validated against `cycle.schema.json` with `Test-Json` before every write" and with the schema's required fields (`name`, `branch`, `baseSha`, `phase`, `approved`, `counters`, `runs`, `tests`). On a corrupt record the script does not know `branch` or `baseSha`, so either the fresh record fails validation (and the one repair path the design promises is unusable) or the schema is weaker than stated.

The plan must say which fields a `stop`-recovery record carries and where `branch` comes from when the record is unreadable (derive `fix/<name>` from `-Name`; `baseSha` from `git merge-base main fix/<name>` or left `null`), and the schema must permit that shape. Also state which lock `stop` takes on this path, since `<work>/.lock` needs `<work>`.

---

### 6. Severity: Major
**Affected scope:** [Collisions](#collisions-g6) (lines 319–327), `merge` row (line 230)

**Finding & Guidance:** The lock design gives `merge` only the repo lock (`.xagent/work.lock`) and gives `record`/`approve`/`test` only the per-cycle lock (`<work>/.lock`). But `merge` *writes* `cycle.json` (phase `merged`/`stopped`) and *reads* counters, runs and test results, and `record` mutates exactly those fields. The two are therefore not mutually exclusive, and the merge's ten checks can be evaluated across a concurrent `record` that advances `fix/<name>` or adds a run — the precise failure the guarded merge exists to prevent.

Say that `merge` (and `start`, which creates the record) takes **both** locks, with a fixed acquisition order (repo lock, then cycle lock, then release in reverse — the module already has stack semantics per line 477), and that `record`/`approve`/`test` take the cycle lock only.

---

### 7. Severity: Major
**Affected scope:** File 7 "Test, then merge" (line 567), CUJ 1 step 5 (line 134), G2 (line 56)

**Finding & Guidance:** The success path cleans up the worker only: "After the merge, run `delegate.ps1 -Cleanup -Repo <repo> -TaskId lc-<name>-w`" (line 567). The Stops branch does enumerate the review ids (line 571), but nothing on the clean path removes the detached read-only worktrees of `lc-<name>-c1`, `-c2`, `-d1..-d3` (each a `worktree add --detach` under `<repo>.xagent\`). CUJ 1 step 5 promises "every run is cleaned up", so the two statements disagree and the implementer will follow the command-level instruction — leaking up to five worktrees per cycle and leaving `merge`'s "one open piece of work" invariant harder to reason about.

Add the explicit cleanup loop for every review id to the merge path in File 7 (and say what happens when a `-Cleanup` call fails there: report in one line, do not stop).

---

### 8. Severity: Major
**Affected scope:** D5 (lines 91–98), File 14 checklist standard (line 657), File 12 verdict fixtures (line 627)

**Finding & Guidance:** The mechanical core of G8/CUJ 3 is a text parse with no grammar. Undefined: what a "criterion name" is (must it equal one of `interface|size|trade-off|guard` case-sensitively?), whether the quoted checklist line is verified against `checklist.md`, which separators are accepted (`—` vs `-`, the two are mixed in the design itself at line 143 vs line 657), whether the label is `REALLY-A-FEATURE:` at column 0 or anywhere in the line, and how the two D5 sentences interact — "any line that starts with `REALLY-A-FEATURE:` makes the verdict `feature`" and "A `REALLY-A-FEATURE:` line without a criterion name counts as `findings`" both apply to the same line, so the implementer must decide precedence (and then what happens with two such lines, one valid and one not).

Also: `## Verdict:` first-wins and `VERDICT:` last-wins can both be present in a Cursor free-text report that happens to quote the schema form; say which wins when both appear.

Give the exact regex(es), the criterion validation rule, the tie-break between the two forms, and one fixture per case (`File 12` already lists the fixtures — they need shapes).

---

### 9. Severity: Major
**Affected scope:** D4 (line 86), Record checks (line 242), Caps model-run row (line 312), File 12 "a run folder the lead never recorded" (line 630)

**Finding & Guidance:** The run count is "the `*.prompt.txt` files in every `.xagent/runs/lc-<name>-*` folder" under a repo whose records are never deleted. Two consequences the plan does not address:

- A stopped or merged cycle of the same name (or a name that is a *prefix* of the new one — `status` vs `status-last-task`) matches the same folder glob. `stop` keeps the record and the run folders, so a later cycle can start with a non-zero count out of the 12-run cap, or be refused outright at `start` with no explanation.
- The cap is only checked at `record`, after the launch has already happened, so "a 13th launch, which is refused" (line 630) is not what the code can do; the test name needs correcting or the check needs to move/gain an early guard (`start` and `status.runsLeft` read the same count, so the lead could see it coming — say so).

Specify exact folder matching (`lc-<name>-c1|c2|w|d1|d2|d3`, not a prefix glob) and what `start` does about pre-existing folders for the name (refuse, or ignore folders older than the current `cycle.json`'s creation time). Pick one; both are testable.

---

### 10. Severity: Major
**Affected scope:** File 7 (lines 550–580), Phases table (lines 221–232), File 5 parameters (line 523)

**Finding & Guidance:** Unlike `<delegate dir>`/`feature.ps1` in every sibling skill, SKILL.md never defines the literal invocation form for the cycle script, and no command line for `light-cycle.ps1` appears anywhere in the design — the Phases table says "run `start`", "run `approve`". Concretely missing:

- the `pwsh -NoProfile -File <light dir>/scripts/light-cycle.ps1 <sub>` wrapper text (File 7 defines `<light dir>` but not the command form);
- whether every call passes `-Repo <repo> -Name <name>` (the delegate commands pass `-Repo`; the cycle commands' examples pass neither);
- which parameters are mandatory per subcommand (`-Name` for all? optional for `status`? `-Repo` resolved from cwd as `feature.ps1` does, or required?).

The lead is an LLM following prose; without the literal lines it will guess, and a guessed `-Repo` spelling (drive alias vs real path) also breaks the `runs.jsonl` full-path comparison at line 526.

---

### 11. Severity: Major
**Affected scope:** D10 (line 118), Run commands "lead commit" (line 277), [The guarded merge](#the-guarded-merge) (line 301)

**Finding & Guidance:** The commit and merge messages are "`fix(<name>): <checklist title>`", and the title is `checklist.md`'s first line — which is a Markdown heading. Nobody says whether the leading `#` and whitespace are stripped, whether a multi-word or over-long title is truncated (feature.ps1 has `Limit-CommitMessage` at line 179 for exactly this), or that the same string must be used for the worker commit and the merge commit. The script builds the merge message; the lead builds the worker message — two independent derivations of "the title" from the same file.

State: the exact extraction (first line, `^\s*#+\s*` stripped, trimmed), the reuse of `Limit-CommitMessage` (and therefore that it moves into `WorkGuard.psm1` or is duplicated), and that `merge` fails if the first line is empty.

---

### 12. Severity: Major
**Affected scope:** CUJ 4 (line 155), File 7 Stops (lines 569–575), `start` refusal (line 224)

**Finding & Guidance:** The user's escape hatch is "drop the cycle", which runs `stop` — and `stop` deliberately keeps `fix/<name>`. But `start` refuses when "`fix/<name>` exists", so after a drop the same change can never be cycled again under that name, and the skill has no instruction to delete the branch, no instruction to tell the user that, and no rule on what happens to the leftover `.xagent/light-cycle/<name>/` record. The user is left with a branch they must remove by hand and no text telling them so.

Add to the Stops branch: after `stop`, tell the user the branch is kept and give the one-line drop command (`git -C <repo> branch -D fix/<name>` plus `git -C <repo> worktree remove <worker worktree>`), and state whether a new `start` reuses or refuses the existing record folder.

---

### 13. Severity: Nit
**Affected scope:** [Output fields](#output-fields) (lines 246–255)

**Finding & Guidance:** "Each command prints `ok`, `name` and `phase`" contradicts the `status` row (`cycles[]`, no single `name`/`phase`) and is unhelpful for `start | merge`, which print extra fields. Restate per command, or say "`name` and `phase` where a single cycle is addressed".

---

### 14. Severity: Nit
**Affected scope:** File 6 `files.schema.json` (lines 541–544)

**Finding & Guidance:** "`primary`: … matching `^[^*?\[\]]+$`, with no `..` segment and no trailing `/`" is three separate constraints, only the first of which has a pattern. Give the two remaining regexes (`(^|/)\.\.(/|$)` as a `not` pattern, and a pattern excluding `/$`) or state that the script enforces them in code after `Test-Json` — the "checked on every write and read" claim at line 188 needs one owner.

---

### 15. Severity: Nit
**Affected scope:** File 17 (lines 681–687), File 4 (line 518), README line 198

**Finding & Guidance:** `README.md` line 198 currently reads "add the two permission rules it prints (one for `feature.ps1`, one for `delegate.ps1`)". File 17 lists a new allow rule but not this sentence, so the docs would ship saying "two" while `doctor` prints three, and P1's gate wording inherits the same drift. Add the sentence to File 17.

---

### 16. Severity: Nit
**Affected scope:** Record checks (line 236), Run ids (lines 260–264)

**Finding & Guidance:** The rule "a failed launch … is stored with its error and counts toward the run cap, but is not a step" does not say whether it consumes the step's `c<k>`/`d<k>` id (so `nextRunId` stays put), nor whether it appears in `runs[]` alongside the retry that reuses the same id. Both matter: `record`'s "the summary's `taskId` is the next expected id for the step" check has to be written against one interpretation, and `status.nextRunId` is what the lead uses to build the next command. Say it in one sentence.

---

## Overall

The architecture, decisions and trade-offs are unusually well argued, and the phase/state table is close to executable. It does not yet meet the Zero-Decision Rule: the record and hand-off formats (finding 3), the `test` outcome matrix (4), the verdict grammar (8) and the stop-recovery record (5) are all left for the implementer to design, and two phase gates (1, 2) cannot pass as written. Findings 1–5 are the ones that will stop a first attempt cold; the rest produce silent divergence between the script, its schema, the fixtures and the skill prose.
