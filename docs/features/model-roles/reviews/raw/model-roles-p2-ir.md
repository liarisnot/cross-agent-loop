<!-- persona: implementation_readiness | agent: cursor | model: deepseek-v41-flash-1017-medium -->
I'll read the task file first.

Let me check for stale references to the old relaunch behaviour and the docs test coverage.

Let me verify a few specific claims in the skill text before writing findings.

I read the task file, the locked design (`docs/designs/model-roles.md`, D2/D5 as amended), and the current code the two tasks will change (`delegate.ps1` around the candidate loop, parse, summary and finally; `fake-agy.ps1`; the `agy candidates` Describe including its helpers). Report follows.

---

# Implementation Readiness Review: `model-roles` plan, round 2 (agy-quota-stop, skill-docs)

**Scope reviewed:** `agy-quota-stop` (phase 3) and the amended `skill-docs` paragraph (phase 5). Other tasks ignored as instructed.

**Verdict:** the agy-quota-stop brief is close to executable — the classification rule, the reason strings, the "no second launch" rule and the fixture switch are all pinned. What is *not* pinned is how the quota stop is delivered into the summary (exit code and whether the full summary survives), and the fixture plumbing in the tests can write over a tracked fixture and poison later tests. The skill-docs paragraph is specified as prose but nothing in the task's own test proves it was written, and the clarification is landing in only two of the four files that carry the contradicting rule.

---

### 1. Severity: Major
**Affected scope:** agy-quota-stop brief (`plan.md` phase 3, "**agy-quota-stop.**"), `delegate.ps1` parse block (~`1240`–`1261`) and summary (`1320`–`1321`), test (1), (2), (4).

**Finding & Guidance.** The brief says the run "ends with `ok: false` and `error 'quota stop: …'`" and that the stop is appended to `fallbacks`, but never says *how* the run ends. Two mechanisms exist in this file and they are not equivalent:

- add `$summaryOut['error']` and let `Out-Summary` (`delegate.ps1:156`) emit the full summary and `exit 0` — which is what today's ordinary agy failure does (the existing test at `DelegateLaunch.Tests.ps1:2372` asserts `ExitCode 0` with `ok: false` and `error` null);
- call `Fail` (`157`), which emits only `ok/error` plus extras and `exit 1`.

The difference is observable: a `Fail`-based stop drops `worktree`, `usage`, `reviewFile` and `candidate` from the summary (test (1) asserts `candidate` is still the agy index, so the worker would have to start stuffing extras into `Fail`), and — because `Fail` is called from inside the outer `try` that owns the `xagent.agy` mutex (see the existing `Fail 'agy: busy'` at `850`) — it can leave the mutex abandoned immediately before the lead's retry, which then logs `agy lock was abandoned by a dead run` and takes the abandoned path instead of a real lock.

The implementer must not choose this. Add one sentence: *"Add `error` to `$summaryOut` (the map has no `error` key today; add it only for a quota stop) and let `Out-Summary` exit 0, as an ordinary agy failure does — do not call `Fail`, so the full summary and the `finally` mutex release are kept."* Also state the expected `exitCode` in tests (1)/(2)/(4) so the assertion is fixed rather than invented.

### 2. Severity: Major
**Affected scope:** agy-quota-stop fixture paragraph and tests (1)–(3); `DelegateLaunch.Tests.ps1` `BeforeAll` (`1917`–`1918`) and `Get-AgyEnv` (`2000`–`2010`).

**Finding & Guidance.** `FAKE_AGY_USAGE_AFTER_FILE` is specified to "copy that file over `FAKE_AGY_USAGE_FILE`". The Describe's default `FAKE_AGY_USAGE_FILE` is the **tracked repo fixture** `skills/delegate/tests/fixtures/agy-usage/usage.txt` (`1917`–`1918`), and the task's file allowlist does not include `fixtures/agy-usage/`. A worker following the brief literally makes the fake overwrite a tracked fixture inside its own worktree on every `-p` run. Consequences: `git status` in the worktree shows an out-of-scope change for the task's own `verify`; and every later `It` in the Describe that runs agy — including the existing `ends an ordinary agy failure…` (`2366`) — then sees the low-quota file, so that test's ordinary failure becomes a quota stop with an `error` field and goes red.

Pin the setup: *"In tests (1)–(3), create both usage files in `$TestDrive` with the existing `Write-AgyUsageFile` helper (`2018`) and pass both through `-Override` (`FAKE_AGY_USAGE_FILE`, `FAKE_AGY_USAGE_AFTER_FILE`); never point either at `fixtures/agy-usage/`, and reset the log per case with `Reset-FakeAgyLog`."* Also say the existing ordinary-failure test must stay green unchanged and now exercises the re-check (its agy `usage` count goes from 1 to 2, no `error` added).

### 3. Severity: Major
**Affected scope:** skill-docs, the new closing paragraph; its Test command.

**Finding & Guidance.** The re-plan's only behavioural text change — "a summary with `error` starting `quota stop:` is not a usage limit and not a problem stop; retry once with the same command" — is unverified by the task's test. The embedded command checks `-Role`/`-From`/`-AgyLogin`/`-AgyLogout`/`models.json`/`read-only` in delegate SKILL.md, `-Seat a` in feature SKILL.md, `-From 2` in design-review.md, the banned model ids, `-Model <id>` lines, the old agy ban and `Get-ReviewRunModel`. Nothing checks the new sentence, so a worker can omit it and the phase test still passes — exactly the gap the standard calls a Test Plan omission.

Add to the `$need` list (or a `$bad +=` check): `quota stop` present in both `skills/delegate/SKILL.md` and `skills/feature/SKILL.md`, and ideally a check that the `feature` SKILL.md section still routes a `quota stop:` summary to *retry*, e.g. assert the text near `Failed delegate.ps1 runs` does **not** match `quota stop[^\r\n]*problem stop`.

### 4. Severity: Major
**Affected scope:** skill-docs last paragraph; `skills/feature/stages/design-review.md` (`29`, `86`), `skills/feature/stages/signoff.md` (`60`, `72`) — all already in the task's Files list.

**Finding & Guidance.** The clarification is directed at delegate SKILL.md and feature SKILL.md only. But the two stage files that a lead actually reads while a Gemini lens (judge-c / council-c) is running each restate the old rule locally: design-review.md line 29 ends "A usage-limit message is a problem stop at once", and line 86 plus signoff.md lines 60 and 72 repeat it for the lens ladders. A `quota stop:` error sits in those paragraphs' blind spot, so the most likely reader still makes the false problem stop the amendment exists to prevent. Since both files are being edited anyway (the ladder rewrite to `-From 2`), add: *"one clause in design-review.md's failed-reviewer text and signoff.md's failed-run text: a `quota stop:` error is retried once with the same command (the retry skips agy), not a usage limit."*

### 5. Severity: Nit
**Affected scope:** skill-docs, delegate SKILL.md target location.

The brief names "delegate SKILL.md's failed-runs text". That file has no such section; the retry rule is the last bullet of **Rules** at line 227. Name it (`## Rules`, the "If `ok` is false" bullet) so the paragraph lands where a lead looks.

### 6. Severity: Nit
**Affected scope:** skill-docs, the sentence "the retry's pre-check skips agy and runs the next candidate".

Read literally this is false in two reachable cases: a manual `-Agent agy -Model … -NoSandbox` run performs no pre-check at all (the existing test at `2417`–`2435` asserts `usage` count 0), so its retry re-runs agy and stops again; and a role whose only candidate is agy has no next candidate. In the real D1 file judge-c and council-c both have a Cursor second candidate, so the sentence is true for the shipped config — but say how to qualify it (e.g. "when the run used a role with a later candidate") rather than shipping an unconditional claim.

### 7. Severity: Nit
**Affected scope:** test (5), "check the log order"; `Read-FakeAgyLog` (`2039`–`2052`).

`Read-FakeAgyLog` returns counters (`launches`, `models`, `usage`) and throws the ordering away, so "check the log order" cannot be implemented as written. Say to extend the helper with an ordered event list (e.g. `events = @('models','usage','-p')`) or to read `FAKE_AGY_LOG` lines directly; a successful agy run must read `models, usage, -p` and nothing after.

### 8. Severity: Nit
**Affected scope:** agy-quota-stop, the `sandboxNotes` line for the unknown case.

`'agy usage after failure: <reason>'` with the full `Test-AgyQuotaFloor` reason produces `agy usage after failure: quota: unknown (…)` — a doubled prefix. If that is not intended, say to strip the leading `quota: ` (or restate the line as `agy usage after failure: unknown (…)`). Either way, state the exact expected string so the test assertion is not invented.
