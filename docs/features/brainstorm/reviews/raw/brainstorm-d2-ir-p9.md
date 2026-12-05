<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
I'll read the task file first.

## Review Report — Implementation Readiness (`docs/designs/brainstorm.md`, lines 308–427)

Scope audited: the "Detailed Implementation Plan" (files 1–13, verification plan, order and boundaries). I read it as the engineer who has to write these changes cold, with `delegate.ps1`, the Pester harness, `stages/design.md` and the vendored EGM text open beside it.

What is already at the standard: the target file list is complete and allowlist-ready (13 numbered entries, each Create/Modify, no globs), phase order is genuinely dependency-shaped (code → skill text → feature text → docs), and most `delegate.ps1` edits are pinned to real line numbers that I confirmed in the file (866–877 early checks, 1003–1012 standard lookup, 1104–1112 review prompt build, 1130 outer prompt, 1174 schema name, 1394–1410 report rewrite). The gaps below are where a worker would still have to invent state-machine rules or file formats.

---

### 1. Blocker — File 1 ("Result handling") and file 3's empty-report test: no rule for what a failed brainstorm run writes to `reviewFile`

**Affected scope:** `delegate.ps1` lines 1394–1410 (and 1434–1440, 1348–1358), test bullet on `FAKE_AGY_RESULT=empty-report` (line 340).

**Finding:** The plan says the `reviewFile` body "is `$result.report` … An `agy` brainstorm run whose `report` is empty or whitespace fails like an empty `agy` answer does today (`ok: false`)." That analogy does not hold. Today's empty-answer path works because `$result` is *null* (`if ($Agent -eq 'agy' -and $j.structured_output)` leaves it null) and `$finalText` is blank, so the guard at 1394 (`if ($isReview -and ($finalText -or $result))`) never fires and no report file is created. With `brainstorm.schema.json` the run returns a non-null `{report: "  "}` object, so `$result` is truthy and the guard *does* fire: the run writes a `.review.md` whose body is two spaces, at the same time as `ok: false`.

That matters because the whole round state machine keys off report-file existence: D2 ("a lens is done when its report file exists"), the cleanup step ("after copying each `reviewFile`"), and the resume rule ("a lens it lists has neither a report nor a `.not-run.md` … rerun those"). An implementer who follows the text literally produces a lens that failed, has a "report", and is skipped on resume instead of retried.

Symmetrically, the plan has no rule for `ok: true` with `reviewFile: null` — a Cursor brainstorm run that exits 0 with an empty `result` string satisfies `-not $timedOut -and $exitCode -eq 0 -and -not $violation`, so `$runOk` is true, but 1394 creates no file. The lead then has neither a report nor a `.not-run.md`, so the round can never be completed or resumed.

**Guidance:** Pin it: in brainstorm mode, when `$result.report` is empty or whitespace, set `$reviewFile = $null`, set `error` to a named string, and `ok: false`; and in brainstorm mode, treat a null `$reviewFile` after a run that did not fail as a failure with its own named error (or make `$runOk` require a non-empty report for both agents). Add the matching assertions to the test: `ok: false`, `error` equals the literal, and `reviewFile` is null / the file does not exist.

---

### 2. Blocker — "Resume" (lines 195–197): the rule set is not total, so a round with a not-run lens can never be synthesized

**Affected scope:** Technical Plan "Resume"; file 5's `**Resume**` bullet.

**Finding:** The two rules are "if `lenses.txt` exists and a lens it lists has neither a report nor a `.not-run.md`, rerun only those" and "if **all** reports exist and the brief's `## Lens Runs` lacks round `<k>`, synthesize". CUJ 4 produces exactly the state where one lens has a `.not-run.md` and the rest have reports: "all reports exist" is false, no lens needs rerunning, and the fallthrough is "Otherwise it continues at Step 3" — so round `<k>` is never synthesized, the brief never gains its findings or its `## Lens Runs` row, and the next resume lands in the same state. The lens that failed is recorded forever and its round is silently never merged.

The same hole opens when `lenses.txt` is absent (session closed before it was written, or a brief from an older run): neither branch is defined.

**Guidance:** State the total rule, e.g. "a round `<k>` is *complete* when `lenses.txt` exists and every code in it has either `<persona>.md` or `<persona>.not-run.md`. If the round is not complete, rerun the codes with neither file. If it is complete and the brief's `## Lens Runs` has no row for round `<k>`, synthesize (listing not-run lenses as `not run` with the `.not-run.md` reason). If `lenses.txt` is missing, treat every lens that has neither file as missing and rewrite `lenses.txt` from the brief's `## Lens Runs` rows for that round; if there are none, ask the user." Otherwise step 3 (`Step 3` handoff) is defined only for complete-and-synthesized rounds.

---

### 3. Major — `Name:` / `Status:` line syntax is never fixed, and two independent phases must agree on it

**Affected scope:** File 5 (phase 2) and file 6 (phase 3); Technical Plan "The brief" (lines 188–189) and "Changes to `feature`" (line 205).

**Finding:** The brief gets "`Name:` and `Status:` lines under the title", `brainstorm` writes `Status: Approved` on approval, and `feature` looks for a local brief "only if it says `Status: Approved`", reads `Name:` to propose the feature name, and resume picks a brief whose `concepts_brief.md` "says `Status: Draft`". Upstream's brief template is bullet metadata (`* **Author:**`, `* **Date:**`), so the natural in-file rendering is `* **Status:** Approved` — which does not contain the literal `Status: Approved`. Files 5 and 6 are in different phases and explicitly independent of each other ("Independent of 1–2"), so the writer of each can pick a different rendering and both will look correct in isolation.

**Guidance:** Give the exact two lines, e.g. as separate lines immediately under `# <Feature Name>`, before the `* **Author:**` bullet: `Name: <name>` and `Status: Draft|Approved`, and state that readers match the line prefix `Status: ` case-sensitively. Repeat the literal in both file 5 and file 6 so neither phase has to infer it.

---

### 4. Major — Wave composition requires resolving `models.json` roles, and the plan never says so or says what to do on fallback

**Affected scope:** File 1 (no change), file 5's Step 2 bullet; Technical Plan "Waves" (line 176) and "Fallbacks" (line 180).

**Finding:** "at most one lens whose role puts `agy` first in a wave" is a rule the lead must evaluate *before* launching, but nothing tells the lead how to know that. It needs: read `models.json` `lenses[<persona>]` → `roles[<role>][0].agent`. That is a mechanical derivation, but it is not stated, and the skill text is what the lead follows: an implementer will either hardcode "`design_critic` and `codebase_details` never share a wave" (fine today, wrong after any `models.json` edit — and the plan explicitly says a model swap applies to both modes) or invent a resolution step.

Two follow-on decisions are also open: (a) if an agy-first lens would fall back to Cursor because of the quota floor or `agy: busy`, may it share its wave with another agy-first lens (the design forbids only two `agy` runs at once, but the rule as written forbids two agy-first lenses regardless); (b) `-From 2` reruns change the resulting agent, so the wave rule applied to a rerun is undefined.

**Guidance:** Add one sentence to file 5: "A lens is `agy`-first when the first candidate of its role in `models.json` `lenses` has `agent: agy`; today `design_critic` and `codebase_details` share `judge-c`. Two `agy`-first lenses never enter the same wave, even if one of them may fall back." Say that reruns with `-From 2` are launched one at a time.

---

### 5. Major — No format for `.not-run.md`, yet the brief's `## Lens Runs` note must carry "the `.not-run.md` reason"

**Affected scope:** File 5 (Step 2 bullet); Technical Plan "Failures" (line 179) and "The brief" (line 191).

**Finding:** The lead writes `r<k>/<persona>.not-run.md` "with the reason", and later reads "the `.not-run.md` reason" to fill the note column. Nothing states the file's shape, so the writer of the stub and the reader of the stub are two different passes over unspecified text. Existence-only semantics work for resume, but the brief's table needs an extractable reason: a stub with no fixed first line forces the lead to summarise arbitrary Markdown, and a stub that is prose will not round-trip.

**Guidance:** Fix the shape, e.g. four plain lines: `lens: <persona>`, `round: <k>`, `run id: <bs-…>`, `reason: <error string from the summary>` — and say the brief's note column is the `reason:` value verbatim.

---

### 6. Major — Missing tests for the paths that carry most of the risk

**Affected scope:** File 3 test bullets (lines 336–342); Verification Plan (line 411).

**Finding:** The Standard requires specific happy-path and edge-case tests per changed file. Three cases the plan's own design makes load-bearing are untested:

* **Cursor brainstorm report body.** Five of the seven lenses resolve to Cursor roles; the only `reviewFile`-body test is the `agy` one. The Cursor path exercises a different branch (`$body = $finalText`, no `findings` property, and a `result.json` probe that a read-only run cannot satisfy) and it is the path that can produce `ok: true` with a null report file (finding 1).
* **`-Profile council -Mode review|brainstorm`.** `council` is read-only but not `review`; the plan's "non-review profiles ignore `-Mode review`" and "`-Profile review` runs only" summary rule should be asserted once, because the summary `mode` key and the schema choice both hang off `$isReview`, not `$Mode`.
* **The `.not-run.md` / report-presence contract.** Nothing tests that a failed brainstorm run leaves no report file, which is the assertion that would have caught finding 1.

**Guidance:** Add: a Cursor `-Mode brainstorm` run whose `reviewFile` body is the reviewer's raw text (no `## Verdict:`, no `## Paraphrase`); a `-Profile council -Mode review` run whose summary has no `mode` key; and, for the empty-report case, `reviewFile` null plus the exact `error` string.

---

### 7. Major — Resume reruns reuse the crashed run's worktree, so "lenses read the repo at `HEAD`" silently degrades

**Affected scope:** Technical Plan "Resume" (line 197) and CUJ 3 ("their runs from the old session are gone"); file 5's Resume bullet.

**Finding:** Resume reruns a missing lens under the *same* run id (`bs-<name>-r<k>-<code>`), which is what makes the id scheme work. But `delegate.ps1` reuses an existing worktree rather than recreating it (`if (-not (Test-Path $wt))` at line 1053) and, on reuse, reads the persisted `.xagent/base.sha` (lines 1087–1092) instead of re-resolving `HEAD`. A lens whose process died mid-run leaves `<TaskId>-<cursor|agy>` behind, because `-Cleanup` only runs on runs that completed. The resumed lens therefore reads the worktree's old commit and reports a stale `baseSha` — while the design states lens runs read `HEAD` and that a round's reports are all against the same base. CUJ 3's premise ("their runs from the old session are gone") is true of processes only.

**Guidance:** State the step: before rerunning a missing lens on resume, run `delegate.ps1 -Cleanup -Profile review -Repo <repo> -TaskId <that run id>` (it removes every `<TaskId>-<label>` read-only worktree and is a no-op when there is none), then launch. Also note that `-Cleanup` refuses a worktree with tracked changes, so the skill should report that rather than proceed.

---

### 8. Major — The `## Lens Runs` table is the round's record of truth, but nothing says when it is written relative to the brief

**Affected scope:** Technical Plan "The brief" (lines 190–193); Resume rule; file 5's Step 2/Step 4 bullets.

**Finding:** Resume asks "does the brief's `## Lens Runs` lack round `<k>`" — a fine sentinel only if the table is written exactly once, atomically, when the round is synthesized, and never by the launch step. The plan does say the lead writes `lenses.txt` before launching and that the table lists "what was launched", which invites writing the table at launch time (so a crashed round already has its row, and resume never synthesizes). It also does not say what happens to earlier rounds' rows when the brief is rewritten in a later round (rewritten from scratch vs appended), which changes whether round 1's rows survive.

**Guidance:** One sentence: "`## Lens Runs` rows for round `<k>` are appended only by the synthesis step, together with that round's findings; a round with no row is by definition not synthesized. Earlier rounds' rows are preserved verbatim." That makes the resume sentinel well defined and prevents the implementer from choosing launch-time bookkeeping.

---

### 9. Minor/Major — The lead's brief-approval commit is specified as two commands with no failure handling

**Affected scope:** File 5's Step 4 bullet (line 360) and file 6's "Starting from a brief" (line 372).

**Finding:** Both places give `git -C <repo> add -- docs/briefs/<name>.md` then `git -C <repo> commit -m "docs: brief <name>" -- docs/briefs/<name>.md`, and nothing else. Three concrete decisions are left open: what to do when the commit fails (hook, identity not configured, index.lock from a concurrent sandbox run); whether a `docs/briefs/` directory that is gitignored in the target repo should abort or warn; and whether `feature`'s copy-to-branch step should tolerate the commit having been made in the same stage as `new` (a dirty tree would make `feature.ps1 new` refuse, but the copy happens after `new`, so ordering is correct — say so, because the reverse ordering silently breaks `new`).

**Guidance:** Add: "Run the copy-and-commit only after `feature.ps1 new` has succeeded on a clean tree. On a non-zero exit from either command, show the command's stderr, leave the brief where it is, and continue the stage without the committed copy (the local `.xagent/` copy is then the brief of record)." One sentence each suffices.

---

### 10. Nit — "today lines …" anchors drift under the implementer's own edit

**Affected scope:** File 1 (lines 318–327); file 4 ("today line 72").

**Finding:** Every anchor in file 1 is a current line number in the very file being edited, and the new parameter block, the help line and the early checks all shift those numbers. A worker who applies bullets in the listed order and re-checks numbers will be off by the lines it just added. It is survivable (the text also quotes the surrounding code), but it is avoidable friction on the one code change in the plan.

**Guidance:** Anchor on content as well as number, e.g. "the `if ($isReview)` block that resolves `$stdFile`" and "the `$parts` array that begins with `(Get-Content -Raw -LiteralPath $personaFile)`". Cheap to add; removes the only place in the plan where the implementer must search rather than jump.

---

### 11. Nit — `concept.md`'s internal structure is unspecified while its exact content is prescribed

**Affected scope:** Technical Plan "The concept file" (lines 151–157); file 5's Step 2 bullet.

**Finding:** Four content items are fixed (hypothesis, constraints, "Decided so far", GoldfishContext list) but no headings, ordering, or whether the hypothesis is first line or a labelled field. The personas read the concept as free text under delegate's `# Feature concept (...)` heading, so headings are cosmetic — but two rounds written with different shapes make a brief harder to reconcile, and the `-TargetFile` note ("copied beside the task file") assumes the lead knows the file is the *only* thing the lens reads.

**Guidance:** Give a five-line skeleton (`# <name>`, `## Hypothesis`, `## Constraints and boundaries`, `## Decided so far` (round 2+), `## GoldfishContext (read-only):`) and say the file is the whole of what the lens is told about the idea.

---

### 12. Nit — Resume's "highest `<k>`" does not say numeric ordering

**Affected scope:** Resume (line 197).

**Finding:** `r10` sorts before `r2` as a string. With `-r<k>` ids already reaching 41 of 49 characters, round counts above 9 are unlikely but not excluded, and the failure mode (resume silently continues on round 9 after round 10) is invisible.

**Guidance:** Say "the folder whose name matches `^r\d+$` with the largest integer".

---

### Overall assessment

The plan is close: the file boundary, the phasing and the `delegate.ps1` edits are implementable as written. It does not yet pass the zero-decision rule, because the two pieces that make the round survive a crashed session — the report-presence contract on the `delegate.ps1` side (finding 1) and the resume state machine on the skill side (finding 2) — are both specified in terms that admit two incompatible implementations. Fixing those two, plus the cross-phase literals in finding 3, would leave findings 4–9 as wording additions of one to three sentences each rather than design work.
