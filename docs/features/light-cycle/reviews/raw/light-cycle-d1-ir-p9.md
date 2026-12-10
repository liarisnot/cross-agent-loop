<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
## Implementation Readiness Review — `docs/designs/light-cycle.md` (lines 1–486)

**Verdict: not ready to implement.** The architecture and the decisions (D1–D7) are coherent, and the guarded-merge check list is the strongest part of the document. But the Detailed Implementation Plan (lines 310–471) leaves several decisions that only the implementer can make, and three of them are load-bearing: nothing in the design creates the worker's commits, nothing records the checklist hashes the reviewer actually saw, and no `delegate.ps1` command line is ever specified. A fresh session would have to invent the core of the evidence chain.

---

### BLOCKERS

**B1. No step creates the worker's commits. `record`/`merge` assume commits exist that nothing makes.**
Scope: D3 (line 82), `record` row (lines 178–180), merge check 6 (line 196), CUJ 1 (line 95), file 7 "Execute" (line 383), file 11 (lines 426–429).
Finding: `record -Step worker` "fast-forwards `fix/<name>` to the head of `xagent/lc-<name>-w`" and the merge diffs `baseSha...fix/<name>`. Yet `delegate.ps1` tells every worker *not* to commit (`delegate.ps1` line 1110: "Do NOT git commit or git push"), `skills/delegate/SKILL.md:221` says "Workers must not `git add` or `git commit`; the lead commits", and the sandbox contract reinforces it. Nothing in the plan commits the worktree: no `git add` argv, no exclusion list (`:(exclude,glob)**/__pycache__/**`, `.venv`, `.xagent`), no commit message, and no statement of *where* the commit happens (worker worktree) or that the lead is the one who does it. `feature` is explicit about all of this (`skills/feature/stages/build.md:153–156,164`).
Guidance: add a named step between worker run and `record -Step worker`: exact `git -C <worktree> add -A -- . <excludes>` and `git commit -m "fix(<name>): <first checklist line>"` (or a different fixed message), state that the lead commits and the worker never does, and state whether `record` fast-forwards `fix/<name>` to that commit (so the "descendant of `fix/<name>`" refusal has a defined subject).

**B2. The checklist review cannot be bound to the approved hashes — `approve`'s main refusal and merge check 2 are unimplementable from the recorded data.**
Scope: `cycle.json` `runs[]` (line 161), `approve` row (line 179), merge check 2 (line 195), `record` (lines 356–357).
Finding: `approve` refuses unless there is "No clean checklist review **on the current hashes**", and `record` stores only "the commit the run saw" (the delegate `baseSha`). `checklist.md` and `files.json` live under `.xagent/light-cycle/<name>/`, are git-ignored and never committed, so no commit identifies their content. The reviewer's `baseSha` is `main`'s head and says nothing about the checklist. The implementer cannot write this refusal without inventing a new field.
Guidance: specify that `record -Step checklist-review` stores the SHA-256 of `checklist.md` and of `files.json` as they existed at that moment, and that `approve` compares those against the files on disk before storing them. Also state what happens if the lead edits either file between a clean review and `approve` (today: silently undetected until merge check 2).

**B3. The review lens (persona) is never chosen, and `delegate.ps1` hard-fails without one.**
Scope: SKILL.md sections (lines 383–385), templates 9/10 (lines 408–421), G3 (line 49), merge check 3 (line 195).
Finding: Every review in the cycle is "a `-Profile review` lens", but `delegate.ps1` refuses a review run with no `-Persona` ("-Profile review requires -Persona (one of: …)", line 1011). Which persona is a real design choice, not a mechanical one: the persona determines the role in `models.json` `lenses`, therefore the candidate models, therefore the *family* that merge check 3 tests. Two obvious candidates are actively wrong here — `comprehension` resolves to `preflight` = `composer-2.5`, the same model as the worker (`models.json` lines 21, 11), so a diff review under that lens can never be cross-family. Whether to pass `-Standard` is a second open decision: with the default, `implementation_readiness` pulls `implementation-readiness-standard.md` from `personas/standards.json`, which is not the rubric the templates describe.
Guidance: name the persona for each of the two reviews (checklist and diff), give the resolved role and the expected family, state whether `-Standard` is passed and which file, and add the resulting `delegate.ps1` invocation to the plan. If the two reviews may use different personas, say so.

**B4. No exact `delegate.ps1` command lines for the three run steps, and no task-file path convention.**
Scope: file 7 "Checklist review" (line 383), "Execute" (line 383), "Diff review" (line 385), "Fix-up" (line 386), templates 9/10.
Finding: `delegate.ps1` fails without `-TaskFile` ("-TaskFile is required", line 891) and needs `-TaskId` to satisfy `record`'s `^lc-<name>-(c[12]|w|d[1-3])$` check. The plan gives neither the task-file path the lead must write nor a single complete invocation. `feature`'s equivalent step spells out the whole argv (`skills/feature/stages/signoff.md:55`). The implementer must otherwise decide the task-file location, the `-TargetFile` set, `-Base`, `-TimeoutSec`, `-Persona` and `-TaskId` for each step.
Guidance: add three literal commands (checklist review, worker, diff review) plus the fix-up variant with `-Resume`, in the shape `<command> -Profile … -Persona … -Repo <repo> -Base … -TaskId lc-<name>-c1 -TaskFile <repo>/.xagent/light-cycle/<name>/review-c1.md -TargetFile <repo>/.xagent/light-cycle/<name>/checklist.md,... -TimeoutSec …`.

**B5. How the diff reaches the diff reviewer is unspecified — and for an `agy` lens the reviewer cannot fetch it.**
Scope: file 10 inputs (line 419), file 7 "Diff review" (line 385).
Finding: Template 9 says the checklist is copied in with `-TargetFile`; template 10 says only "plus the diff `baseSha...xagent/lc-<name>-w`". A read-only review worktree is detached at `-Base` and its checkout does not contain the fix, so the reviewer must either run `git diff` itself or be handed a diff file. For `agy`, `delegate.ps1` appends "Read files only with your file-reading tools: shell commands are denied in this mode" (line 1169), so a shell-fetched diff yields no review at all. The `drift` step in `feature` handles exactly this by writing `final.diff` and passing `-TargetFile` (`signoff.md:32–35,55`).
Guidance: state that the lead writes the diff to a fixed path (e.g. `.xagent/light-cycle/<name>/review-<dN>.diff`) with a given `git diff` argv, passes it with `-TargetFile`, and that `record` does not check its freshness (or, if it should, record the head SHA the diff was made from).

**B6. `primary` / envelope path semantics are undefined, for the check that is the whole point of the design.**
Scope: `files.json` (lines 156–157), schema (line 370), merge check 6 (lines 196–200), `approve` guard-path refusal (line 179).
Finding: "Every changed path is in `primary` or the envelope" needs a matching rule. Is a `primary` entry an exact file, a directory prefix, or a glob? The schema only says "repo-relative paths with forward slashes and no `..`", which permits directories; git paths are case-insensitive on this machine; `.xagent` and `.venv` are already excluded elsewhere. `feature.ps1` already has `Normalize-ScopePath` / `Convert-ScopeGlobToRegex` / `Test-PathInScope` with defined semantics (`feature.Tests.ps1:180–194`), and the design neither reuses them nor rejects them.
Guidance: state the rule explicitly (recommended: reuse `Normalize-ScopePath`/`Test-PathInScope` from `feature.ps1`, move them into `WorkGuard.psm1`, and say so in file 1), say whether `primary` may hold directories or globs, and mirror the same rule for the guard-path refusal at `approve` and merge check 8.

**B7. No implementation phases or checkpoints — 17 files, one cross-script refactor, one flat list.**
Scope: lines 310–471 and the Verification Plan (474–484).
Finding: The standard requires logical incremental phases, each leaving the tree buildable and testable. The plan is a flat numbered file list with a single global verification block at the end. In practice the boundary matters: `WorkGuard.psm1` + `feature.ps1` + `feature.Tests.ps1` must land together or `feature.ps1` breaks; `light-cycle.ps1` needs the schemas and the module; the SKILL.md, templates, criteria and routing tests are a third group. A fresh implementer has to invent that grouping and its per-step test gate.
Guidance: add 3–4 phases with explicit exit criteria, e.g. P1 module + `feature.ps1` + `WorkGuard.Tests.ps1` + `feature.Tests.ps1` (gate: `Invoke-Pester skills/feature/tests` green, `feature.ps1 doctor` still works); P2 schemas + `light-cycle.ps1` + `light-cycle.Tests.ps1`; P3 skill prose, templates, `criteria.md`, `Routing.Tests.ps1`, sibling SKILL.md edits; P4 docs (`README`, `CHANGELOG`, `test-plan`, `bench.py`).

**B8. What `record` can actually read is not what D4 claims, so the cross-family refusal rests on a lead-written file.**
Scope: D4 (line 84), `record` (lines 355–358), Trust (line 237), merge check 3 (line 195).
Finding: D4 says the script "reads agent, model, family and verdict from those files, not from the lead's words". The only file in `.xagent/runs/<id>/` that names a model is the review report's header comment (`<!-- persona: … | agent: … | model: … -->`, `delegate.ps1:1429,1446`) — which exists for reviews only, not for the worker. The worker's `agent`/`model` therefore come from the summary JSON the lead saved, i.e. exactly the lead-written artifact the trust paragraph says a fake would have to work around. A lead could label the worker `grok-4.7-high` and any reviewer becomes "cross-family".
Guidance: state the source per field (worker model from the summary, or from `runs.jsonl` under `%LOCALAPPDATA%\xagent\`, matched by `taskId` + `ts`; review model from the review file header), and amend the Trust paragraph so it does not overclaim.

---

### MAJORS

**M1. `VERDICT:` last-line parsing conflicts with the `agy` structured-output path.**
Scope: D5 (line 86), `record` (lines 356–357), templates (lines 413, 421).
Finding: On an `agy` review run, `delegate.ps1` passes `--json-schema review.schema.json`, whose `verdict` enum is `ready | ready-with-fixes | not-ready`, then rewrites the report as `## Verdict: <verdict>` plus one block per finding (`delegate.ps1:1435–1446`). The review file's last non-empty line is then a finding's description, never `VERDICT: clean`. Under D5 that counts as `findings`, so every Gemini checklist review forces a second round and eventually a stop — the Gemini family becomes unusable for reviews while the design assumes it may be chosen.
Guidance: either forbid `-Persona`/roles that can resolve to `agy` for the two reviews (and say so), or extend the parse: accept `VERDICT: <x>` on the last non-blank line *and* `## Verdict: <x>` with a mapping table (`ready`→clean, `ready-with-fixes`/`not-ready`→findings), and state the precedence.

**M2. The phase machine assigns no command to three of its states.**
Scope: phase diagram (lines 165–171), command table (lines 173–187).
Finding: `checklist-review`, `awaiting-approval` and `diff-review` are written by nobody. `merge`, `test` and `compliance` all refuse unless the phase is `diff-review`; `approve`'s refusal column never mentions the phase. So the implementer must decide which command writes which phase and what each `record -Step` requires of the current phase.
Guidance: add a column or sentence per command: `record -Step checklist-review` allowed in `checklist`/`checklist-review`, sets `checklist-review`, and sets `awaiting-approval` when the verdict is clean; `record -Step worker` sets `executing`; `record -Step diff-review` sets `diff-review`; `approve` requires `awaiting-approval`.

**M3. Merge check 7 contradicts `envelope.changelog`.**
Scope: `files.json` (line 157), merge check 7 (line 198).
Finding: "When the repo has a `CHANGELOG.md`, it changed." — unconditionally. In this repo, a `files.json` with `envelope.changelog: false` can therefore never merge. Either the flag is dead or check 7 must read it.
Guidance: make check 7 conditional on `envelope.changelog`, and state what `changelog: false` is for (a repo with no CHANGELOG, a docs-only change…).

**M4. `merge` deletes `xagent/lc-<name>-w` while its worktree still exists.**
Scope: file 5 `merge` bullet (line 366), CUJ 1 (line 95).
Finding: `git branch -d xagent/lc-<name>-w` fails ("cannot delete branch … checked out at …") while the worker worktree from the last run exists. The design never says the merge removes or cleans the worker worktree first, nor that `record`/`merge` may call `delegate.ps1 -Cleanup` (which would also need the branch to be merged into `HEAD` = `main`, true only after the merge commit).
Guidance: order the merge steps: merge → `delegate.ps1 -Cleanup -TaskId lc-<name>-w` (now merged, so it succeeds) → `git branch -D fix/<name>` → phase `merged`; or drop the branch deletion from `merge` and put it in the skill's cleanup step.

**M5. `stop`'s cleanup command fails for the worker id, so the G7 stop path does not work as written.**
Scope: file 7 "Stops" (lines 387–389), G7 (line 60), `status` (line 368).
Finding: `delegate.ps1 -Cleanup` for a non-read-only task refuses with `Fail` and exit 1 when the branch is not merged into `HEAD` (`delegate.ps1:862`), and it is not, since the work is unmerged on a stopped cycle. Review ids clean up fine (read-only). So "run `delegate.ps1 -Cleanup` for every `lc-<name>-*` id" produces a failure the skill is told to treat as a problem, and the worker worktree is kept anyway (which is what G7 wants, but by accident and via an error path).
Guidance: say explicitly that the worker id is cleaned only when it is merged, and otherwise it is left in place and reported; or that `stop` removes the read-only worktrees of the review ids only.

**M6. `Invoke-GitRepo` and friends are outside the stated move list but inside the moved functions' call graph.**
Scope: file 1 bullets (lines 312–313), file 2 (lines 323–331).
Finding: `Get-FeatureBranchNames`, `Get-FeatureJsonFromRef` and `Get-FeatureList` all call `Invoke-GitRepo`, which `feature.ps1` uses at ~40 call sites outside the moved set. "And whatever private helpers they call" is ambiguous about a script-level function that must keep working in `feature.ps1` too: exported from the module (change of resolution for all 40 sites) or duplicated (two implementations of the same git wrapper)? Same question for `Ensure-XagentExclude`, which `light-cycle.ps1` needs for `.xagent/light-cycle/` and which is not in any list.
Guidance: name the moved function set exhaustively, state that `Invoke-GitRepo`, `Ensure-XagentExclude`, `Assert-OneLine` and `Limit-CommitMessage` are either exported from `WorkGuard.psm1` (and `feature.ps1` keeps calling them unchanged) or stay duplicated on purpose; list every exported name.

**M7. The `-SandboxRun` call for tests does not match the fixture the test plan relies on.**
Scope: file 5 `test` bullet (line 363), file 11 (line 426).
Finding: The plan runs `-SandboxRun -Repo <repo> -Base fix/<name> -Command <files.test> -TimeoutSec 900`, but `skills/feature/tests/fixtures/fake-delegate.ps1` requires `-Worktree` (`[IO.Path]::GetFullPath($Worktree)` at line 13 throws on an empty value) and is written for the `-Worktree` form that `feature.ps1 verify` uses. The fixture is not in the target file list, so the implementer would have to edit a shared fixture (`skills/feature/tests/fixtures/`) that the design does not authorize — and a light cycle could not touch it either (guard path).
Guidance: either use `-Worktree <worker worktree>` like `feature` does (and say so), or add `-Base` support to the fixture and list `skills/feature/tests/fixtures/fake-delegate.ps1` as a modified file with the added parameter documented.

**M8. `feature`'s prose is not told how to report an open cycle, which is half of G7/CUJ 4.**
Scope: file 13 (lines 442–448), CUJ 4 (lines 108–113), G7 (line 60).
Finding: CUJ 4's "Then" says the lead reports the open cycle's name, phase, branch and remaining worktrees and offers "drop the cycle" / finish by hand — but the only `feature` changes planned are a must-not-fire row, a `new` failure note, and the brainstorm option. `feature.ps1 status` does not report cycles, so the feature skill must run `light-cycle.ps1 status` itself. Not listed.
Guidance: add to file 13: in `feature`'s router, when `new` refuses with the cycle message, run `light-cycle.ps1 status -Repo <repo>`, report name/phase/branch/remaining runs, and offer the two options — the same text the light-cycle skill uses.

**M9. Environment build in `approve` has no mechanism, and the proposal is computed against the wrong commit.**
Scope: file 7 "Approval" (line 384), `approve` row (line 179), G2 (line 48).
Finding: `approve` "also builds the environment if one was proposed", but the proposal is only known from the `-SandboxEnv` report the lead ran earlier; the script is given no flag or path for it, so it would have to re-run the report. Separately, the plan's `-SandboxEnv -Repo <repo>` defaults to `-Base HEAD` = `main`, while the worker will run from `fix/<name>` (the `feature` build passes `-Base feature/<name>`); a `fix/<name>` that changes a dependency input would then hit `sandbox: environment not ready`.
Guidance: specify that `approve` re-runs the readiness report at `-Base fix/<name>` and applies only when `proposal.needsApproval` was approved (quote stored), and change the skill's pre-approval call to `-SandboxEnv -Repo <repo> -Base fix/<name>`.

**M10. Output JSON contracts for the eight subcommands are undefined, including `status`, which the lead must read.**
Scope: file 5 output bullet (line 350), `status` bullet (line 368), CUJ 4.
Finding: Only "one JSON object; `ok: true` … `{ok: false, error}`" is given. `feature.ps1` ships schemas for its payloads and a documented `status` shape that the skill prose reads by field name. Here the skill and the script are written together, but the design must still fix the field names the SKILL.md will instruct the lead to read (`status.cycles[].name/phase/branch/remaining`, `record.runId`, `merge.mergeSha`, …), or the "what remains" report cannot be written unambiguously.
Guidance: add a short field table per subcommand to file 5.

**M11. Which `-TaskId`/round id to use per step is left to the lead, and the id space is smaller than the round logic.**
Scope: Run ids (lines 226–228), caps (lines 210–219), file 11 (line 429).
Finding: `record` requires `lc-<name>-(c[12]|w|d[1-3])`; the lead must pick `c1` vs `c2` and `d1`..`d3` from the counter state, which the skill must therefore read back from `cycle.json` (via `status`?) — unstated. Also `d[1-3]` permits three diff reviews, but the caps allow 2 fix-up rounds *plus* the initial review = 3, so a test-failure round in the same cycle as a findings round cannot be recorded (`d4`).
Guidance: state that the script derives the next id from `cycle.json` counters (or accepts no id and computes it), and either widen the diff ids to `d[1-4]` (2 fix-ups can follow both a findings round and a test failure) or make the test rerun reuse the review's id space explicitly.

**M12. Routing test's phrase-extraction rule is undefined and self-defeating.**
Scope: file 12 (lines 439–441), Routing section (lines 230–232).
Finding: "fails when a quoted trigger phrase of one skill appears as a trigger of another, and when a skill's must-not-fire list lacks a sibling's main phrase" requires: a parser that separates trigger examples from must-not-fire examples inside one `description` string (both are quoted with single quotes today — `feature`'s description even contains `'let's brainstorm X'` and `'this feature is slow'`), a definition of "main phrase", and a tolerance for near-paraphrases. As specified, a compliant `light-cycle` description that quotes `'design a feature for X'` in its must-not-fire list would make the first assertion fail if the parser does not distinguish the two lists. The implementer would have to invent all of that, and the test's failure mode would be arbitrary.
Guidance: fix the authoring convention (e.g. `Triggers: "…"; Must not fire: "…"` substrings in each description) and write the parse rule and the assertion precisely; or replace the test with a fixed table of phrase → expected skill and check that each phrase appears in exactly one description.

---

### NITS

**N1. Fixture files as a directory glob.** File 11 says "Fixture summary files and review reports are under `skills/light-cycle/tests/fixtures/`" (line 436). The standard allows a glob only for generated output with unknowable names; these are hand-written. List the file names (summary JSONs per verdict/`ok:false`, one review file per verdict, and the `.xagent/runs/<id>/` layout they imply).

**N2. Test fixtures need `.xagent/runs/<taskId>/` to exist.** `record` requires it (line 355), but `New-TestRepo` produces a bare repo with one commit; the design never says the fixture helper creates those folders. One sentence in file 11 ("the test helper writes `.xagent/runs/<id>/` and the review file") would close it.

**N3. `criteria.md` path from `brainstorm`.** Lines 146 and 446 say "when `skills/light-cycle/criteria.md` exists beside it". `brainstorm`'s path conventions are relative to `<skill dir>` (`skills/brainstorm/SKILL.md:11–16`); state the concrete relative expression (`<light dir>/criteria.md` with a `<light dir>` definition) so the junction install resolves it.

**N4. `Test-FeatureName` in `WorkGuard.psm1` vs the cycle's own name rule.** Lines 313 and 175 put a feature-name matcher in the shared module while the cycle uses `^[a-z0-9][a-z0-9-]{0,23}$`. Say that the cycle does not use `Test-FeatureName` (or give the shared module two named validators), so nobody reuses the 31-character rule on a cycle name.

**N5. Guard-path prefix rule.** Line 204: "Guard paths, checked only where they exist in the repo" — state the comparison (path equals the folder or starts with `<folder>/`, case-insensitive) once and reference it from `approve`'s refusal too.

**N6. Failed runs vanish from the record.** Lines 358–360 count `ok:false` runs against the cap without recording them, so a later session cannot report why a stop happened. Store `{step, taskId, ok:false, error}` in `runs[]` (or a `failures[]`) — it is the only trace after the run logs are cleaned.

**N7. Line-count measurement.** Lines 200 and 207: say `git diff --numstat` and whether the count is added+deleted, and whether `.xagent/`/`.venv` exclusions apply.

**N8. `tests[]` "run id" without a task id.** Line 162 vs line 227 ("Sandbox test runs take no task id"). Either record the probe id/`RunName` or drop the field.

**N9. G4 lists "no conflict with `main`" as checked evidence (line 51)**, while the merge discovers conflicts by aborting (line 206). Align the wording: a pre-merge `git merge-base`/trial merge is not planned, so conflicts are a stop, not a check.

**N10. `bench.py` name extraction.** Line 459: state that the group name is `taskId` with the leading `lc-` and the trailing `-c\d|-w|-d\d` removed, and update the explanation paragraph in the same file.

---

### What would make it pass

Adding B1–B5 and B6–B7 turns this into an executable plan: one explicit commit step with argv and message, the checklist hashes stored at `record` time, a named persona/standard per review, three literal `delegate.ps1` command lines plus a diff-file handover, one written path-matching rule shared with `feature.ps1`, and 3–4 phases with per-phase test gates. The remainder (M1–M12) are mostly one added sentence or table row each and should be closed in the same pass, since each one currently forces the implementer to choose something the design already decided elsewhere.
