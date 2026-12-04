<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Reading the task file and following its reviewer instructions.


## What this proposes

The plan finishes **model-roles** in five phases. Phase 3’s **agy-quota-stop** task (after **agy-launch**) implements the 2026-12-04 D5 change: when an `agy` run has already launched and then fails, `delegate.ps1` re-reads `agy usage` and, if a quota floor is hit, ends the run with `ok: false`, a top-level `error` of `quota stop: …`, and a matching `fallbacks` entry—without launching another candidate in the same invocation. It also tightens `ok` for `agy` so non-`SUCCESS` `cliStatus` counts as failure. Tests extend `fake-agy.ps1` and the existing `agy candidates` Describe with five scenarios. Phase 5’s **skill-docs** task adds a closing paragraph: a summary `error` starting with `quota stop:` is neither a usage-limit nor a problem stop; the lead retries the same command once, and the retry’s pre-check skips `agy` so the next candidate can run.

## How the existing system works, per this document

`delegate.ps1` resolves a role into ordered candidates, skips each with a logged reason before launch (including `Get-DelegateAgyPrecheckSkip` with `Get-AgyUsage` / `Test-AgyQuotaFloor`), acquires the `xagent.agy` mutex for `agy`, runs one candidate, then parses stdout and builds a summary. Today `ok` ignores `cliStatus` for both agents; any launch failure ends the run without trying the next candidate in the loop (the loop only picks the first non-skipped candidate). **agy-launch** (merged) handles pre-launch skips and launch but defers post-failure quota classification to **agy-quota-stop**. The locked design (G6, D2, D5 amended) matches: pre-launch quota → skip and next candidate; post-launch quota → `quota stop` on this run, then lead retry with pre-check skip.

---

### Findings

**1. Severity:** Major  
**Affected scope:** **agy-quota-stop** — Tests (1)–(2), “exactly one `-p` line (no second launch)”  
**Discrepancy description & rationale:** The plan proves “no second launch” only on the **`solo`** role, which has a single `agy` candidate. One `-p` line would still pass if the implementation incorrectly continued the candidate loop when a later candidate exists (the bug the 2026-12-04 amendment removed). A worker can satisfy the written tests without implementing “never run another candidate after launch” when `agy` plus a fallback (e.g. `cursor`) are configured. The brief should require at least one test with **two candidates** (e.g. `agy` then `cursor`) and assert the second agent never launches (log, summary `agent`/`model`, and no extra launcher activity)—not only a single-candidate role.

**2. Severity:** Major  
**Affected scope:** **agy-quota-stop** — “manual `-Model` path” vs. test list (1)–(5)  
**Discrepancy description & rationale:** The task text requires post-failure quota handling for both the role path and **manual `-Agent agy -Model` (debug)**, but all listed tests are in the role path via `-Role` / default persona resolution. **agy-launch** already documents that the manual path skips offered/quota **pre-checks**; post-failure usage is new and easy to wire only on the role branch. Without an explicit test (failure + `FAKE_AGY_USAGE_AFTER_FILE` + `quota stop` on `-Agent agy -Model … -NoSandbox`), a worker can omit manual-path behavior and still pass the phase test filter.

**3. Severity:** Major  
**Affected scope:** **skill-docs** — last paragraph, “delegate SKILL.md's failed-runs text”  
**Discrepancy description & rationale:** The plan points authors at **failed-runs text** in `skills/delegate/SKILL.md`, but that file has no **Failed delegate.ps1 runs** section (unlike `skills/feature/SKILL.md`). Retry guidance lives in a bullet around the `ok` / `error` / `sandbox:` discussion (~line 227). A worker who only searches for “failed-runs” may miss the place that must carve out `quota stop:` from the generic “retry once unless `sandbox:`” rule. The task should name the **exact anchor** (section heading or the `ok` is false bullet), in the same spirit as naming `feature` SKILL’s **Failed delegate.ps1 runs** section.

**4. Severity:** Major  
**Affected scope:** **skill-docs** — last paragraph vs. `skills/feature/SKILL.md` **Failed delegate.ps1 runs**  
**Discrepancy description & rationale:** That section treats a **usage-limit message in `error`** as an immediate problem stop with no retry. The amendment says `quota stop:` is **not** a usage limit and **should** get one retry. The new paragraph tells the author what to say but does not explicitly require **reconciling** the existing usage-limit sentence so `error` starting with `quota stop:` is excluded. Without that, a worker can add the new prose in one place and leave contradictory instructions in the same section.

**5. Severity:** Nit  
**Affected scope:** **agy-quota-stop** — floors / `Test-AgyQuotaFloor`  
**Discrepancy description & rationale:** The brief says to use the same floors as pre-check and names `Get-DelegateAgyRetrySec` and `Get-DelegateAgyPrecheckSkip`, but not **`Get-DelegateAgyFloor`** (already used inside pre-check). A worker can infer this from `delegate.ps1`; naming it avoids a redundant hunt.

**6. Severity:** Nit  
**Affected scope:** **agy-quota-stop** — `FAKE_AGY_USAGE_AFTER_FILE`, `Get-AgyEnv` / `AgySavedEnv`  
**Discrepancy description & rationale:** The plan adds an env var on `fake-agy.ps1` but does not say to register it in the Describe’s saved-env list and `Get-AgyEnv` defaults (pattern at `DelegateLaunch.Tests.ps1` ~1958–1961). Omitting cleanup is unlikely to break tests but is inconsistent with surrounding harness hygiene.

**7. Severity:** Nit  
**Affected scope:** **agy-quota-stop** — post-failure `quota: unknown (...)`  
**Discrepancy description & rationale:** Implementation text covers `sandboxNotes` for unknown after failure, but the five listed tests do not include a case for failure + unknown usage on re-check. Not required for the amended design’s main path, but the brief promises that branch without a test anchor; a worker might skip it or implement it without verification.

**8. Severity:** Nit  
**Affected scope:** **agy-quota-stop** — test (5) “log order”  
**Discrepancy description & rationale:** Test (5) says to check that a successful run never calls usage after the `-p` line. `Read-FakeAgyLog` counts `usage` invocations but does not enforce order relative to `-p`. The plan could ask to assert `usage` count stays **1** (precheck only) on success, matching the existing successful-launch test pattern (~2318–2320), which is clearer than “log order” alone.

---

**Summary:** The **agy-quota-stop** brief aligns well with the amended design on failure predicates, `quota stop` shaping, no usage after success or Cursor runs, and the fake’s two-phase usage file. The largest worker-risk gaps are **tests that do not force “no in-run fallback” when a second candidate exists** and **no manual-path test** despite the implementation requirement. **skill-docs**’ amendment paragraph is substantively right but needs **clearer placement hooks** in delegate SKILL and an explicit **non-contradiction** edit in feature SKILL’s usage-limit rule.
