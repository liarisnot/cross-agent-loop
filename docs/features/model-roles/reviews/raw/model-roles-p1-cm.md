<!-- persona: comprehension | agent: cursor | model: composer-2.5 -->
Verifying plan references against the repository: Pester describe names, imports, and patterns workers must follow.
## What this proposes

The plan implements the locked **model-roles** design in five phases: add **`Roles.psm1`** and **`AgyUsage.psm1`** without changing runtime behavior; flip **`models.json`** to version 2 and move all readers onto roles in one step; add **`-Role` / `-From`** and a Cursor-only candidate loop; wire **agy** launch (quota, mutex, terms-safe flags) with fakes, then sandboxing, login/logout, and **doctor** agy checks; finally update skill text, README, HANDOFF, and test-plan. Lead-only work (P9, live checks V1–V6) stays outside worker tasks. Check-in mode is **on-problems**.

## How the existing system works, per this document

Today **`delegate.ps1`** reads version-1 **`skills/delegate/models.json`** (per-profile `model`, council `seats.grok`/`glm`, `seats.judgement` / `readiness`) and gates agy via **`agy.enabled`**. **`feature.ps1`** hard-codes lens models in **`Get-StatusPersonaModel`**, schedules via **`Get-DelegateModelsMap`**, and doctor via a single **`models`** check using **`Get-DoctorRequiredModelNames`**. Council uses **`-Seat grok`/`glm`**. The plan keeps **`profiles.*.readOnly`** for run kind, replaces model picking with named **roles** and ordered **`{agent, model}`** candidates, re-enables agy only for read-only roles inside the sandbox with login-folder identity and quota floors, and extends tests with new Describes and Pester filters.

---

## Findings

### 1. **Severity:** Major  
**Affected scope:** Task table column `Profile` (all tasks); compare `docs/features/worker-sandbox/plan.md` header  
**Discrepancy description & rationale:** Other feature plans define **`Profile`** as the delegate worker profile (`code` / `code-hard`) used when the harness runs the task. This plan uses the same column but never defines it. A worker who only gets an expanded task row may treat it as a **`models.json`** or run-kind concept and misread scope or harness expectations.

### 2. **Severity:** Major  
**Affected scope:** **models-v2** brief — doctor test updates  
**Discrepancy description & rationale:** The brief says to replace the single **`models`** doctor row and to “update the tests that count checks,” but it does not state the expected post-change shape (e.g. one row per role from D1, agy still deferred). Today **`feature.Tests.ps1`** in **`Describe 'feature.ps1 doctor'`** hard-codes **10** checks and the name **`models`**. A worker must infer the new count and names from the design plus refactored **`feature.ps1`**; the plan does not say whether that **`It`** block must list every role name or only assert structure/`ready`.

### 3. **Severity:** Major  
**Affected scope:** **agy-launch** — schema files for `--json-schema`  
**Discrepancy description & rationale:** The brief says the review/council schema is copied into `<worktree>\.xagent\` and referenced相对ly, and that agy gets the same prompt template as Cursor, but it does not name the source schema files. In the repo today, Cursor uses **`skills/delegate/review.schema.json`** and **`council.schema.json`** via paths under the delegate skill directory (see **`delegate.ps1`** around the existing `--json-schema` handling). A worker must discover those paths and the copy/relativize rule by reading **`delegate.ps1`**, not from the task brief alone.

### 4. **Severity:** Major  
**Affected scope:** **agy-login** — `Invoke-SandboxAgyLogin` and container stdin  
**Discrepancy description & rationale:** Design **D3** states the login container’s stdin is **`\\.\NUL`** (SandboxNative / P6). The **agy-login** brief lists P6c file-wait rules and JSON status lines but does not mention **`\\.\NUL`** or where the existing sandbox login pattern lives. Implementing login without opening the design **D3** paragraph or **`Sandbox.psm1`** / native sandbox code risks diverging from the probed mechanism.

### 5. **Severity:** Nit  
**Affected scope:** **models-v2** — “three assertions that read `seats.judgement[0]`”  
**Discrepancy description & rationale:** In the current tree, only one status test asserts on **`models.seats.judgement[0]`**; other tests load **`models.json`** without using **`seats`**. The wording overstates work and may send a worker hunting for two nonexistent assertions.

### 6. **Severity:** Nit  
**Affected scope:** **models-v2** — “used `-Seat grok`/`glm`” in **DelegateLaunch.Tests.ps1**  
**Discrepancy description & rationale:** **`DelegateLaunch.Tests.ps1`** today does not reference **`-Seat`**, grok, or glm. The exception list is plausible for future fixtures but does not match the current file; it can confuse a worker validating “unchanged” cases.

### 7. **Severity:** Nit  
**Affected scope:** Opening paragraph — `gate 25135f1`, linked skills folder, post–**models-v2** lead command rules  
**Discrepancy description & rationale:** These are lead/integration notes (git gate, live skills symlink, interim stage text still using **`-Model`** until phase 5). They are not spelled out as out-of-scope for workers; a task-only reader might think they are part of a coding brief. Acceptable if the harness always attaches the design; otherwise easy to mis-prioritize.

### 8. **Severity:** Nit  
**Affected scope:** **skill-docs** — `docs/HANDOFF.md` “lines 6 and 13-14”  
**Discrepancy description & rationale:** Line-number edits can drift if HANDOFF changes in earlier tasks. The accompanying substance (review-lens command, **`Get-ReviewRunModel`**, swappable-models item) is in the design; line pins are fragile navigation hints.

---

## Overall

Phasing matches the design’s integration order (pure modules first, atomic **v2** switch, Cursor loop before agy, sandbox after unsandboxed agy launch, docs last). Task briefs for **roles-module**, **agy-usage**, **role-loop**, and **agy-launch** are largely self-contained when the worker may read **`docs/designs/model-roles.md`** and the named scripts. Pester **Filter.FullName** patterns align with existing Describe names where tests already exist; new names (**`role candidates*`**, **`agy candidates*`**, **`agy in the sandbox*`**, **`agy login*`**) are declared in the same tasks that add them.

The main worker risks are undefined **Profile** column semantics, underspecified doctor test expectations after **models-v2**, and a few agy/schema/login details that live in the design or **`delegate.ps1`** rather than in the task text. None of these look like plan-vs-design contradictions; they are clarity and “where to look” gaps that can cause extra guessing or a wrong first implementation pass.
