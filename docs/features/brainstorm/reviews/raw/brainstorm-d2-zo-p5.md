<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The task is a REVIEW of `docs/designs/brainstorm.md`. I'll read that design and the Zoom-Out context it depends on.The design is a new `brainstorm` skill plus a `-Mode` on `delegate.ps1`. I'll check whether the repo already has the pieces it proposes to add.The design passes the context check. The gap is real: `feature` starts in `egm-draft`, the vendored `egm-brainstorm` is unrouted, and `delegate.ps1` hardcodes `Mode: REVIEW` at the review prompt. A standalone skill, `-Mode brainstorm`, and handing the brief to `egm-draft` as its Context File is the small shape. It reuses the lens map in `models.json`, the TaskId pattern `^[a-z0-9][a-z0-9-]{0,48}$` (49 characters; the `bs-…` id at 41 fits), `feature.ps1`'s name pattern, and the two sandbox slots. `brainstorm.schema.json` is warranted: `review.schema.json` requires `findings` and `verdict`, and probe P1 showed `agy -p --mode plan` without a schema writes a plan and waits for approval. No new script, no `state.json`, and three lenses instead of seven are the right cuts. Nothing below is a blocker.

## Findings

### 1. Major — Finalize and handoff; Changes to `feature`; NFR Privacy; D1

An approved brief is on record only when HEAD is `main`. D1 rejects a local-only brief because it is lost with the clone. Off `main` — the usual case, because `feature.ps1 new` checks out `feature/<name>` — the approved brief stays in gitignored `.xagent/brainstorm/<name>/`, and `stages/design.md` grows a second copy of the same one-path commit so `feature` publishes it later. CUJ 2 ("keep it for later", still there months later) holds only on `main`. The privacy requirement says the approved brief is what gets committed; this path commits nothing.

Publish in one place. On approve, if the repo is not on `main`, ask the user to switch to `main` or to leave the brief local, then commit `docs/briefs/<name>.md` there. `feature` should only read a brief the user names or `docs/briefs/<name>.md`. Keep `.xagent/` for the in-progress draft.

### 2. Major — Detailed Implementation Plan, file 13 (`benchmarks/bench.py`); Verification Plan, report check

Only the `(brainstorm skill)` row belongs in this feature. These runs omit `-Feature` on purpose. `Get-LiveDelegateRunCount` counts live pid files whose `feature` field equals the feature being scheduled, so a brainstorm pid with no `feature` does not consume that feature's cap of 2. `usage()` then dumps them into "(no feature: `delegate` used directly)". `runs.jsonl` already stores `taskId` (written next to `agent` and `profile` in `delegate.ps1`), so grouping `bs-` ids is a small key change.

The other edits are the README-refresh item in `docs/HANDOFF.md`. The model table is already `model (profile)`; current `models.json` ids do not collide across agents (`gemini-4-neon-*` is only on `agy`). Rewriting the key to `agent/model (profile)` and replacing the `agy` trial note changes every historical row, while this feature explicitly does not regenerate `benchmarks/REPORT.md`. Leave those for the refresh. Ship only the `bs-` grouping.

### 3. Major — Detailed Implementation Plan, file 6 (third bullet) and file 12

The project mark changes every future design draft, not the brainstorm. The new "Draft" difference in `stages/design.md` replaces `egm-draft`'s provenance line for all designs. The five existing design docs keep the old footer until a later backfill. That split does not help an unclear idea become a brief. Change the template and the old docs in the backfill item, not here.

### 4. Major — Technical Plan "Lenses and runs"; files 1, 5, and 6

The same rules are written three times: brief lookup, the one-path `git commit`, the concept file, and the failure ladder. File 5 quotes them again as skill text; file 6 quotes the commit again. They will drift.

The ladder already lives in `stages/design-review.md` ("Failed reviewers") and `skills/feature/SKILL.md` ("Failed delegate.ps1 runs" and the `quota stop:` retry). The skill should cite those and state only the differences: `sandbox: no free slot` is not a failed lens; write `r<k>/<persona>.not-run.md` instead of `feature.ps1 decision`; a lens that did not run does not block approval.

File 1's line anchors ("today lines 866–877", "1104–1112", "1394–1410", "near line 1130") are weeds. Name the behavior: early parameter check, standard lookup, the `Mode: REVIEW` prompt assembly, the outer prompt, the `agy` schema, and the `## Verdict:` rewrite. The run-id arithmetic in "Lenses and runs" can be one sentence: full `<name>`, at most 41 characters, inside the existing 49-character TaskId.

### 5. Nit — `delegate.ps1` summary JSON (`mode` added unconditionally)

`mode: review` on every non-review run labels `code` and `council` runs as reviews. `profile` already says what the run was. Set `mode` only for `-Profile review`, to `review` or `brainstorm`.

### 6. Nit — The brief, `## Lens Runs`

`dropped` is an editorial choice, not a run. The row uses `—` for the model and a status the resume rules do not read. Resume already compares the `Lenses:` line with the report and `.not-run.md`. Keep the table as what was launched, and list omitted findings in a short Dropped section.

### 7. Nit — `-Mode brainstorm` and `-Standard`

Ignoring `-Standard` hides a caller mistake. Standards grade documents. If `-Standard` is passed with `-Mode brainstorm`, fail with one JSON line, the same way a non-review profile fails.
