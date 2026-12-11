<!-- persona: design_critic | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

Extends feature, brainstorm, and light-cycle to support long-lived local base branches other than main: recording base in feature.json, committing approved briefs off-checkout via temporary worktrees, base-scoped status and doc adoption, a tested deliver command with Xagent-Delivery trailers, and undelivered-merge detection via reconcile and a pre-push hook.

## Verdict: not-ready

### [Blocker] docs/designs/base-branch.md lines 253-271, 52 (G8), 89-93 (CUJ 4)

Get-UndeliveredBaseCommits guarantees false positives on every undelivered base branch, breaking reconcile and blocking all pushes to main via pre-push. Step 2 computes chain := git rev-list --first-parent <b> ^<covered> (all of it when nothing is covered), and Step 3 returns chain commits that are ancestors of main (or <new>). Because <b> was branched from main at commit M, M and all its ancestors are in <b>'s first-parent chain AND are ancestors of main. Before the first delivery (covered is empty), every base branch is immediately flagged as undelivered-base at M. Additionally, Step 3's claim that 'One git merge-base --is-ancestor on the newest such commit is enough' is circular (finding that commit is the query, and git merge-base <b> main still returns M before any merge).

**Recommendation:** Define an explicit lower bound for <b>'s own commits (e.g., the earliest commit on <b>'s first-parent chain that introduced a record naming <b>, or a recorded fork SHA) and exclude its parent (^<lower-bound> or ^<covered>). Replace Step 3's circular wording with the exact git query (git merge-base <b> <target> tested against the lower bound).

### [Major] docs/designs/base-branch.md lines 89-93, 216-225, 435-442; skills/feature/scripts/feature.ps1 lines 3422-3425; skills/feature/SKILL.md line 64

CUJ 4 states that after a hand merge of a base branch into main, reconcile and status report the same undelivered-base contradiction even after pushing with --no-verify. However, feature.ps1 reconcile currently requires a selected feature (Resolve-FeatureName throws when no feature is in progress) and skills/feature/SKILL.md skips reconcile when selected is null; in CUJ 4 no feature is selected. Meanwhile, status (lines 218-225) and status.schema.json (line 442) define no contradictions or undelivered field.

**Recommendation:** Specify repo-wide reconcile execution when no feature is selected, and add an explicit undeliveredBases/contradictions field to status output and status.schema.json so CUJ 4 and G8 are reachable without an active feature.

### [Major] docs/designs/base-branch.md lines 237-252, 437; skills/delegate/scripts/delegate.ps1 lines 739-751; skills/feature/scripts/WorkGuard.psm1 lines 564-598

deliver has three correctness/concurrency gaps: (1) Step 7 verifies rev-parse <b> == <sha> but never verifies rev-parse main is unchanged; holding work.lock for up to 3600s blocks brainstorm commit-file without preventing external git pull/commit on main, allowing Step 8 to merge <sha> onto a moved main (untested merged tree, violating Alternative N). (2) If <b> is already an ancestor of main (e.g., <b> == main), Step 3 passes, Step 5 runs the full suite, and Step 8 (git merge --no-ff <sha>) exits 0 with 'Already up to date' without creating a merge commit or Xagent-Delivery trailer, falsely returning delivered: true. (3) Steps 5-6 do not handle delegate.ps1 -SandboxRun returning status 'environment-missing' (exitCode is null, which coerces to 0 in PowerShell if unchecked), status 'timeout', or non-slot sandbox errors.

**Recommendation:** Check ahead > 0 before running tests; record both baseSha and mainSha, release work.lock during the isolated test run, and re-verify HEAD == main, clean tree, baseSha, and mainSha before Step 8; explicitly handle environment-missing (forwarding proposal for -SandboxEnv -Apply), timeout, and sandbox errors as verify and light-cycle test do.

### [Major] docs/designs/base-branch.md lines 227-235, 132, 441; skills/brainstorm/SKILL.md line 32; skills/feature/schemas/feature.schema.json

Get-DocClaims -Base <b> scans <b>'s entire docs/designs/*.md and docs/briefs/*.md tree and marks a brief claimed only if it has a Base: line. Every pre-existing brief on main (including docs/briefs/base-branch.md, since brainstorm currently writes only Name: and Status:) lacks Base:, and pre-skill designs on main lack feature.json, so all pre-existing main docs will appear as unadopted rows on every base branch. Additionally, line 233 references feature.json's 'source' field, which does not exist in feature.schema.json and is never added by the design (lines 132, 441).

**Recommendation:** Treat pre-existing briefs without Base: that exist on main as main-scoped (not unadopted on <b>) and exclude pre-existing unclaimed main docs; either add optional source to feature.schema.json and feature.ps1 new or remove feature.json source from the claim rule.

### [Major] docs/designs/base-branch.md lines 195, 225, 401

Internal contradiction and Windows subprocess scaling bottleneck: line 401 (NFR) mandates one git cat-file --batch process for status speed (<2s for 30 records), whereas line 225 defers it ('not before' a test misses the budget). Line 195 specifies Get-RecordedBaseBranches using git ls-tree and git show across main, every feature/* tip, and every local non-feature/non-fix branch. With 5 local branches (including unrelated scratch branches) and 30 records, that spawns ~150+ git show processes (~5-9s on Windows) on every status, new, light-cycle start, reconcile, and pre-push. Get-FeatureList also re-reads docs/features/ across main and recorded bases without specifying deduplication precedence.

**Recommendation:** Resolve the contradiction by designing the single git cat-file --batch helper in WorkGuard.psm1 upfront and sharing its parsed results across Get-RecordedBaseBranches, Get-FeatureList, and Get-DocClaims. Define deduplication precedence in Get-FeatureList (feature/* > recorded base > main).

### [Major] docs/designs/base-branch.md lines 166-168, 220; skills/feature/scripts/WorkGuard.psm1 lines 51-63

Line 166 defines shippedToMain as 'feature branch is an ancestor of main', while line 168 supports features whose feature/<name> branch was deleted after finish. When feature/<name> does not exist, Test-MergeBaseIsAncestor throws (exit 128 on unknown ref), and even if guarded to return false, a branch-deleted feature delivered to main would permanently report shippedToMain: false.

**Recommendation:** When feature/<name> is absent locally, compute shippedToMain from whether docs/features/<name>/feature.json (with signed-off) exists in main's tree or whether feature.gates.'signed-off'.sha is an ancestor of main.

### [Major] docs/designs/base-branch.md lines 87, 235, 432-439; skills/feature/scripts/feature.ps1 lines 1108-1124

Line 235 states 'feature.ps1 commit-records moves the named ones to docs/features/<name>/reviews/adopted/ on the feature branch'. In feature.ps1, Invoke-CommitRecords does not move files and only stages/commits docs/features/<name>. Moving files from outside docs/features/<name>/ leaves source deletions unstaged in the working tree (breaking clean-tree checks), and the Detailed Implementation Plan lists no changes to commit-records.

**Recommendation:** Add an explicit -AdoptReview <path[]> parameter to commit-records (or a dedicated subcommand) that validates source paths, runs git mv into docs/features/<name>/reviews/adopted/, and commits both deletions and additions atomically; list it in the Detailed Implementation Plan.

### [Major] docs/designs/base-branch.md lines 263-271, 437, 440

pre-push hook and check-push have three failure modes: (1) On a first push to a remote without main (including CUJ 4's fresh bare remote), Git passes <remote sha> as 40 zeros, causing git rev-list 0000...0000..<local sha> to error so the fail-open hook silently allows undelivered pushes. (2) Get-UndeliveredBaseCommits Step 1 reads delivery trailers from local main rather than <local sha>, checking the wrong ref on git push origin <base>:main. (3) On Windows, pwsh.exe is typically under 'C:\Program Files\PowerShell\7\pwsh.exe' (spaces/backslashes), breaking unquoted POSIX sh execution, and baking a static <repo> path breaks pushes from linked worktrees sharing .git/hooks/.

**Recommendation:** Handle the all-zeros <remote sha> in check-push; evaluate delivery trailers and ancestry against <local sha>; quote POSIX-formatted paths in the sh hook; and resolve <repo> at runtime via git rev-parse --show-toplevel.

### [Nit] docs/designs/base-branch.md lines 46, 117, 189-191, 443; skills/light-cycle/scripts/light-cycle.ps1 line 307

The design states light-cycle.ps1 has 'three main literals' (~272, ~308, ~1284), missing line 307 ($mainSha = rev-parse main). Leaving baseSha as main's SHA causes light-cycle merge check 5 (${baseSha}...fix/$Name) to diff the entire base branch against main and fail diff-size/envelope checks.

**Recommendation:** Update Site 15 and the literal count to include rev-parse <target> for baseSha.

### [Nit] docs/designs/base-branch.md lines 136-150

Resolve-BaseBranch omits three edge cases: detached HEAD in Step 4, deterministic precedence when docs/briefs/<name>.md exists on multiple candidate branches (e.g., both auto-reviewer and main after delivery), and local-branch validation on Step 2's Base: value.

**Recommendation:** Guard detached HEAD, define deterministic lookup/conflict behavior for Step 2, and apply Step 1's branch validation to Step 2.

### [Nit] docs/designs/base-branch.md lines 204-214, 454

Placing temporary commit worktrees at <repo>/.xagent/tmp/commit-<guid> nests a full repo checkout inside the active working tree (triggering watchers and risking Windows MAX_PATH) unlike delegate.ps1's sibling <repoParent>/<repoName>.xagent/ root. Also commit-file lacks repo-relative path validation on -Path, and brainstorm lacks an off-checkout collision check (git cat-file -e <b>:docs/briefs/<name>.md) before overwriting an existing brief.

**Recommendation:** Use the sibling <repoParent>/<repoName>.xagent/ root (or $env:TEMP), validate -Path against traversal/.git, and check for existing brief collisions on <b> in brainstorm Step 4.

### [Nit] docs/designs/base-branch.md line 182; skills/feature/scripts/feature.ps1 lines 921-924

In Invoke-StageFeature, abandoning commits stage=abandoned before running git switch. If the feature's base branch is checked out in another worktree, git switch <base> throws and returns ok: false even though the abandon commit succeeded.

**Recommendation:** Check whether <base> is checked out in another worktree before switching (fall back to main or emit a warning while returning ok: true).

