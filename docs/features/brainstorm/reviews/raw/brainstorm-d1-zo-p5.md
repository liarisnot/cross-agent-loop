<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a REVIEW of `docs/designs/brainstorm.md`. I'll read the design and the referenced project context, then check the codebase for reuse.The design is in view. Next I’ll check the existing delegate, feature, and EGM paths it says it reuses, and whether the new pieces already exist.Context is sufficient. The shape is the small one: a standalone skill, one `-Mode` switch on the existing review prompt, a brief file, and `feature` reading that file as `egm-draft`'s Context File. That matches the problem (rough ideas have nowhere to go before a full design), decision 001 (vendored EGM stays byte-identical), and the waterfall note in `docs/HANDOFF.md` (no `state.json`, gates, or locks). `-Mode` is the right extension: `delegate.ps1` hardcodes `Mode: REVIEW` and auto-attaches `personas/standards.json` around lines 1003–1112, and those standards grade design docs, so a hypothesis must not receive them. No second script, no new model map, no Claude lenses.

## Findings

### 1. Major — Local files are described as gitignored, and the plan never makes them so

**Affected scope:** Decided D1 (line 61); Non-Functional Requirements, Privacy (line 244); Target Files (lines 260–341).

**Simplicity rationale:** The local-versus-committed split is the whole privacy boundary for a public repo: hypothesis, concept file, and lens reports stay in `<repo>/.xagent/brainstorm/`, and only the approved brief is committed. `.gitignore` ignores `.xagent/runs/` only. Nothing in the file list adds an ignore rule. Those files stay untracked, so a broad `git add` publishes them. `feature.ps1`'s clean-tree check uses `--untracked-files=no`, so they also will not block `new`; the hole is publication, not the handoff. Add `.xagent/brainstorm/` next to the existing `.xagent/runs/` rule. That is the mechanism D1 is counting on.

### 2. Major — `<name12>` aliases different briefs onto one delegate run id

**Affected scope:** Lenses and runs (lines 156–158); `skills/brainstorm/SKILL.md` paths (line 290); council run id (line 298).

**Simplicity rationale:** `<name>` is already `^[a-z0-9][a-z0-9-]{0,30}$`, the same rule as `feature`. `delegate.ps1` accepts a TaskId up to 49 characters (`^[a-z0-9][a-z0-9-]{0,48}$`). `bs-` plus that name plus `-r<k>-<code>` still fits. The 12-character cut is `Get-DelegateNamePrefix` in `feature.ps1`, there so one active feature's long review ids stay short. This skill keeps many briefs at once (CUJ 2). `worker-sandbox` and `worker-sandbox-2` both become `worker-sandb`, so they share `.xagent/runs/<TaskId>` and the same worktree path. `delegate.ps1` reuses a worktree when that path already exists, and a killed run can leave one behind. Use the full `<name>` in the run id. Do not copy the prefix cut.

### 3. Major — "Ask once" leaves the brief on the branch `feature new` does not start from

**Affected scope:** Finalize and handoff (line 175); Changes to `feature`, "Starting from a brief" (lines 181, 304).

**Simplicity rationale:** `feature.ps1 new` creates `feature/<name>` from `main` (`stages/design.md`). The design stage then looks for `docs/briefs/<name>.md` on that branch. CUJ 1, committed on `main`, works. On any other branch the lead asks once and then commits where the user already is. The new feature branch still does not contain the brief, and G4's "do not ask the problem again" fails. The question is a workaround. Commit the approved brief onto `main` (the branch `new` actually uses; "default branch" is the wrong check), or have the design stage copy a brief the user names onto the feature branch before drafting.

### 4. Major — The project mark is a second feature stuffed into this one

**Affected scope:** File 5, the extra "Draft" difference (line 304); File 12 (lines 333–341).

**Simplicity rationale:** Goals G1–G5 are entry, lenses, a brief, and resume. None of them is a provenance line. File 12 rewrites the locked `feature-skill.md` footer and adds a footer to `model-roles.md`, `sandbox-env.md`, `sandbox-verify.md`, and `worker-sandbox.md`. File 5 also teaches every future design to replace the vendored template's `*Drafted with EGM*` line (`egm-draft/references/design_doc.md`). The stage-file override is the right way to avoid editing vendored text, and it is still unrelated work. Updating `feature-skill.md`'s Future Improvements and Non-Goals pointer (file 7) is the doc change this feature owes. Drop the mark from this design.

### 5. Nit — `style` is counted, then never mentioned

**Affected scope:** The Problem (line 34); lens table (lines 146–154); Alternative E (lines 224–230).

**Simplicity rationale:** The problem says eight personas have a BRAINSTORM section. `style` is that eighth (`skills/delegate/personas/style.md`); upstream's seven-lens swarm does not include it. Leaving it out matches upstream and avoids a lens that edits wording rather than the idea. Say that in the lens section so it does not look like a missed row.

### 6. Nit — A guessed file list on the concept anchors the goldfish

**Affected scope:** The concept file (lines 134–142).

**Simplicity rationale:** Design review's GoldfishContext list exists because a design doc cites real files (`stages/design-review.md`). A rough idea usually does not. The BRAINSTORM personas already require their own code search. A lead-written list of "files the idea touches" is often a guess, and it narrows that search. Keep the hypothesis, the constraints, and, from round 2, the one-line decisions. Add file paths only when the user named them.

### 7. Nit — Theme rules will spend the runs Alternative E tried to avoid

**Affected scope:** D3 and the lens table (lines 63, 146–154).

**Simplicity rationale:** The three core lenses are the cost cap. The four "when the idea touches its theme" rows are a policy the lead applies alone, and the safe reading is to add the lens. That slides a round back toward seven runs, which Alternative E rejected. Council already runs only when asked (D5), and "run all lenses" is the escape hatch. Use that same rule for the other four: the user names them, or says run all.

### 8. Nit — On an adopted design, the brief is handed to the goldfish that Step 6.1 keeps it from

**Affected scope:** Changes to `feature` (lines 181, 304).

**Simplicity rationale:** `egm-draft` Step 6.1 is an elephant check specifically because no goldfish reads the brief. The normal path respects that: the brief is the Context File, and an existing design doc is not merged with it. The exception then puts the brief into the review's GoldfishContext, so the lenses re-litigate ideation the reconcile step is for. If a design doc is adopted, leave the brief out of the review. The user already has a design.

## Reuse checked, not findings

`delegate.ps1` has no mode switch; extending the review prompt is the change. The failed-lens ladder, two-at-a-time cap, `-Cleanup`, and "not run" versus "no findings" already live in `stages/design-review.md`. `egm-draft` already accepts a Context File and already reconciles against it at Step 6.1; `docs/briefs/<name>.md` is a path, not a new intake parser. `feature.ps1 commit-design` cannot commit a brief before a feature exists (it requires the feature branch), so a path-specific git commit on `main` is the small mechanism. Skipping `brainstorm.ps1`, a `brainstormLenses` map, and a brainstorm stage inside `feature` is the right cut.
