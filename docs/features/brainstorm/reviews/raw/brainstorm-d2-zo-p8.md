<!-- persona: zoom_out | agent: cursor | model: grok-4.7-medium -->
I'll read the task file and follow its reviewer instructions exactly.The review is a document audit against the zoom-out standard. I'll read the design, the prior reviews, and the project context those reviews depend on.The prior zoom-out and catalyst reports are in view. I'll check the design against the code it says it reuses, and against what those reviews already asked to simplify.The design still passes the context check, and it is still the small shape. A rough idea has nowhere to go before `egm-draft`, the vendored `egm-brainstorm` is unrouted, and `delegate.ps1` hardcodes `Mode: REVIEW` at the review prompt (line 1105) and attaches `personas/standards.json` (lines 1003–1012). A standalone skill, `-Mode brainstorm`, and handing the brief to `egm-draft` as its Context File is the right cut. It reuses the `lenses` map, the 49-character TaskId, `feature`'s name pattern, the two sandbox slots, and `delegate.ps1`'s existing `.xagent/` exclude (not a new `.gitignore` rule). `brainstorm.schema.json` is warranted: `review.schema.json` requires `findings` and `verdict`, and a schema-less `agy` plan run does not answer. No new script, no `state.json`, three lenses instead of seven.

Since the previous zoom-out, these are closed: the `bench.py` change is only the `bs-` grouping (`usage()` today keys only on `feature`, so those runs fall into "no feature"); `-Mode` is set only on review runs; `-Standard` with brainstorm fails; `## Lens Runs` is launches only, with drops in their own section; the full `<name>` is the run id; `style` is explicitly out; GoldfishContext is only files the user named; the 60-second slot wait is the first response to a held slot. The `agy` packing rule is one sentence on top of the existing machine lock, and a default round has a single `agy`-first lens (`design_critic` on `judge-c`). Nothing below is a blocker.

## Findings

### 1. Major — D1, Finalize and handoff, CUJ 2, Changes to `feature`

An approved brief is on record only when HEAD is `main`. D1 rejects a local-only brief because it is lost with the clone. Off `main`, the approved brief stays in gitignored `.xagent/brainstorm/<name>/`, and `feature` grows a second copy of the same one-path commit, a three-place lookup, and a "which copy" question so it can publish later. CUJ 2 ("still there months later") holds only on `main`. The privacy requirement says the approved brief is what gets committed; this path commits nothing.

`feature.ps1 new` creates `feature/<name>` from `main` (`Invoke-NewFeature`, `switch -c feature/$Name main`). A brief committed on `main` is already on that branch. The second publisher does not fix a hole. It is the local-only alternative, plus extra design-stage machinery.

Publish in one place. On approve, if the repo is not on `main`, ask the user to switch to `main` or to leave the brief local, then commit `docs/briefs/<name>.md` there. `feature` should only read a brief the user names or `docs/briefs/<name>.md`. Keep `.xagent/` for the in-progress draft.

### 2. Major — Technical Plan "Lenses and runs" and "Changes to `feature`"; files 5 and 6

The same rules are written three times, and the copies already disagree. The Technical Plan uses an `.xagent/` brief only when `Status: Approved`, and asks which file to use when that copy differs from `docs/briefs/<name>.md`. File 6 copies and commits any `.xagent/brainstorm/<name>/concepts_brief.md`, with no Approved check and no differ-ask. File 5 quotes the commit and the failure ladder again.

The ladder already lives in `stages/design-review.md` ("Failed reviewers") and `skills/feature/SKILL.md` ("Failed delegate.ps1 runs"). The skill should cite those and state only the differences: `sandbox: no free slot` is not a failed lens; write `r<k>/<persona>.not-run.md` instead of `feature.ps1 decision`; a lens that did not run does not block approval. Files 5 and 6 should name the section they implement, not restate it.

### 3. Nit — Detailed Implementation Plan, file 1; "Lenses and runs" run id

File 1 anchors the change to today's line numbers (866–877, 1003–1012, 1104–1112, 1130, 1174, 1394–1410). Those match the script today, and they will rot. Name the behavior: early parameter check, standard lookup, the `Mode: REVIEW` prompt assembly, the outer prompt, the `agy` schema, and the `## Verdict:` rewrite. The run-id arithmetic can be one sentence: full `<name>`, at most 41 characters, inside the existing 49-character TaskId.

### 4. Nit — Technical Plan "Draft"; files 6 and 12

The project mark changes every future design draft, not the brainstorm. Moving the five-doc backfill onto the README-refresh item in `docs/HANDOFF.md` is the right cut. The new "Draft" difference in `stages/design.md` still replaces `egm-draft`'s provenance line for all designs. Put that line in the same backfill item.
