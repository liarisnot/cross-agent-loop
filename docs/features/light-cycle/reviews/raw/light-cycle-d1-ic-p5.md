<!-- persona: inventive_catalyst | agent: cursor | model: glm-5.2-high -->
Let me verify some claims against the referenced context files.# Inventive Catalyst Goldfish — Review Report

**Target:** `docs/designs/light-cycle.md` (lines 1–486)
**Mode:** REVIEW
**Standard:** Feature Specification Standard

I read the full document and cross-checked claims against `Roles.psm1` (`Get-RoleFamily`), `docs/HANDOFF.md` (the waterfall-shape open question, `sandbox-env`, delegate-internals coupling), and the shared context files. Findings below are advisory, ordered by severity.

---

## Major 1 — Lead-brokered evidence vs. evidence-checked merge (Inversion not applied)

**Affected Scope:** Decisions → D4; Goals → G4, G5; "Non-Functional Requirements → Trust"; the `record` command table row.

**False Compromise:** The design's stated invariant (G4: "the merge checks evidence, not memory") is contradicted by D4's brokering model. The lead runs `delegate.ps1` for the checklist review, the worker, and the diff review, then hand-copies each summary JSON to a file and passes it to `record -SummaryFile`. The script validates each *recorded* run against `.xagent/runs/<id>/`, but it cannot know the lead *chose* which runs to record. The cap rule "counts failed summaries as runs against the cap without recording them as steps" only counts failures the lead bothers to record; a lead that runs five checklist reviews and records only the clean one presents a cycle that looks like one round. The "Trust" NFR concedes this ("guards against the lead forgetting or drifting, not against a lead that fakes a summary file"), but the framing still markets the merge as "evidence, not memory" — when the *selection* of evidence is lead-mediated.

This is also internally inconsistent: `test` runs `delegate.ps1 -SandboxRun` *directly* from the script (D4: "Tests are not handed over"), but `worker` and both reviews are brokered. Two orchestration models coexist for the same kind of operation.

**Proposed Resolution (Inversion + Blessing in Disguise):** Make the filesystem the authoritative ledger, not the lead's `record` calls. `delegate.ps1` already writes every run to `.xagent/runs/<id>/` and to `runs.jsonl`; the `status` command already enumerates `.xagent/runs/lc-<name>-*` folders. Have `record` (and the merge's cap check) derive round and run counters by scanning `lc-<name>-*` run folders and their `stdout.json`/verdicts directly, treating the lead-supplied `SummaryFile` as a convenience pointer, not as the source of truth. This eliminates the asymmetry with `test` and makes "the lead skipped a bad run" a detectable anomaly (a run folder with no corresponding `cycle.json` entry) rather than invisible. Going further, `light-cycle.ps1` could itself invoke `delegate.ps1` for the worker and review runs (the lead only writes the task file), closing the gap entirely — the Inversion pattern applied fully.

**Secondary Liabilities:** Scanning run folders must handle orphaned folders from killed sessions (a liveness/ownership test, reusing the pid-and-start-time logic from `Enter-FeatureLock`); the script becomes responsible for the delegate invocation contract (task file path, `-Profile`, `-TaskId`, `-TimeoutSec`, `-Resume`), coupling `light-cycle.ps1` to `delegate.ps1`'s parameter surface (already a documented risk in `docs/HANDOFF.md` "feature depends on delegate's internals"); harder stack-trace debuggability when the script, not the lead, owns the run lifecycle.

---

## Major 2 — Compliance is lead-only, contradicting the rationale that rejected self-review

**Affected Scope:** "Detailed Implementation Plan → 10. `diff-review.md`" ("Compliance is out of scope, because the lead checks it"); "Phases → compliance"; CUJ 1's "the lead checks that every checklist item was done and nothing else."

**False Compromise:** Alternative E is rejected with: "The lead wrote the checklist, so a mistake baked into it passes the lead's diff review too." That is the exact argument that should also apply to the compliance step: the lead who wrote the checklist is the same agent who certifies "every checklist item was done and nothing else." The cross-family guarantee covers the checklist review (plan) and the diff review (artifact), but the *bridge* between them — did the diff actually fulfill the items, and did it sneak in anything not named — is the one judgment the lead is least able to make about its own plan. The mechanical pieces (file list, 600/200-line caps, guard paths) are script-enforced, but the item-to-diff semantic mapping is left to the author of the items.

**Proposed Resolution (Extraction / Intermediary):** Either (a) make compliance a third goldfish lens: a `-Profile review` run whose task file is the approved checklist as a fixed contract plus the diff, with the rubric "for each checklist item, state done/missing/extra," ending in the same `VERDICT:` line the other reviews use — recorded through `record -Step compliance` and checked by the merge like the diff review; or (b) have the diff review template *absorb* compliance by giving the goldfish both the checklist-as-contract and the diff and asking it for both contract-drift findings and an item-by-item done/missing/extra table, so the cross-family reviewer owns the bridge too. Option (b) avoids a new run and a new cap row.

**Secondary Liabilities:** A third review adds one run to the happy path (cost: roughly +0.1–0.2M tokens, +1–2 min, and one more hit against the 10-run cap) and a fourth `VERDICT:` parsing surface; folding compliance into the diff review (option b) makes that task file longer and raises the chance a tired goldfish under-checks one of the two rubrics; either way the goldfish lacks the lead's intent context for ambiguous items, so a clearly-written checklist becomes more important (a hidden dependency on checklist quality).

---

## Major 3 — Resume depends on undocumented `delegate.ps1` internals, deepening a known coupling

**Affected Scope:** "Run ids" paragraph ("Fix-up rounds rerun the worker under the same id with `-Resume <sessionId>`, because `delegate.ps1` reuses a task id's worktree and branch (`xagent/lc-<name>-w`) and a resumed session needs them"); "Detailed Implementation Plan → 5. `light-cycle.ps1`."

**False Compromise:** The design treats `delegate.ps1`'s reuse of a task id's worktree and branch as a stable contract, but `docs/HANDOFF.md` ("feature depends on delegate's internals") explicitly flags that `feature`'s reads of delegate's undocumented layout (worktree path, `base.sha`, `xagent/<id>` branches, `session_id`) are fragile and proposes `-Status <taskId>` as the fix. `light-cycle` adds a *new* dependency on the same undocumented internals — the resume path *requires* that the worktree and `xagent/lc-<name>-w` branch persist across runs and that `-Resume` keys off them — without citing the open item or proposing the same mitigation. A rename or layout change in `delegate.ps1` would silently break fix-up rounds (the worker resume would land in a fresh worktree, the `record` check "worker commit is a descendant of `fix/<name>`" would fail, and the cycle would stop with a confusing error). The trade-off "we get free resume by piggy-backing on delegate's worktree reuse" is accepted without naming that it is exactly the coupling the HANDOFF wants to retire.

**Proposed Resolution (Intermediary):** Route resume through a documented `delegate.ps1` surface rather than an assumed layout. Either (a) add a narrow `-Resume <taskId>` contract to `delegate.ps1`'s documented behavior (worktree and branch keyed by task id are guaranteed stable), and cite it as a dependency in the design; or (b) have `light-cycle.ps1` not assume the branch name and instead query `delegate.ps1 -Status <taskId>` (the very interface HANDOFF proposes) for the worktree and current head, recording those into `cycle.json` so resume does not depend on a naming convention. Option (b) makes light-cycle the first consumer that forces the proposed abstraction into existence.

**Secondary Liabilities:** Adding or adopting a `-Status` interface is its own small feature (scope creep on this design, or a prerequisite feature); an extra process hop per resume if status is queried as a subprocess; the documented contract becomes a constraint on future delegate refactors (less freedom, more stability, which is the point but is a cost).

---

## Nit 1 — "One planned touchpoint" is silently breached by sandbox-env build failure after approval

**Affected Scope:** Goals → G2 ("In a cycle with no problems the user is asked exactly once"); "Detailed Implementation Plan → 7. SKILL.md → Approval" ("On a clear yes, run `approve`; it also builds the environment if one was proposed"); "Decisions" (`sandbox:` errors stop).

**False Compromise:** G2 is presented as a hard invariant ("Everything after approval, including the merge, runs without asking"), but the approval step triggers a sandbox-env build *after* the user says yes. The sandbox-env feature (`docs/HANDOFF.md`) fails with `sandbox: environment not ready`, and the design's own failure rules say `sandbox:` errors stop and ask. So a clean "yes" can yield a second question minutes later when the env build fails. The compromise "the env is built atomically inside approval" is only true on the happy path; on failure it splits the touchpoint in two without the design acknowledging the gap.

**Proposed Resolution (Preliminary Action):** Build the environment during the *pre-approval* read-only `SandboxEnv` pass that already runs (the design runs `delegate.ps1 -SandboxEnv` read-only first to show the proposal). Apply it then, so the user approves with an already-built environment; `approve` only records the hashes and moves to `executing`. If a rebuild is ever needed, it happens before the question, not after.

**Secondary Liabilities:** Building before approval costs time on cycles that the user might reject (wasted build minutes, env disk space until the next sweep); a build that later goes stale (a dependency changed between approval and worker start) needs a re-check or rebuild, re-introducing a stop point — so this moves the failure earlier but does not eliminate it; initialization delay before the user sees the proposal.

---

## Nit 2 — "Really-a-feature" safety rests on goldfish judgment for 3 of 4 criteria

**Affected Scope:** "Detailed Implementation Plan → 8. `criteria.md`"; "The guarded merge" check 9 ("the mechanical part of the criteria"); Goals → G8.

**False Compromise:** Of the four really-a-feature criteria, only two are script-checkable (size > 600 lines, guard-path touch). The other three — public interface or stored format change, more than one worker-sized task, unresolved design trade-off — are judgment calls by the checklist-review goldfish, surfaced only via a `VERDICT: feature` line. The design presents the merge's "no `VERDICT: feature` was recorded" check as if it code-enforces the criteria, but it only enforces that the goldfish *said so*. The mechanical cap and the guard-path check are the real fences; the soft three depend on a single read-only lens catching the call. This is a reasonable split, but the document frames G8 ("one size rule, two users ... its mechanical items are also script refusals") as if the rule is mostly mechanical, when it is mostly judgment.

**Proposed Resolution (Segmentation):** Split the criteria into a code-enforced layer and a judgment layer explicitly in `criteria.md`, and have the checklist-review template require the goldfish to *name* the criterion and quote the offending line (e.g., "format change: <file>:<field>"), so a `VERDICT: feature` without a named criterion is treated as `findings` (malformed, per D5's spirit). This makes the judgment auditable rather than a single token. Optionally, for the "public interface or stored format changes" criterion, add a heuristic pre-check: if any `primary` file is in a configured "public surface" list (e.g., `models.json`, exported module members), the script flags it for the goldfish rather than relying on the goldfish to notice.

**Secondary Liabilities:** A "public surface" list is another config to maintain and can go stale (false negatives when a public file is added without updating the list); requiring the goldfish to name the criterion adds task-file complexity and may cause it to over-report ("feature" verdicts on edge cases that are really findings), increasing stops; the judgment layer remains judgment no matter how it is surfaced.

---

## Summary

Genuine contradictions exist; this is not a "No false compromise detected" document. The foundational architecture accepts three trade-offs as if they were laws when established patterns could dissolve them:

- **Major 1** — the merge trusts recorded evidence, but the lead controls what gets recorded; the filesystem already holds the full ledger (`status` proves it), so the counter and cap checks can read runs directly instead of trusting the broker. Inversion pattern.
- **Major 2** — the cross-family guarantee covers plan and artifact but not the *bridge* between them, which is left to the author of the plan — the same self-review Alternative E rejects. Extraction / Intermediary pattern.
- **Major 3** — resume rides on undocumented `delegate.ps1` internals that the HANDOFF already wants to retire; the design should either cite a stabilized contract or adopt the proposed `-Status` interface. Intermediary pattern.

The two Nits (post-approval env build splitting the "one touchpoint"; soft-criteria framing) are wording/honesty gaps, not architectural flaws, and are safely deferred.

Each recommended pattern carries the stated secondary liabilities; none is free, and the design should pick the ones worth their cost rather than leaving the contradictions implicit.
