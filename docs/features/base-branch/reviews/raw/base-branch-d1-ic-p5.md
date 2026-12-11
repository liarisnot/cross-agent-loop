<!-- persona: inventive_catalyst | agent: cursor | model: glm-5.2-high -->
# Inventive Catalyst Goldfish — REVIEW of `docs/designs/base-branch.md`

A genuine technical contradiction exists; reporting findings below. (Not "No false compromise detected.")

---

## Finding 1 — Major

**Affected Scope:** §The `pre-push` hook (lines 266–275) and §Risks & Mitigations ("The hook blocks pushes after the skill is rolled back").

**False Compromise:** The hook is specified to **fail open**: "if `pwsh` or the script is missing, or the script exits with an error other than 'undelivered', it prints a warning and exits 0." This is presented as an unavoidable cost of portability/low-friction. But the document's own Alternative S explicitly rejects reconcile-only enforcement on the grounds that "reconcile reports a bad merge only at the next status call, possibly after the push. The hook stops the push before it leaves the machine." Fail-open recreates exactly the post-push escape hatch Alternative S was chosen to close — but only in the environments where it bites hardest: non-interactive/CI pushes and Git-for-Windows invocations where `pwsh` is not on PATH (a common default; `sh` launched by Git will not inherit a PowerShell session profile). In those contexts the warning is typically swallowed and the user is unaware the speed bump has gone to zero. The contradiction is **local pre-push enforcement (safety) versus environment-portability (low friction)**, accepted as a law rather than a resolvable trade-off.

**Proposed Resolution:** Two stacked inventive patterns:

- **Self-Service (catalog #9):** at install time, `deliver` resolves the absolute path to `pwsh` (as it already does for the skill dir) and bakes it into the hook, so the hook no longer depends on `pwsh` being on the ambient `PATH`. The hook becomes self-configuring rather than environment-dependent.
- **Beforehand Cushioning (catalog #4):** when the hook still cannot run (script missing, non-"undelivered" exit, baked path gone stale), it writes a one-line marker to `.xagent/hook-failopen-<timestamp>`. Status and reconcile surface any such marker as an active contradiction (`hook-failopen`) alongside the existing `undelivered-base`/`hooksPath` states, so the silent degrade becomes a visible, actionable state instead of a swallowed warning.

**Secondary Liabilities:** (a) the baked `pwsh` path goes stale if PowerShell is relocated or the repo is cloned onto another machine, requiring a re-`deliver` to refresh; (b) a new `.xagent/` marker file must be created, read on every status/reconcile call, and cleaned once the hook is repaired — additional state whose staleness is itself a small failure mode; (c) embedding an absolute machine path in a tracked-but-installed hook makes the installed hook non-portable across machines (acceptable: it is already per-installation, like the skill-dir placeholder).

---

## Finding 2 — Major

**Affected Scope:** §The `pre-push` hook (lines 269–270) and §Deliver step 9 ("Install the hook (below)… Otherwise it reports the hook state and goes on").

**False Compromise:** When `core.hooksPath` is set (common for users of Husky, lefthook, or a custom hooks dir) or a foreign hook is present, `deliver` "reports the hook state and goes on" — i.e., the delivery completes and the user is told, in output they may not read, that the one pre-push guard was never installed. The design treats this as benign because status also surfaces the state, but the net effect is that the *only* pre-push enforcement layer is silently absent for an entire class of real setups, and the user's mental model ("deliver installed my hook") is wrong. The contradiction is **safety (refuse/repair the unguarded state) versus non-intrusiveness (don't touch a user-managed hooks dir)**, accepted without an inventive third option.

**Proposed Resolution:** **Intermediary (catalog #8)** — when `core.hooksPath` is set, `deliver` installs the versioned hook into that resolved directory (under the `# xagent-pre-push v1` marker it already manages) instead of into `.git/hooks/`, since `core.hooksPath` *is* the active intermediary Git consults. When the directory already contains a foreign (non-marker) `pre-push`, `deliver` refuses with a named error (`hook-foreign`) rather than proceeding — converting a silent skip into a loud, reconcilable refusal, mirroring the document's own "no silent repair" non-functional requirement.

**Secondary Liabilities:** (a) writing into a third-party-managed hooks directory can clobber or race a tool-managed hook (Husky regenerates `.husky/pre-push` on install); the versioned marker mitigates but does not eliminate this; (b) the refusal adds friction for users who intentionally delegate hooks to another tool and now must either let `deliver` write into that tool's dir or accept that `deliver` will not complete — a real workflow cost, but one that should be a visible decision, not a silent one; (c) `check-push` must now also be discoverable from an arbitrary `core.hooksPath`, which couples the hook's `<skill dir>` placeholder to a directory that may be outside the repo, complicating the "fail open if script missing" path in Finding 1.

---

## Finding 3 — Nit

**Affected Scope:** §The off-checkout commit, step 3 (lines 207–209): "If `<b>` is checked out in another worktree: refuse, naming the worktree path."

**False Compromise:** The off-checkout commit unconditionally refuses when the base branch is already checked out in a second worktree. This is a real workflow — "keep the base branch always checked out in a dedicated worktree" — and the refusal means brief approval during a build is impossible via the skill path in that setup, with the only fallback being a hand commit from that worktree. The contradiction is **safety (no two writers to one ref) versus workflow flexibility (always-on base worktree)**, and it is resolved by flat refusal rather than coordination.

**Proposed Resolution:** This is a defensible refusal and I would not push a pattern here, but the document should at least name the workaround in §Failure handling (the user runs `feature.ps1 commit-file` from the base-branch worktree, where the "current checkout" clean-path at step 2 applies). As written, a reader cannot tell there is a user-recoverable path; it reads as a dead end.

**Secondary Liabilities (if a Segmentation/Extraction pattern were pursued instead):** mutating another worktree's index from the holding session breaks the per-worktree isolation Git guarantees and would require cross-worktree coordination the repo lock does not currently provide — likely worse than the refusal. Hence the Nit, not a Major.

---

### Summary of vectors checked

- **Unexamined compromises:** Findings 1 and 2 — both present fail-open/skip-on-foreign as unavoidable when a prepared-fallback or intermediary pattern would convert silent degradation into visible state.
- **Tight architectural coupling:** None blocking. The `Resolve-MergeTarget`/`Get-FeatureBase` "one resolver, no other code reads `base`" rule (lines 137–138, 405) is a clean Extraction of the base concept and is the strongest part of the design.
- **Unhandled failure potential:** Finding 1 (swallowed warning in non-interactive contexts) and Finding 2 (silent skip on `core.hooksPath`) — both convert active protection into passive logging, which is exactly the vector the persona flags.

The 18-site table, the `startSha`/first-parent-chain delivery detection, and the `commit-file` retry-on-moved-ref design were checked and contain no false compromise: each accepted cost (plumbing rejected for worktree in Alt L; reconcile-after-push rejected for the hook in Alt S) is explicitly reasoned, with the exception that Alt S's own rationale is undercut by the fail-open behavior called out in Finding 1.
