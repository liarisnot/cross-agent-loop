<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a REVIEW of `docs/designs/brainstorm.md`. I'll read that design, the prior zoom-out reports, and the project context the standard requires.Prior zoom-out findings are in view. I'll check the current design against the code it claims to reuse and against what those reviews asked to change.Context is sufficient. The shape is still the small one: a standalone skill, one `-Mode` switch on the existing review prompt, a brief file, and `feature` reading that file as `egm-draft`'s Context File. That matches the problem (a rough idea has nowhere to go before a full design), decision 001 (vendored EGM stays byte-identical), and the waterfall note in `docs/HANDOFF.md` (no `state.json`, gates, or locks).

Since the initial zoom-out (`brainstorm-d1-zo-p5.md`), the gitignore hole, the 12-character run-id alias, the brief committed on the wrong branch, the `style` omission, the guessed GoldfishContext list, and handing an adopted design's brief to the review lenses are fixed. The resume gap from `brainstorm-d1-ic-p5.md` is fixed by the `Lenses:` line and the `.not-run.md` stub. The project-mark rewrite of existing design docs was correctly moved to `docs/HANDOFF.md`. What remains is below.

## Findings

### 1. Major — The project mark is still a second change inside this feature

**Affected scope:** Detailed Implementation Plan, file 5, the extra "Draft" difference (line 343). The closing line of this document (line 389) is that mark.

**Simplicity rationale:** G1–G5 are entry, lenses, a brief, and resume. None of them is a provenance footer. Moving the backfill of `feature-skill.md`, `model-roles.md`, `sandbox-env.md`, `sandbox-verify.md`, and `worker-sandbox.md` out to `docs/HANDOFF.md` was the right cut. The behavior change stayed: file 5 teaches every future design to replace the vendored template's `*Drafted with EGM*` line (`egm-draft/references/design_doc.md`). That ships in the same `stages/design.md` edit as brief intake, so it cannot be left behind. Drop the mark from this design. The HANDOFF item can carry it later.

### 2. Major — Fixing the off-main brief added a third home

**Affected scope:** Finalize and handoff (lines 188–191); Changes to `feature`, "Starting from a brief" (lines 194–196); file 5 (lines 340–343).

**Simplicity rationale:** The initial zoom-out's failure was a brief committed on a branch `feature.ps1 new` does not start from. `new` creates `feature/<name>` from `main` (`Invoke-NewFeature`). Committing `docs/briefs/<name>.md` only on `main` fixes that case, and an untracked `.xagent/brainstorm/<name>/` file is still visible after checkout, so the design stage can read it. The design then copies that file to `docs/features/<name>/brief.md` and commits it with `commit-records`, because `Invoke-CommitRecords` only commits `docs/features/<name>/`. One brief now has three homes: `.xagent/brainstorm/<name>/concepts_brief.md`, `docs/briefs/<name>.md`, and `docs/features/<name>/brief.md`. The third sits inside feature state, which is the wrong layer for a predecessor document, and the lookup order has to know all three. After `new`, use the same path-specific commit already specified for `main` and write `docs/briefs/<name>.md` on the feature branch. Do not extend `feature.ps1`.

### 3. Nit — Theme rules still spend the runs Alternative E rejected

**Affected scope:** D3 (line 69); lens table (lines 159–167).

**Simplicity rationale:** The three core lenses are the cost cap. The four "when the idea touches its theme" rows are a policy the lead applies alone, and the safe reading is to add the lens. That slides a round back toward seven runs, which Alternative E rejected. Council already runs only when asked (D5), and "Run all lenses" is the escape hatch. Use that same rule for the other four: the user names them, or says run all. The `Lenses:` line then records what the user asked for, which is what resume needs.

### 4. Nit — The slot procedure is a second wait loop

**Affected scope:** Lenses and runs (line 171).

**Simplicity rationale:** `Get-SandboxSlot` already waits 60 seconds and then returns `sandbox: no free slot` (`delegate.ps1` around line 1202). The lead is also told to tell its own live runs from another session's, then retry twice more, each wait up to another 60 seconds. That is a scheduler written in skill prose on top of the one in `delegate.ps1`. The failure ladder (one retry, then `-From 2`, then not run; `quota stop:`; a usage limit stops the round) has to be restated because `stages/design-review.md` logs it with `feature.ps1 decision` and this skill has no feature. Keep that restatement, plus the `.not-run.md` stub. For slots, one rule is enough: at most two runs at a time; `sandbox: no free slot` pauses the round and tells the user.

## Reuse checked, not findings

`delegate.ps1` still hardcodes `Mode: REVIEW` and attaches `personas/standards.json` around lines 1003–1112. Those standards grade documents, so a hypothesis must not receive them. `-Mode brainstorm` on the review profile is the right change; the default review path stays as it is. Skipping `--json-schema` for `agy` is required: `design_critic` maps to `judge-c`, whose first candidate is `agy`, so that path runs every round, and `review.schema.json` does not fit the brainstorm formats. The exclude write before the first concept file matches what `delegate.ps1` already does on every run (common-dir `info/exclude`, lines 652–659). `egm-draft` already takes a Context File, copies Alternatives Weighed at Step 4, and reconciles at Step 6.1. The full `<name>` in the run id fits `delegate.ps1`'s 49-character `TaskId`. Skipping `brainstorm.ps1`, a `brainstormLenses` map, and a brainstorm stage inside `feature` is still the right cut.
