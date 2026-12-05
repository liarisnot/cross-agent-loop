<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
I'll read the task file first.

Let me check the permission/allow-rule situation, since the plan invokes `git commit` directly.

Let me verify a few specifics the plan depends on.

## Implementation Readiness Review — `docs/designs/brainstorm.md`, Detailed Implementation Plan (lines 295–389)

Scope read: lines 295–389 as the target, lines 1–294 as context, plus the repository (`delegate.ps1`, `DelegateLaunch.Tests.ps1` and its fixtures, `models.json`, `personas/`, `stages/design.md`, `stages/design-review.md`, `skills/feature/SKILL.md`, `egm-brainstorm/SKILL.md`, `feature.ps1`).

---

### 1. [Blocker] — agy brainstorm run cannot produce the specified `reviewFile` body; the required test cannot pass with the declared file list

**Affected Scope:** File 1 (`delegate.ps1`, lines 301–309), File 2 test bullet (line 315), Technical Plan line 139. Files not in the boundary: `skills/delegate/tests/fixtures/fake-agy/fake-agy.ps1`.

**Finding & Guidance:** The plan asserts two things as if they follow automatically: that dropping `--json-schema` makes agy return plain Markdown, and that "its plain `response` text becomes the `reviewFile` body." Neither is implied by the code the implementer is told to touch.

`delegate.ps1:1349` sets `$result` from `$j.structured_output` *independently of* `-Mode` or `--json-schema`:

```1349:1409:skills/delegate/scripts/delegate.ps1
if ($Agent -eq 'agy' -and $j -and $j.PSObject.Properties['structured_output'] -and $j.structured_output) { $result = $j.structured_output }
...
if ($result -and $result.PSObject.Properties['findings']) {
    ...
    $md += "## Verdict: $($result.verdict)`n"
```

The existing fake agy always prints `"structured_output":{"findings":[],"verdict":"ready"}` (`tests/fixtures/fake-agy/fake-agy.ps1:55`), regardless of argv. So the new test "a brainstorm run's arguments contain no `--json-schema`, and its plain `response` text becomes the `reviewFile` body" will fail: `$result` is populated, `findings` exists, and the review file is written as `## Verdict: ready`, not the plain response. The implementer is therefore forced to choose between (a) editing a fixture that is outside the Phase 5 write allowlist, or (b) inventing an unstated rule that `structured_output` is ignored when `-Mode brainstorm`. Both are design decisions the plan must make.

**Guidance — pick one and write it into the plan:**
- Add `skills/delegate/tests/fixtures/fake-agy/fake-agy.ps1` to the "Target Files to Create/Modify" list as a fourth file under item 2, with the exact new behaviour: a `FAKE_AGY_RESULT=brainstorm` branch (or "omit `structured_output` when `--json-schema` is absent from argv") that emits `{"conversation_id":"fake-conv-1","status":"SUCCESS","response":"## Report\n...","usage":{...}}`; **or**
- Name the code rule in item 1: guard line 1349 with `-and $Mode -ne 'brainstorm'`, and state that `$mode`/`structured_output` precedence is unchanged for `review`.

Either way the plan must also say what `$runOk` does in that case: `$agyNoOutputError` only fires on an empty `$finalText` (`delegate.ps1:1436-1440`), so a short or whitespace report from a brainstorm lens silently counts as `ok: true`. If a non-empty-but-header-only report is acceptable, say so; otherwise the `-not [string]::IsNullOrWhiteSpace` check needs a brainstorm-specific length/heading assertion, which is a design decision not currently documented.

---

### 2. [Blocker] — the brief is committed with a raw `git commit`, but no permission rule and no `feature.ps1` subcommand exist for it

**Affected Scope:** File 4 (line 335, Step 4 branch), File 5 (lines 340–343, the `.xagent/` → `docs/briefs/` copy), Installation section (line 200–203), "Finalize and handoff" (line 190–192). Files not in the boundary: `skills/feature/scripts/feature.ps1`.

**Finding & Guidance:** The design makes the lead run, twice, a command of this shape: `git commit -m "docs: brief <name>" -- docs/briefs/<name>.md` — once on `main` after approval, once on `feature/<name>` from the design stage. Neither destination is reachable through the existing script surface: `commit-design` commits `<design doc>`, `commit-records` commits `docs/features/<name>/`, and `doctor` advertises exactly two allow rules:

```3168:3172:skills/feature/scripts/feature.ps1
    $featScript = ($featureSkillDir -replace '\\', '/') + '/scripts/feature.ps1'
    $delScript = ($delegateSkillDir -replace '\\', '/') + '/scripts/delegate.ps1'
    return @(
        "Bash(pwsh -NoProfile -File $featScript *)"
        "Bash(pwsh -NoProfile -File $delScript *)"
    )
```

So the first brief commit either prompts for a `Bash(git commit ...)` approval the setup never grants, or gets denied — while the Installation section explicitly claims "No new allow rule is needed, since the skill has no script" (line 202). The plan is internally inconsistent here and the implementer cannot make it executable without choosing among: a new allow rule (README step 3 + `Get-DoctorPermissionRules` + `docs/HANDOFF.md`), a new `feature.ps1 commit-brief` subcommand (a script change the file list forbids), or a different commit mechanism.

**Guidance:** Decide and document one path, including the exact command line and its allow-rule text. If a new allow rule is chosen, add `skills/feature/scripts/feature.ps1` (the `Get-DoctorPermissionRules` output and the README Installation step 3) to the Target Files list, and state the rule string verbatim. If a `commit-brief` subcommand is chosen, add `skills/feature/scripts/feature.ps1` and a Pester case for it. Also give the git invocation concretely: `git -C <repo> commit -m "docs: brief <name>" -- docs/briefs/<name>.md`, and say whether `docs/briefs/` is created with `New-Item -ItemType Directory -Force` when absent (it does not exist in the repo today).

---

### 3. [Major] — the new skill's path-translation paragraph is "the same as `skills/feature/SKILL.md`", which is wrong verbatim and undefined adapted

**Affected Scope:** File 4, "Paths and names" bullet (line 329).

**Finding & Guidance:** `skills/feature/SKILL.md`'s paragraph is anchored on `<skill dir>/egm/...` and enumerates `egm-draft`, `egm-review`, `egm-review-loop`, `egm-resolve`, `schemas/plan.schema.json`, `templates/task.md`. For `brainstorm`, `<egm dir>` is `<skill dir>/../feature/egm` (stated correctly in the same bullet), so a verbatim copy produces paths that resolve to `<repo>/skills/brainstorm/egm/...` — nonexistent. A fresh implementer must therefore rewrite the paragraph, inventing which upstream prefixes to keep, whether `resources/document_standards/<standard>.md` (irrelevant here — brainstorm passes no standard) is still mapped, and whether the Codex/claude.md skip lines are restated at all.

**Guidance:** Specify the substitutions explicitly: "the same paragraph with `<skill dir>/egm/` replaced by `<egm dir>/`, keeping the prefix list (`${CLAUDE_PLUGIN_ROOT}/`, `../../`, `<plugin-root>/`, `~/.gemini/config/plugins/egm/`), the skip lines for `${CLAUDE_PLUGIN_ROOT}/docs/claude.md`, the Codex preflight and `docs/harnesses.md`, and omitting the `resources/document_standards/` and `schemas/`/`templates/` clauses that do not apply." Alternatively quote the finished paragraph in the plan.

---

### 4. [Major] — the frontmatter contract that makes G1 work (`disable-model-invocation`) is not stated

**Affected Scope:** File 4, Frontmatter bullet (line 328); File 6, frontmatter description (line 348).

**Finding & Guidance:** G1 is "no slash command ... typed". That only holds if the new skill does **not** set `disable-model-invocation: true` — which is precisely the property the Problem section cites against the installed plugin (line 42) and which every vendored EGM skill carries (`egm-brainstorm/SKILL.md:5`). A fresh implementer copying the vendored frontmatter as a template reintroduces the defect and the routing check silently fails. The bullet lists only `name` and a description, and never says the key must be absent.

Related: the same bullet leaves the whole description string to be invented ("a description that fires on ... and does not fire on ..."), and File 6 says only "Add the same exclusion to the frontmatter description" — so the exact wording of the two mutually exclusive triggers, which is what the routing check grades, exists nowhere in the plan.

**Guidance:** State: frontmatter is exactly `name: brainstorm` plus `description:`; it must contain **no** `disable-model-invocation` and no `metadata` block. Then quote both description strings literally (brainstorm's and the sentence added to `feature`'s), as the plan already does for the project mark on line 343 — that precedent shows the standard being met elsewhere in the same document.

---

### 5. [Major] — the `## Lens Runs` table has no row shape for "dropped" entries

**Affected Scope:** Technical Plan, "The brief" (lines 177–182); File 4, Step 2 bullet (line 333).

**Finding & Guidance:** "A finding the lead leaves out of the brief is listed under the round in `## Lens Runs` as 'dropped: <one line reason>'" conflicts with the table's declared columns — round, lens, `agent`/`model`, status (`done` or `not run`). A dropped finding belongs to no lens column, has a reason in no column, and the status vocabulary now has a third value. An implementer writing the skill text (and a lead following it) has to invent the layout: an extra column, a footnote block under the table, or rows where the lens column holds "dropped". `stages/design-review.md` solves the same problem with a scripted `-Kind dismiss` line; here there is no script, so the file format *is* the mechanism.

**Guidance:** Fix the shape. For example: "`## Lens Runs` has five columns — round, lens, `agent`/`model`, status (`done` / `not run` / `dropped`), note — where `note` carries the `.not-run.md` reason or `dropped: <finding>: <one line reason>`", and add one example row of each status. State whether a dropped row repeats the lens or uses `—` in the lens and model columns.

---

### 6. [Major] — the lens launch line's `-TaskFile` is given relative, with no resolution rule

**Affected Scope:** Architecture diagram (line 113), File 4 "Paths and names"/Rules (lines 329, 338).

**Finding & Guidance:** The diagram reads `-TaskFile r<k>/concept.md`, but `delegate.ps1` resolves it from the process working directory and hard-fails otherwise:

```878:880:skills/delegate/scripts/delegate.ps1
if (-not $TaskFile) { Fail '-TaskFile is required' }
$TaskFile = (Resolve-Path -LiteralPath $TaskFile).Path
```

The lead's shell cwd is the session folder, not `<repo>/.xagent/brainstorm/<name>/`; and the repo rule elsewhere is to never put absolute paths in commands (only `<skill dir>`/`<delegate dir>` forms are prescribed). The plan never says whether `-TaskFile` is `<work dir>/r<k>/concept.md`, `./.xagent/brainstorm/<name>/r<k>/concept.md` relative to `<repo>`, or run with the cwd set to `<work dir>`. This is exactly the kind of choice that produces a first-attempt failure (`-TaskFile not found`).

**Guidance:** Write the literal command template into File 4, including `-TaskFile <work dir>/r<k>/concept.md` (or `<repo>/.xagent/…`), and confirm that `delegate.ps1` accepts an absolute `-TaskFile` (it does, per line 880) so the lead may spell it out from `<repo>`.

---

### 7. [Major] — the phase plan gives order but no per-phase exit criteria or test command

**Affected Scope:** "Order and integration boundaries" (lines 379–385), "Verification Plan" (lines 372–378).

**Finding & Guidance:** The standard requires phases that each leave the tree stable, buildable and testable. Steps 1–5 are dependency groups, not phases: none states what passes at the end of it. Step 2 in particular (the whole new skill file, 324–339 — the largest deliverable) has no acceptance criterion at all beyond "depends on 1 for the command line". Step 3 changes `feature`'s stage text with no verification, and step 4 is eleven doc edits with no check (not even "Pester still passes"). The single suite invocation in the Verification Plan is unphased, so a worker finishing step 2 cannot tell whether it is done correctly.

**Guidance:** Give each step a `Done when` line and a command. Example: step 1 — `Invoke-Pester skills/delegate/tests/DelegateLaunch.Tests.ps1 -FullNameFilter '*brainstorm*'` green, plus the existing review tests unchanged; step 2 — the four CUJs walkable against the file with the launch line from finding 6 pasted verbatim, frontmatter free of `disable-model-invocation`; step 3 — grep-level assertion that "Starting from a brief" sits between the two named sections and that `feature`'s description no longer admits "brainstorm"; step 4 — the full `delegate` and `feature` suites green plus a manual read of the README section. Keep Pester as the only executable gate and say so.

---

### 8. [Nit] — the `mode` summary field's scope is ambiguous for council and worker runs

**Affected Scope:** File 1, third bullet (line 308); Verification (line 315).

**Finding & Guidance:** "Add `mode` to the summary JSON for review runs (`review` or `brainstorm`)" reads as conditional on `$isReview`, but a council run is also `-Profile` non-`review` with the default `-Mode review`, and a worker run has no meaningful mode. The test only asserts `mode: brainstorm` on one run, so an implementer choosing either the conditional or the unconditional add passes — but they produce different summary key sets, which `feature.ps1`'s `runs.jsonl` readers and the "assert exact key set" style tests (`DelegateLaunch.Tests.ps1:878`, `1331`) can be sensitive to.

**Guidance:** Say "add `mode` unconditionally to `$summaryOut` next to `profile`", and note that no existing test asserts an exact summary key set for review runs.

---

### 9. [Nit] — `-Mode review` with `-Profile council` (or `code`) is unvalidated, and a bad `-Standard` is silently swallowed

**Affected Scope:** File 1, validation bullet (line 305).

**Finding & Guidance:** The validation covers only "`-Mode brainstorm` with any profile other than `review`". Explicit `-Mode review -Profile council` is accepted and meaningless; and because brainstorm mode skips the standard lookup, `-Standard no-such-file.md -Mode brainstorm` no longer raises `Standard not found` at `delegate.ps1:1011`. Both are harmless but undocumented, and the second changes an existing error contract.

**Guidance:** One sentence: "`-Mode` is ignored by non-review profiles (it is not an error); `-Standard` is ignored and not validated in brainstorm mode." If the `not found` check should still fire, say that instead.

---

### 10. [Nit] — README scope is stated two ways, and the `docs/briefs/` row is missing

**Affected Scope:** File 8 (lines 355–359), Risks table (line 280).

**Finding & Guidance:** File 8 says the plan "adds only its own rows" and then instructs a correction of the stale vendored-commit sentence — an item `docs/HANDOFF.md:66` assigns to the full post-sign-off refresh. It also adds a layout row for `skills/brainstorm/` but not for the new committed `docs/briefs/` directory, which is where G4 says `feature` looks; the README layout table is the one place a reader learns where durable records live.

**Guidance:** Either keep the vendored-commit correction and say why it is in scope, or drop it and leave it to the refresh item; add a `| docs/briefs/ | ... |` layout row and one line in the Installation section noting the junction for `brainstorm` needs `feature` and `delegate` beside it.

---

### What the plan gets right (not a finding, recorded so the orchestrator does not re-open it)

Exact target-file list with action verbs and no globs; accurate and current line anchors (`delegate.ps1:1105` carries `Mode: REVIEW`, 1174 the agy schema, 1130 the outer prompt, 1202 the 60-second slot wait); run-id length arithmetic verified against `-TaskId`'s `^[a-z0-9][a-z0-9-]{0,48}$` (41 max); the literal replacement heading and the literal project mark quoted verbatim; `-Cleanup` after each report matches the existing review-stage contract, and the read-only cleanup path does match agy-suffixed worktrees (`delegate.ps1:826`); the `sandbox: no free slot` / `quota stop:` / usage-limit taxonomy matches `feature`'s existing "Failed delegate.ps1 runs" wording; the vendored EGM files are explicitly excluded from the boundary, consistent with decision 001.

**Verdict:** two Blockers (findings 1 and 2) make the plan unexecutable as written: finding 1 blocks the only automated test of the delegate change, and finding 2 blocks the brief's commit step and contradicts the Installation section. Findings 3–7 are Majors that would otherwise be silently resolved by the implementer.
