<!-- persona: design_critic | agent: agy | model: gemini-4-neon-medium -->
## Paraphrase

The specification proposes a standalone plain-language `brainstorm` skill (`skills/brainstorm/SKILL.md`) wrapping the vendored `egm-brainstorm` workflow. It drills a rough idea into a confirmed hypothesis, runs non-Claude goldfish lenses in a new `Mode: BRAINSTORM` via `delegate.ps1` (three core lenses plus topic-triggered lenses, at most two concurrent sandbox runs), synthesizes findings into `.xagent/brainstorm/<name>/concepts_brief.md` over rounds, commits approved briefs to `docs/briefs/<name>.md` on `main`, and updates `feature`'s `stages/design.md` to ingest the brief as `egm-draft`'s Context File.

## Verdict: not-ready

### [Blocker] docs/designs/brainstorm.md (lines 167, 175, 188, 192); delegate.ps1:66; feature.ps1:108-110

Line 167 specifies the run id format `bs-<name>-r<k>-<code>` with `<name>` up to 41 characters, claiming it fits within `delegate.ps1`'s 49-character `-TaskId` limit (`^[a-z0-9][a-z0-9-]{0,48}$`, `skills/delegate/scripts/delegate.ps1:66`). In fact, `bs-` (3) + 41 + `-r1` (3) + `-zo` (3) = 50 characters (51 on round 10+), which fails `delegate.ps1` parameter validation on round 1. Furthermore, `feature.ps1` enforces `^[a-z0-9][a-z0-9-]{0,30}$` (max 31 characters, `skills/feature/scripts/feature.ps1:108-110`). Any brainstorm `<name>` of 32–41 characters will be rejected by `feature.ps1 new -Name <name>`, forcing a renamed feature slug and breaking automatic brief lookup in `docs/briefs/<name>.md` and `.xagent/brainstorm/<name>/concepts_brief.md` (lines 175, 188, 192).

**Recommendation:** Constrain `<name>` in `brainstorm` to `feature.ps1`'s exact pattern `^[a-z0-9][a-z0-9-]{0,30}$` (max 31 characters). This guarantees `bs-<name>-r<k>-<code>` is at most 40–41 characters (safely within `delegate.ps1`'s 49-char limit even for two-digit rounds) and ensures 1:1 slug compatibility with `feature.ps1 new`.

### [Blocker] docs/designs/brainstorm.md (lines 1–266, esp. lines 68, 143, 251–255); Feature Specification Standard (Risks & Limits)

The Feature Specification Standard requires an explicit `Risks & Limits` / `Risks & Mitigations` section covering failure modes, security implications, and scalability/operational limits. Lines 1–266 omit this section entirely (the 3-bullet Non-Functional Requirements at lines 251–255 only touch cost, wave count, and public-repo privacy). Unaddressed risks include: (1) `.xagent/` is NOT in `.gitignore`—it is added to `.git/info/exclude` only when `delegate.ps1` or `feature.ps1` runs (`delegate.ps1:36`, `feature.ps1:78-86`), so in a fresh repo (G1) `.xagent/brainstorm/` files are untracked and unprotected until the first lens runs; (2) no lock or concurrency guard protects `.xagent/brainstorm/<name>/` or `bs-<name>-r<k>-<code>` worktrees if two sessions touch the same brainstorm; (3) unbounded brainstorm rounds have no soft cap or cost warning beyond per-round run counts.

**Recommendation:** Add a dedicated `Risks & Mitigations` section covering: ensuring `.xagent/` is added to `.git/info/exclude` before writing `concept.md` or `concepts_brief.md` in a fresh repo, single-session / concurrent-edit limits on `.xagent/brainstorm/<name>/`, public-repo accidental-commit safeguards, and sandbox/quota contention with concurrent `feature` sessions.

### [Major] docs/designs/brainstorm.md (lines 133–139); delegate.ps1:1130-1132, 1172-1178, 1394-1410; review.schema.json; models.json:17, 34-35

Lines 133–139 state that for `delegate.ps1 -Profile review -Mode brainstorm`, only three lines in the task file change and "Everything else is unchanged: ... the result schema and `reviewFile`." However, `design_critic` (a mandatory core lens every round) and `codebase_details` map to role `judge-c`, whose primary candidate is `agy` (`skills/delegate/models.json:17,34-35`). In `delegate.ps1:1172-1178`, `agy` review runs unconditionally pass `--json-schema .xagent/review.schema.json`, which requires a document review `verdict` (`ready | ready-with-fixes | not-ready`) and document-centric `paraphrase`/`scope` fields (`skills/delegate/review.schema.json:1-21`) and formats the output as `## Verdict: ...` (`delegate.ps1:1398-1408`). This conflicts with `Mode: BRAINSTORM` persona output contracts (e.g., `design_critic` outputs `Dimension`, `Risk Description`, `Mitigation Requirement` with no verdict; if `inventive_catalyst` is ever swapped to `agy` via `models.json`, its TRIZ fields and `"No false compromise detected"` output cannot be represented in `review.schema.json`). Additionally, `delegate.ps1:1130-1132` still sends an outer prompt referring to "the target document" and "full review report".

**Recommendation:** Explicitly design the `agy` output path for `-Mode brainstorm` (either omit `--json-schema` for brainstorm mode and rely on plain Markdown `finalText`, or define a brainstorm-compatible schema) and update the outer prompt at `delegate.ps1:1130-1132` so it refers to the feature concept and brainstorm output when `-Mode brainstorm` is set.

### [Major] docs/designs/brainstorm.md (lines 69, 92, 98, 182, 192)

The file-only Resume rule (lines 69, 182) has two logical flaws: (1) It checks whether every lens in `r<k>/concept.md`'s `Lenses:` line has a report file BEFORE checking whether round `<k>` is already recorded in `concepts_brief.md`'s `## Lens Runs` table. When a lens fails all retries and is marked `not run` (CUJ 4, line 98), it has no report file; resuming in Step 3 will therefore misidentify that round as interrupted mid-round and re-launch the failed lens. (2) Discovering unfinished brainstorms via `git cat-file -e main:docs/briefs/<name>.md` (line 182) hardcodes branch name `main` (breaking G1 "in any repo" when the default branch is `master` or similar) and misclassifies briefs approved off `main` (which are never committed to `main:docs/briefs/<name>.md` and instead copied to `docs/features/<name>/brief.md`, line 192) as permanently unfinished brainstorms.

**Recommendation:** Check `concepts_brief.md`'s `## Lens Runs` table for round `<k>` before checking missing report files (or write a `.not-run` / stub report file when a lens is recorded as `not run`). For unfinished-brainstorm detection, resolve the repo's default branch instead of hardcoding `main`, and mark briefs finalized off `main` (e.g., via a `Status: Approved` header line in `concepts_brief.md`) so Resume does not treat them as in-progress.

### [Major] docs/designs/brainstorm.md (lines 186–192); feature.ps1:1014, 1022, 1025; stages/design.md:9-19

Finalize and handoff (lines 186–192) leaves several git and integration failure modes unaddressed: (1) Committing `docs/briefs/<name>.md` directly on `main` does not require a pathspec-scoped commit (`git commit -m "docs: brief <name>" -- docs/briefs/<name>.md` as `feature.ps1:1014` uses), risking accidentally committing unrelated staged files on a public repo; (2) it does not specify what happens if `docs/briefs/<name>.md` already exists on `main`; (3) handoff to `"Design it as a feature now"` calls `feature.ps1 new`, which refuses when the working tree is dirty (`feature.ps1:1022`) or another feature is in progress (`feature.ps1:1025`), neither of which is handled in the handoff flow; (4) `stages/design.md` looks for `docs/briefs/<name>.md` only *after* `feature.ps1 new`, so if the user invokes `feature` months later with natural language (CUJ 2) and the lead proposes a different slug than the saved brief's filename, the brief will not be found.

**Recommendation:** Specify pathspec-scoped commits on `main`, an overwrite/rename check if `docs/briefs/<name>.md` exists, and explicit handling when `feature.ps1 new` cannot start immediately (dirty tree or active feature). In `stages/design.md`, scan `docs/briefs/` and `.xagent/brainstorm/` during `Name and create` (before `new`) so the proposed feature name matches an existing brief.

### [Major] docs/designs/brainstorm.md (lines 167, 253–254); delegate.ps1:288-312, 1202, 1419-1432; stages/design-review.md:86

The retry and concurrency specification in `Lenses and runs` (line 167) and `Non-Functional Requirements` (lines 253–254) has gaps and an internal contradiction: (1) `quota stop:` errors from `agy` (`delegate.ps1:1427`, `stages/design-review.md:86`) are omitted, risking the lead mistaking a Gemini quota floor stop for a Cursor usage limit and aborting the round instead of retrying once to fall back to candidate 2; (2) line 167 both instructs retrying `sandbox: no free slot` 3 times a minute apart AND states "A `sandbox:` error is not retried", which contradicts itself unless qualified as "Any other `sandbox:` error"; (3) `Get-SandboxSlot` already waits 60s (`delegate.ps1:1202`), so 3 retries plus 1-minute sleeps stalls the lead for ~6 minutes; (4) wave timing ("a three-lens round is two waves") ignores that `design_critic` and `codebase_details` share `judge-c` (`agy`) and serialize on the machine-wide `xagent.agy` mutex (`delegate.ps1:288-312`), and because `brainstorm` does not pass `-Feature`, `feature.ps1 schedule` cannot see `brainstorm`'s live runs during concurrent sessions.

**Recommendation:** Add explicit `quota stop:` handling matching `stages/design-review.md:86`, clarify "Any other `sandbox:` error is not retried", account for `Get-SandboxSlot`'s built-in 60s wait when sizing slot retries, and document `xagent.agy` mutex serialization and cross-session sandbox slot contention with `feature`.

### [Nit] docs/designs/brainstorm.md (lines 42, 46, 129, 195–197, 263)

Lines 42 and 46 motivate a standalone skill so "each user can pick the parts they want", yet line 129 couples `skills/brainstorm/SKILL.md` directly to `skills/feature/egm/` as well as `skills/delegate/`. A user cannot install `brainstorm` without also installing `feature`.

**Recommendation:** Explicitly note in Architecture and Installation that `brainstorm` currently requires both `delegate` and `feature` (for `skills/feature/egm/`) as sibling skills until plugin packaging or shared EGM placement lands.

### [Nit] docs/designs/brainstorm.md (lines 205–249)

Alternatives Considered (lines 205–249) does not evaluate alternatives for `agy` structured-output handling in `Mode: BRAINSTORM` (reusing `review.schema.json` vs. omitting `--json-schema` vs. adding a brainstorm schema), and Alternative D's `Reason for Rejection` (line 233) only says `Rejected by author (D1)` instead of restating the concrete trade-off inline.

**Recommendation:** Add the concrete trade-off summary to Alternative D's rejection line and document the chosen trade-off for `agy` output formatting in brainstorm mode.

