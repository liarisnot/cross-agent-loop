<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a design review. I'll read the target document and the cited context so the findings stay grounded in the repo.The design is in place. Next I’ll check the functions and patterns it says it will reuse, and whether a simpler path already exists.Context is sufficient, and the root problem is the right one. A small change today either skips any recorded review (`delegate`) or pays for a full `feature` run. `docs/HANDOFF.md` names a light path as the answer to that waterfall cost, and upstream `egm-lite` cannot be routed as it stands (optional review, slash commands, a Claude goldfish, no sandbox, no guarded merge). A third skill, `Get-RoleFamily` instead of a new `models.json` field, the checkout staying on `main`, tests only through `delegate.ps1 -SandboxRun`, and `Test-Json` schemas in the same way `feature.ps1` already validates its JSON are the simple shape. The findings below are the parts that add a second mechanism beside one this repo already has, or that make the merge check disagree with itself.

## Findings

### 1. The merge reads a verdict line that `delegate.ps1` does not leave in the review file

**Severity:** Blocker

**Affected scope:** D5; `record` in the Detailed Implementation Plan; templates in files 9 and 10; "one lens" in Components and Routing

**Simplicity rationale:** G3 and G4 depend on a machine-readable review result. This repo already has one. `-Profile review` refuses to run without `-Persona` (`delegate.ps1` around the persona check). The script prepends that persona and, unless the persona is absent from `personas/standards.json`, that persona's standard. For Cursor it then writes `.review.md`. When the model returns JSON with `findings`, the file is rewritten as markdown whose verdict is `## Verdict: ready|ready-with-fixes|not-ready` from `review.schema.json`, placed above the findings, not on the last line. A parser that accepts only a final `VERDICT: clean|findings|feature` will treat that file as malformed and therefore as `findings`, so a clean review can never satisfy `merge`.

The lens is also the model selector, and this design never names it. `lenses` in `models.json` sends `comprehension` to `preflight`, whose only candidate is `composer-2.5`, the same family as profile `code`. A diff review on that lens fails the family check on every run. `zoom_out` and `structural` go to `judge-a` (`grok-4.7-medium`, then `glm-5.2-high`). `design_critic` goes to `judge-c` (`gemini-4-neon-medium` on `agy`, then GLM). Both stay off the worker's family.

Name one of those existing lenses for the checklist and one for the diff. Read the verdict `delegate.ps1` already writes. Map `ready` to clean and `ready-with-fixes` to findings. The really-a-feature stop can be a finding the script recognizes, or `not-ready` plus the criterion name. That removes the new last-line protocol and the copied 2B/4B rubric, which would otherwise sit under a second standard the runner injects on its own.

### 2. The diff review is recorded against `main`, then `merge` requires it to have seen the fix tip

**Severity:** Blocker

**Affected scope:** Cycle files (`baseSha`); `record` in the Phases table and in file 5; guarded merge check 3

**Simplicity rationale:** G4's whole point is that the diff review and the tests saw the commit that is about to merge. Check 3 says the last diff review saw the current `fix/<name>` head. The `record` steps say a review's commit is `baseSha`, and `baseSha` is `main` at start. After the worker commits, those two rules cannot both hold, so a cycle that did the right review still cannot merge.

`delegate.ps1`'s summary already includes `baseSha`, the commit the review worktree was created from. A diff review's `-Base` should be the tip of `xagent/lc-<name>-w` (review runs are read-only and do not take that branch). `record -Step diff-review` should store that commit. Checklist review can keep the cycle's `baseSha`, because it reviews the checklist, not a code commit. `merge` then compares one field with the fix tip.

### 3. `WorkGuard.psm1` cannot take those functions "unchanged"

**Severity:** Major

**Affected scope:** D1; file 1 (`WorkGuard.psm1`); file 2 (`feature.ps1`)

**Simplicity rationale:** A small shared module is the right rejection of "grow `feature.ps1` by 400 lines" and of shelling out to `feature.ps1 status`. The move list is larger than the shared need, and it does not compile as specified. `Get-InProgressFeatures` calls `Get-FeatureList`, which calls `Get-FeatureJsonFromRef` and `Get-FeatureBranchNames`, which call `Invoke-GitRepo`. That helper is a private function in `feature.ps1`. A module cannot see it. Moving the listed functions unchanged leaves them calling a command that exists only in the script.

Share only what both skills need: the in-progress check, `Get-OpenCycles`, the repo lock, and a thin `Invoke-MergeNoFfOrAbort` (the git merge, the conflict list, and `merge --abort`). Move `Invoke-GitRepo` with them and export it, so `feature.ps1` call sites stay as they are. Leave `Get-FeatureList`'s "done features on `main`" walk in `feature.ps1` unless the in-progress check truly cannot be separated from it. `Invoke-MergeFeature` merges a task branch into `feature/<name>` and then updates task state. `Invoke-FinishFeature` switches to `main`, and on conflict clears `signed-off` and commits. Those follow-ups stay in `feature.ps1`, which the design already says. The shared function should stay the merge itself.

### 4. `compliance -Result ok` is the lead's memory, recorded as evidence

**Severity:** Major

**Affected scope:** G4; `compliance` in the Phases table; guarded merge check 5; `cycle.json` `compliance`

**Simplicity rationale:** The script already checks the thing a script can check: every changed path is in `primary` or the envelope, the approved hashes still match, and the diff review and the tests name this commit. Whether each checklist sentence was done is the lead reading the diff. A command that stores `ok` or `missing`, with merge refusing unless the bit is `ok`, adds a phase and a schema field that any lead can set without attaching the check. That is the prose-only guard this design rejects in Alternative F, on one step.

Keep the item-by-item read in `SKILL.md`, before `merge`. Drop the `compliance` subcommand. The file-list check is the recorded "nothing else" rule.

### 5. `envelope.fixtures` is a second path language, and the guard is wider than the gate

**Severity:** Major

**Affected scope:** D6 and D7; Cycle files (`files.json`); guarded merge checks 6 and 8; file 8 (`criteria.md`)

**Simplicity rationale:** D7 already says where an unnamed test may live: the same folder as a primary file, or that folder's `test`, `tests`, or `fixtures` child. A fixture anywhere else can be a primary path, which the user approves. `envelope.fixtures` as a list of globs opens that back up and needs a matcher. `feature.ps1` already has one, `Convert-ScopeGlobToRegex` and `Test-PathInScope`, used by verify's scope check. The envelope does not need it if the glob list goes away.

The guard has the same extra width. The code that decides whether a merge is legal is `light-cycle.ps1`, `WorkGuard.psm1`, `feature.ps1`, `delegate.ps1`, and `models.json`. Guarding all of `skills/light-cycle/`, `skills/feature/scripts/`, and `skills/delegate/scripts/` means a wording fix in `SKILL.md` or a template cannot take the light path. In this repo that is most of the small work. The goldfish and the one approval already see prose edits. Point the guard at those five files.

### 6. The repo lock copies `Enter-FeatureLock` instead of taking a path

**Severity:** Nit

**Affected scope:** file 1, `Enter-WorkLock`; Collisions (G6)

**Simplicity rationale:** `Enter-FeatureLock` in `feature.ps1` already does the pid-and-start-time check, on `.xagent/features/<name>/.lock`. Give that function a lock path and an error string. Use it for `.xagent/work.lock`. Take the repo lock outside the feature lock in `new` and `finish`, so the two locks cannot wait on each other.

### 7. The size rule and the run cap are each stated twice, slightly apart

**Severity:** Nit

**Affected scope:** Caps table; file 8 (`criteria.md`); G5; file 7 (approval builds the sandbox environment)

**Simplicity rationale:** D2 dropped a `family` field so `Get-RoleFamily` would stay the only copy. The "about 600 lines" criterion in `criteria.md` and the constant `600` in the script are a second pair. The script constant should be the one the reviewer is shown, so the goldfish and `merge` cannot drift.

The cap of 10 counts retries, and the skill also requires a retry on failure. A clean worst case is two checklist reviews, three worker runs, three diff reviews, and the tests that follow them. One ordinary retry then hits the cap and stops a cycle that is still inside its round limits. Count a retry inside the round, or set the run cap above that path.

`approve` should only store the hashes and the user's words. `delegate.ps1 -SandboxRun` already returns `status: environment-missing` and a proposal when the sandbox environment is not built, and a worker launch already fails with the environment not ready. Show the existing `-SandboxEnv` proposal with the checklist. If the user says yes, the lead runs `-SandboxEnv -Apply` before the worker, and a failed build stays in `awaiting-approval`.
