<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Spot-checking repo context for terms the design references but may not define for a naive reader.
## What this proposes

The document adds **`light-cycle`**, a third Claude Code skill alongside `feature` and `delegate`, for small bug fixes and refactors that need planning and review but not a full design doc. One **cycle** is: the lead writes a checklist and machine-readable file list; a cross-family goldfish reviews the checklist (up to two rounds); the user approves once; a sandboxed Cursor worker implements on `fix/<name>` while the user stays on `main`; another cross-family goldfish reviews the diff; the lead checks checklist compliance; sandbox tests run; and **`light-cycle.ps1 merge`** merges into `main` only if **`cycle.json`** proves every step happened on the final commits (hashes, families, verdicts, file envelope, caps, no guard paths). State and evidence are script-owned; a new **`WorkGuard.psm1`** shares collision checks and merge-with-abort with **`feature.ps1`**.

## How the existing system works, per this document

**`delegate.ps1`** runs one non-Claude agent per call (worker, review goldfish, sandbox test via **`-SandboxRun`**) in isolated worktrees and prints JSON summaries, but does not require pre-worker review, recorded user approval, or a enforced merge policy. **`feature.ps1`** drives larger work through multiple gates, multi-lens design review, planning, and phased builds, and only **`finish`** merges to **`main`** with recorded evidence—but that path is heavy for tiny changes. Vendored **`egm-lite`** inspired checklist and diff-review shape but is not routed here (optional review, Claude goldfish, no sandbox merge). The gap is a **guarded, lower-cost path** with mandatory cross-family review, one approval, sandbox-only tests, and merge refusals backed by **`cycle.json`** rather than lead memory.

---

### Findings

**1. Severity:** Major  
**Affected Scope:** Guarded merge §7 vs `files.json` envelope / Decisions (CHANGELOG)  
**Discrepancy Description & Rationale:** Merge check **7** requires **`CHANGELOG.md` to have changed whenever the repo has that file**, but check **6** only allows **`CHANGELOG.md`** in the diff when **`envelope.changelog` is on**. If the lead sets **`changelog: false`** (allowed by schema and Cycle files), the worker cannot legally touch **`CHANGELOG.md`**, yet merge can still fail check 7—or the author must always list **`CHANGELOG.md` in `primary`**, which the document does not state. The brainstorm carryover expects an **`[Unreleased]`** entry every cycle, but the relationship between **`envelope.changelog`** and check 7 is never spelled out.

**2. Severity:** Major  
**Affected Scope:** Implementation plan §5 (`test` `-TimeoutSec 900`) vs Caps table (worker `-TimeoutSec 1200`)  
**Discrepancy Description & Rationale:** The **Caps** table sets worker timeout to **1200** seconds and says hitting it stops the cycle. The **`light-cycle.ps1`** spec for **`test`** hard-codes **`-TimeoutSec 900`**, which matches delegate’s default but not the worker cap narrative. A reader cannot tell whether test timeouts are intentionally shorter, whether the table is wrong, or whether the implementation line is a mistake.

**3. Severity:** Major  
**Affected Scope:** Goals G5 / Caps table vs `test` subcommand and Run ids  
**Discrepancy Description & Rationale:** The cap **“`delegate.ps1` runs per cycle, retries and failed runs included” (10)** is tied to **`record`** refusals, while **`test`** is a separate **`delegate.ps1`** invocation that **“take[s] no task id”** and is not described as incrementing **`counters.total runs`**. Happy path needs at least checklist review, worker, diff review, and sandbox test—four delegate calls. Without clarity on whether **`test`** (and failed **`record`** summaries that still count) consume the same counter, cost bounds and test design for cap refusals are ambiguous.

**4. Severity:** Major  
**Affected Scope:** Checklist review (Overview steps 1–2, CUJs, SKILL.md outline §7, Phases table)  
**Discrepancy Description & Rationale:** **Fix-up** behavior is clear for **`VERDICT: findings`** on the **diff** (CUJ 2, Fix-up section). For **checklist review** with **`VERDICT: findings`**, the doc promises up to **two checklist-review rounds** but does not say whether the lead revises **`checklist.md` / `files.json`**, whether phase stays **`checklist-review`**, when hashes change relative to **`record`**, or how a second run id (**`c2`**) is triggered. CUJ 1 only shows a clean **`c1`** path.

**5. Severity:** Major  
**Affected Scope:** Review runs throughout (Goals G3, SKILL.md §7, templates files 9–10)  
**Discrepancy Description & Rationale:** Reviews are **`delegate.ps1 -Profile review`** with **“one lens per review round”**, but the design never specifies **`-Persona`** (or **`-Standard`**) for checklist vs diff templates. In this repo, **lens** means a **`-Persona`** mapped through **`models.json`** (per **`delegate` SKILL.md**). An implementer reading only this design cannot wire routing consistently or match **`feature`** / **`egm-lite`** expectations.

**6. Severity:** Major  
**Affected Scope:** Terms; Implementation plan §7 (Approval / `-SandboxEnv`)  
**Discrepancy Description & Rationale:** **Terms** define **`delegate.ps1`**, **`-SandboxRun`**, and **`models.json`** but not **`-SandboxEnv`**, which the planned **Approval** step uses for a read-only environment report and optional **`-Apply`** build before **`approve`**. A naive reader knows sandbox tests are mandatory but not what “sandbox environment check” means or how its JSON (**`proposal`**, **`needsApproval`**) ties to **“ask once”** approval.

**7. Severity:** Major  
**Affected Scope:** Components / `skills/light-cycle/SKILL.md` (failure rules); Goals / G7 stops  
**Discrepancy Description & Rationale:** Several behaviors are **“handled as in `brainstorm`”** (**`sandbox: no free slot`**, **`agy: busy`**, other **`sandbox:`** errors, usage limits) without an in-document summary. The design says **`SKILL.md` will copy** those rules, but the design itself is the implementation blueprint; a reader without **`brainstorm` SKILL.md** cannot validate G2/G5 stop semantics or write tests from this file alone.

**8. Severity:** Major  
**Affected Scope:** Phases diagram and command table vs `cycle.schema.json` phases  
**Discrepancy Description & Rationale:** The ASCII flow includes a **`merging`** step before **`merged`**, but the schema lists phases ending at **`diff-review`**, **`merged`**, and **`stopped`**—no **`merging`**. Merge check **1** requires phase **`diff-review`** at merge time. It is inferable that **`merge` atomically** moves **`diff-review` → `merged`**, but the diagram labels **`merging`** as if it were a stored phase, which conflicts with the schema and the command table.

**9. Severity:** Major  
**Affected Scope:** `light-cycle.ps1` `record` / subcommands (Technical Plan Phases table)  
**Discrepancy Description & Rationale:** The document lists **what each command refuses** but not **which writes advance `phase`** (e.g. **`checklist` → `checklist-review`**, **`record` checklist-review with clean → `awaiting-approval`**, worker **`record` → `diff-review`**, fix-up loop back to **`executing`**). The CUJ and diagram imply the flow; an implementer must reverse-engineer state transitions from prose scattered across sections.

**10. Severity:** Nit  
**Affected Scope:** Terms (“File list” / `primary` set)  
**Discrepancy Description & Rationale:** Terms use **“primary set”**; **`files.json`** and merge checks use the field name **`primary`**. Minor vocabulary drift only.

**11. Severity:** Nit  
**Affected Scope:** Overview / upstream references (`egm-lite` Sections 2A, 2B, 4B)  
**Discrepancy Description & Rationale:** The design says **`SKILL.md` must not reference vendored section numbers**, yet the design doc repeatedly cites **Section 2A / 2B / 4B** for checklist and rubrics. Acceptable for authors with the vendored path linked, but a reader told to avoid section numbers in the skill may be unsure what to copy verbatim vs paraphrase.

**12. Severity:** Nit  
**Affected Scope:** CUJ 4 (“finish it by hand”)  
**Discrepancy Description & Rationale:** When a session dies, options are **`stop`** or **finish by hand**, with no hint what manual finish entails (merge outside the script? resume delegate runs?). Consistent with non-goal “no resume,” but the hand path is unexplained.

**13. Severity:** Nit  
**Affected Scope:** Terms vs README-level vocabulary (“skill”)  
**Discrepancy Description & Rationale:** **“Skill”** is central but not in the Terms glossary. Repo **`README.md`** explains Claude Code skills; this design assumes that product context and does not point new readers there.

---

**Paraphrase quality note:** The overall story hangs together; the blockers above are not “undefined acronym” noise but **wiring gaps** (CHANGELOG vs envelope, caps vs `test`, checklist-review iteration, review persona, phase transitions, and delegated failure-handling prose) that an implementer or test author would have to guess or discover by reading sibling skills.
