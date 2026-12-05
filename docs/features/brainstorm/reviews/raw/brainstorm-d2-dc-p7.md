<!-- persona: design_critic | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

Adds a standalone `brainstorm` skill wrapping vendored `egm-brainstorm`, running non-Claude goldfish lenses via a new `delegate.ps1 -Mode brainstorm` path (with a single-field `brainstorm.schema.json` for `agy`), saving approved briefs to `docs/briefs/<name>.md` on `main` (or `.xagent/brainstorm/<name>/` off `main`), and wiring `feature`'s design stage to ingest those briefs as `egm-draft`'s Context File.

## Verdict: ready-with-fixes

### [Major] docs/designs/brainstorm.md (lines 173, 180, 272, 283; `agy` concurrency and fallback handling)

Lines 272 and 283 claim that `agy` runs queue on the machine-wide `xagent.agy` lock, so a round with two `agy` lenses takes one extra wave and contention with another session just causes a slow round. In `skills/delegate/scripts/delegate.ps1` (lines 919-934) and `docs/designs/model-roles.md` (D3, V4), `Wait-DelegateAgyMutex` waits only 30 seconds whenever the role has a later candidate, then skips `agy` with `reason: "agy: busy"` and falls back to the next candidate. Both `agy`-first lenses (`design_critic` and `codebase_details`) map to `judge-c` in `skills/delegate/models.json`, which has `cursor/glm-5.2-high` as candidate 2. Launching both in the same 2-slot wave (or running while another session holds `xagent.agy` for >30s) will not queue: the second lens silently falls back to `cursor/glm-5.2-high`, spending Cursor's Other-Models pool and duplicating the GLM model family already used by `inventive_catalyst` (`judge-b`). Additionally, unlike `stages/design-review.md` (line 72), `## Lens Runs` (line 180) has no `fallbacks` column and does not require notifying the user when a Gemini lens falls back.

**Recommendation:** Schedule at most one `agy`-first lens per wave (never launching `design_critic` and `codebase_details` concurrently), update NFRs and Risks to describe the actual 30-second fallback behavior instead of queueing, and record fallback reasons in `## Lens Runs` while notifying the user whenever a lens meant for Gemini runs on a fallback.

### [Major] docs/designs/brainstorm.md (lines 197-198, 273; `feature` brief handoff and Privacy NFR)

In "Changes to `feature`" (lines 197-198), `stages/design.md` scans `.xagent/brainstorm/` to propose a feature name and, after `new`, falls back to `.xagent/brainstorm/<name>/concepts_brief.md` and commits it to `docs/briefs/<name>.md` on the feature branch. Neither step checks that the brief has `Status: Approved`. An unapproved or mid-flight draft (`Status: Draft`) left in `.xagent/brainstorm/<name>/` will be silently adopted and committed to the public repository, violating the Privacy NFR (line 273: "Only the approved brief is committed, so the user reads what goes into the repo before it does"). Furthermore, if a brief was previously committed to `docs/briefs/<name>.md` on `main` and later re-brainstormed and approved off-`main` (remaining in `.xagent/brainstorm/<name>/concepts_brief.md`), line 197's lookup order checks `docs/briefs/<name>.md` first and silently uses the stale version.

**Recommendation:** Require `stages/design.md` to check `Status: Approved` before auto-adopting or committing `.xagent/brainstorm/<name>/concepts_brief.md` (if `Status: Draft`, prompt the user to approve/finish it or ignore it). Also define the precedence or user prompt when both `docs/briefs/<name>.md` and an approved local `.xagent/brainstorm/<name>/concepts_brief.md` exist.

### [Major] docs/designs/brainstorm.md (lines 46, 141, 153, 191, 277-286; worktree base and repo preconditions)

G1 (line 46) states the skill works standalone "in any repo" with no clean-tree gate, while line 141 keeps `delegate.ps1`'s detached worktree at `-Base HEAD` and line 153 places user-named repo files in `GoldfishContext`. Two failure modes are unaddressed: (1) if the user has uncommitted edits or untracked files and names them during brainstorming, lenses silently read stale `HEAD` versions or fail to find the untracked files; (2) in a freshly initialized git repo with no commits (unborn `HEAD`), `git worktree add --detach` fails immediately. Similarly, Finalize (line 191) hard-codes `main`, so in repos whose default branch is `master` or another name, approved briefs are never committed.

**Recommendation:** Document the `HEAD`-snapshot behavior in Risks and Mitigations, instruct the lead to pass uncommitted or untracked files named by the user via `-TargetFile` (or warn that lenses inspect `HEAD`), and explicitly state the precondition that the repo has at least one commit (and how non-`main` default branches are handled).

### [Major] docs/designs/brainstorm.md (line 171; lens worktree cleanup)

Line 171 only instructs the lead to run `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>` "After copying each `reviewFile`." When a lens exhausts retries and `-From 2` and is recorded in `r<k>/<persona>.not-run.md` (with no `reviewFile` to copy), cleanup is never run, leaking detached worktrees (`bs-<name>-r<k>-<code>-agy` / `-cursor`) in `<repo>.xagent/` and `git worktree list`.

**Recommendation:** Require `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <id>` after recording a `.not-run.md` failure as well as after copying a `reviewFile`.

### [Nit] docs/designs/brainstorm.md (lines 132, 135; `delegate.ps1 -Mode brainstorm` parameter validation)

Line 132 fails fast with a JSON error when `-Mode brainstorm` is paired with a non-review `-Profile`, but line 135 silently ignores an explicit `-Standard` parameter ("No Target Standard, even when `-Standard` is passed or `standards.json` names one"). Silently dropping an explicit CLI flag hides caller mistakes.

**Recommendation:** Skip the `standards.json` default lookup silently in brainstorm mode, but fail fast with a JSON error if the caller explicitly passes `-Standard` with `-Mode brainstorm`.

### [Nit] docs/designs/brainstorm.md (lines 149-155; concept file format)

Line 149 writes the lead's resume metadata (`Lenses: zo, dc, ic, cm`) into `r<k>/concept.md`, which is the exact `-TaskFile` handed to each stateless goldfish lens. This leaks internal orchestration codes into the prompt evaluated by the lenses.

**Recommendation:** Store the intended lens list in a separate metadata file (e.g., `r<k>/lenses.txt`) so `concept.md` contains only the concept content meant for the lenses.

### [Nit] docs/designs/brainstorm.md (lines 42, 203, 219, 292; skill packaging and Alternative A rationale)

Lines 42 and 219 justify a separate skill (and reject Alternative A) partly so "each user can pick the parts they want," yet line 203 concedes `brainstorm` cannot be installed without both `delegate` and `feature` (for `skills/feature/egm/`), and line 292 proposes bundling all three into one plugin.

**Recommendation:** Align the rationale in The Problem and Alternative A with what the architecture actually achieves (decoupling brainstorming from `feature` branches, `feature.ps1` state, and the single-active-feature lock) rather than independent installation.

### [Nit] docs/designs/brainstorm.md (lines 141, 271; cost observability in `runs.jsonl`)

Line 141 leaves `delegate.ps1` logging unchanged (`profile: "review"`, no `mode` field, no `feature`), so `runs.jsonl` and `benchmarks/bench.py usage` lump brainstorm runs into `(no feature: delegate used directly)` alongside design-review and ad-hoc runs, preventing separate cost tracking for brainstorming.

**Recommendation:** Record `mode` in `runs.jsonl` for brainstorm runs (or explicitly note in NFRs/Future Improvements that separate brainstorm cost accounting is deferred).

