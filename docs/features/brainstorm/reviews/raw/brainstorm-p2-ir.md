<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
I'll read the task file first.

I read the task file, the plan, the locked design, the round-1 review, and the code and tests the plan points at (`delegate.ps1`, `DelegateLaunch.Tests.ps1`, both fixtures, `models.json`, `stages/design.md`, `skills/feature/SKILL.md`, `bench.py`, `docs/HANDOFF.md`, `docs/test-plan.md`, `README.md`).

# Plan review round 2: `docs/features/brainstorm/plan.md`

**Verdict: no blockers.** Order and file boundaries hold, the phase split is legal, and the round-1 fixes B1, B2, M1, M2 and M4 are actually in the text. The remaining problems are verification holes: several design files are carried by tasks whose acceptance command cannot tell whether they were done at all. Five Major, five Nit.

## Order, boundaries, phasing

Phase 1's two tasks are file-disjoint (`skills/delegate/*` vs `skills/feature/{SKILL.md,stages/design.md}`) and neither depends on the other, which matches Order item 3 ("independent of 1–2"). Phase 2 depends on `delegate-mode` for the command line, phase 3 on `brainstorm-skill` and `feature-text`. Every task's files sit inside the standard's allowlist form, the one deviation (adding `tests/fixtures/fake-cursor/index.js` to `delegate-mode`) is declared in the summary with its reason, and each phase leaves the tree buildable with its own `Test:`. The `brainstorm mode` Describe can in fact reuse `Invoke-AgyCase`, `Get-AgyEnv` and `$script:AgyRepo` from the `agy candidates` Describe: the file-level `BeforeAll` re-defines every function found anywhere in the file's AST (`skills/delegate/tests/DelegateLaunch.Tests.ps1:466-471`), and the `$script:` state those helpers read is file-scoped. That part of B2 is sound.

## Findings

### 1. Major — `delegate-mode` (plan.md:18, design file 4) carries `skills/delegate/SKILL.md` with no verification at all

**Severity:** Major
**Affected scope:** task `delegate-mode`; `skills/delegate/SKILL.md`; design file 4

The task's acceptance command is Pester-only (`Filter.FullName = @("brainstorm mode*", "delegate parameter sets*", "unsandboxed delegate*", "agy candidates*")`). No test in `DelegateLaunch.Tests.ps1` reads `SKILL.md`, so a worker can implement the script, schema and fixtures, skip the three SKILL.md edits (the `-Mode` row after `-Standard`, `mode` in the summary key list at today's line 72, and the sentence naming `brainstorm` as the caller), and still report green. The same is true of the `-Mode` comment-based help line and example, also in design file 1. Phase 3 does not recover this; its file list does not include `skills/delegate/SKILL.md`.

**Guidance:** add the same cheap text checks `feature-text` already uses. Concretely: `.Contains('-Mode')` and `.Contains('brainstorm')` in `skills/delegate/SKILL.md`, plus a check that the summary key list line contains `mode` (for example `Get-Content "skills/delegate/SKILL.md" | Where-Object { $_ -match 'reviewFile.*changes' }` matching `mode`, or simply asserting the exact literal `mode` inside the key-list paragraph). If you would rather not add prose checks, say in the brief that those edits are prose and name the phase that will catch them — right now nothing does.

### 2. Major — `docs-report` (plan.md:42): two of its eleven assertions already pass before any edit

**Severity:** Major
**Affected scope:** task `docs-report`; `docs/test-plan.md`; `docs/HANDOFF.md`

`docs/test-plan.md` already contains `CUJ 4` (`docs/test-plan.md:45`, "container denial is covered by the Sandbox-tagged test 'agy in the sandbox' (CUJ 4)"), and `docs/HANDOFF.md` already contains `egm-lite` (`docs/HANDOFF.md:65` and `:66`). So the checks "test-plan.md: missing CUJ 4" and "HANDOFF.md: missing egm-lite" prove nothing: a worker can leave the new `brainstorm` section and the rewritten `egm-lite` next-item out and still pass. The one strong HANDOFF assertion is the absence check for `Next feature: a brainstorm stage`, which is fine.

**Guidance:** assert on strings that exist only after the edit. For the test plan, a phrase from the new section (for example the section heading `brainstorm`, or a literal like `routing check` next to it) — and if `brainstorm` alone is too weak because the word appears elsewhere, use a distinctive phrase the brief already fixes, such as the CUJ list `CUJ 1-4`. For HANDOFF, assert the new next-item wording (for example that `egm-lite` appears on a line that also contains `brainstorm`) rather than plain presence.

### 3. Major — `feature-text` (plan.md:20): two of its four sub-changes are not provable by its test

**Severity:** Major
**Affected scope:** task `feature-text`; `skills/feature/stages/design.md`; `skills/feature/SKILL.md`

Design file 6 has three parts in `stages/design.md`: the "Name and create" listing, the new "Starting from a brief" section, and the "Draft" project-mark difference. The test checks `Contains('docs/briefs/')` and `Contains('.xagent/brainstorm/')`, both of which the new section alone satisfies, so the "Name and create → list both folders and propose a matching brief's `Name:`" change can be skipped entirely. Same shape in design file 7: the test checks `Contains('(that is the brainstorm skill)')` and `Contains('brainstorm an idea for X')`, and both are satisfied by the frontmatter sentence design file 7 also adds — so the `Must not fire` table row can be skipped. This is the same defect round 1's M3 named, only narrowed: the added `Contains` checks were not chosen to discriminate.

**Guidance:** pick strings that only the missing edit can produce, for example `Contains('propose that brief's Name:')` (or whatever exact wording the brief pins for the name scan) and, for the router, a check against the table region only — for example `(Get-Content "skills/feature/SKILL.md" | Where-Object { $_ -match 'Must not fire' }).Contains('brainstorm an idea for X')`, which the description line cannot satisfy.

### 4. Major — `brainstorm-skill` (plan.md:30-32): a stub skill can pass

**Severity:** Major
**Affected scope:** task `brainstorm-skill`; `skills/brainstorm/SKILL.md`; design file 5

The acceptance list is fourteen `Contains` checks plus the `disable-model-invocation` absence check. It never checks the frontmatter description, which design file 5 quotes verbatim and which is the whole of G1 — a paraphrased or truncated description passes. It never checks `Status: Draft`, though the brief itself pins both literal lines ("`Status: Draft` / `Status: Approved`"). It never checks that the file actually points at the vendored text (`<egm dir>/skills/egm-brainstorm/SKILL.md`) or at `docs/briefs/<name>.md`, both of which the design gives as literals. A file with the launch line, a `lenses.txt` mention and a resume paragraph would go green while omitting most of Step 2 and the handoff. This task has no Pester and no other gate until the manual live trial at sign-off, three phases later.

**Guidance:** add the literals the design already fixes: the description's first and last sentences, `Status: Draft`, `skills/egm-brainstorm/SKILL.md` (or `<egm dir>/skills/egm-brainstorm/SKILL.md`), and `docs/briefs/<name>.md`. Those are cheap and discriminate against a stub.

### 5. Major — no test proves the brainstorm outer prompt, and none proves the timeout/non-zero rule

**Severity:** Major
**Affected scope:** task `delegate-mode`; `delegate.ps1:1130-1132`; design file 1's outer-prompt bullet

Design file 1 changes the outer prompt (the "feature concept" sentence with `$targetNote`, the "full brainstorm report as your final message" sentence, the `agy` file-tools sentence still appended). That prompt is the only thing that tells the model to emit a brainstorm report, and the eight test cases listed never read it. The prompt is trivially assertable: `delegate.ps1:1151` writes it to `<logs>.prompt.txt`, and `DelegateLaunch.Tests.ps1:2354` already reads prompt files; for Cursor it is also the last element of `FAKE_CURSOR_ARGS_FILE`.

The second hole is the rule at plan.md:18 "a timed-out or non-zero-exit brainstorm run keeps today's summary with no new error". No case covers it, so a worker that computes `$brainstormEmptyError` without the `-not $timedOut -and $exitCode -eq 0` guards still passes every listed test, and a timed-out brainstorm would then report `error: "brainstorm: empty report"` instead of the timeout — exactly the relabelling M1 was raised to prevent.

**Guidance:** add one assertion on `.prompt.txt` for `a feature concept` and `full brainstorm report`, and one case that a failing or timed-out brainstorm run leaves `timedOut: true` / its existing `cliStatus` with no `brainstorm: empty report` in `error`.

### 6. Nit — the `reviewFile` header line in brainstorm mode is undecided

**Severity:** Nit
**Affected scope:** `delegate.ps1:1394-1410`; plan.md:18 ("its reviewFile body is `## Fake brainstorm report`")

Today's write is `Set-Content -Value "<!-- persona: $Persona | agent: $Agent | model: $Model -->`n$body"`. The plan says the brainstom body is the report text and skips the `## Verdict` rewrite, but never says whether the persona comment stays. If it stays (matching today's format, and the persona/agent/model metadata is still useful in `r<k>/<persona>.md`), a test written as exact equality against `## Fake cursor brainstorm` fails; if it is dropped, the file format silently diverges between modes. State one.

**Guidance:** say "the `<!-- persona: … -->` first line stays; the report text follows it, and the test matches on the report text (`-Match '## Fake brainstorm report'`, as the review test does at line 2327), not on whole-file equality".

### 7. Nit — `-Mode review` with a non-review profile is undefined

**Severity:** Nit
**Affected scope:** `delegate.ps1` early checks; plan.md:18

The brief defines failure only for `-Mode brainstorm` on a non-review profile. It does not say what `-Profile code -Mode review` does. The design says non-review profiles ignore `-Mode`, so the answer is probably "ignore", but an implementer may just as reasonably write `if ($PSBoundParameters.ContainsKey('Mode') -and -not $isReview) { Fail ... }`, which is a different observable behaviour (and a different set of refusal tests). One clause fixes it.

### 8. Nit — nothing proves `brainstorm.schema.json`'s content

**Severity:** Nit
**Affected scope:** task `delegate-mode`; `skills/delegate/brainstorm.schema.json` (design file 2)

The `agy` test asserts that `--json-schema` points at `.xagent/brainstorm.schema.json` and that the body comes out right, but the fake ignores the schema, so a schema without `"required": ["report"]` (or with a different property name) passes. The review test already sets the precedent of comparing the copied file to the source by SHA256 (`DelegateLaunch.Tests.ps1:2331-2334`); the same two lines here would pin design file 2's JSON byte-for-byte.

### 9. Nit — two docs go stale and neither is in any task's file list

**Severity:** Nit
**Affected scope:** `skills/delegate/personas/README.md:22`; `docs/test-plan.md:191`

`personas/README.md:22` states "The script passes `Mode: REVIEW`, the standard … and the target document" — false for `-Mode brainstorm` after this feature. `docs/test-plan.md:191` states "All read-only agy runs now use a schema (`review.schema.json` / `council.schema.json`)" — missing `brainstorm.schema.json`. The second file is already inside `docs-report`'s boundary, so that one is nearly free; the first is outside every allowlist, which is fine, but say so deliberately rather than leaving a worker to notice an inaccuracy it is not allowed to fix.

### 10. Nit — two fixture/role details left to the implementer

**Severity:** Nit
**Affected scope:** `tests/fixtures/fake-agy/fake-agy.ps1`; the Cursor cases in the new Describe

(a) `fake-agy.ps1` already branches on `FAKE_AGY_RESULT` values (`fail`, `denied-empty`, `error-status`) before the default reply (`fake-agy.ps1:36-56`). The new "`--json-schema` names `brainstorm.schema.json`" branch and the new `empty-report` value need a stated precedence relative to those, or an implementer can order them so that `empty-report` wins or loses unpredictably. (b) The Cursor brainstorm cases are told to pass `-NoSandbox` and `FAKE_CURSOR_ARGS_FILE` but not how a role is resolved; without `-Model` or a test models file they resolve `zoom_out → judge-a → grok-4.7-medium` through the production `models.json` and rely on the fake's default model list. The existing review tests avoid this by passing `-Model` (`DelegateLaunch.Tests.ps1:861`). Passing `-Model composer-2.5` (or a `$TestDrive` models file) would keep the new cases off production config.

---

## Round-1 items, re-checked

B1 (fake Cursor cannot return Markdown) is fixed and the deviation is declared. B2 (placement, helpers, skip wiring) is fixed and, as checked above, technically sound. M1 (`brainstorm: empty report` in the error chain and `$runOk`, clean-exit only) is fixed in the brief, though finding 5 shows the guard itself is untested. M2 (host verification of `delegate-mode`) is fixed in the summary and matches `feature.ps1 -OnHost`'s existing `-Quote` requirement (`skills/feature/scripts/feature.ps1:2964-3005`). M3 (weak text checks) is only partly fixed: findings 1–4 are the residue. M4 (file 4 back in step 1) is fixed.
