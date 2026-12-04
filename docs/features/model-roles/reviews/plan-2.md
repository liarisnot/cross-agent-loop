# Plan review, round 2 (re-plan after the D5 amendment)

Built from `raw/model-roles-p2-cm.md` (comprehension, composer-2.5) and `raw/model-roles-p2-ir.md` (implementation readiness, deepseek-v41-flash-1017-medium). Scope: the rewritten agy-quota-stop task and the new skill-docs paragraph. Every finding was fixed in the re-imported plan; none dismissed.

| # | Sev | Task | Finding | Fix in the plan |
|---|---|---|---|---|
| 1 | Major | agy-quota-stop | How the run ends (Fail vs Out-Summary) is not pinned; Fail would drop the summary and abandon the mutex (ir 1) | `error` key added to `$summaryOut`, Out-Summary, exit 0, no Fail |
| 2 | Major | agy-quota-stop | Copying the after-usage file over the tracked fixture poisons later tests (ir 2) | Both usage files in `$TestDrive` via Write-AgyUsageFile and -Override; env var saved and restored |
| 3 | Major | agy-quota-stop | "No second launch" only proven on a one-candidate role (cm 1) | Case 1 uses zoom_out (agy then Cursor) and asserts Cursor never launched |
| 4 | Major | agy-quota-stop | Manual -Model path required but untested (cm 2) | Case 6 |
| 5 | Major | skill-docs | New paragraph not checked by the task's test (ir 3) | Test requires "quota stop" in four files and rejects it next to "problem stop at once" |
| 6 | Major | skill-docs | Usage-limit sentence in feature SKILL.md would contradict (cm 4) | Brief says to edit that sentence |
| 7 | Major | skill-docs | design-review.md and signoff.md restate the old rule (ir 4) | One clause added to each |
| 8 | Major/Nit | skill-docs | "failed-runs text" has no anchor in delegate SKILL.md (cm 3, ir 5) | Named: `## Rules`, the "If ok is false" bullet |
| 9 | Nit | skill-docs | Retry skips agy only when a later candidate exists (ir 6) | Qualified |
| 10 | Nit | agy-quota-stop | Get-DelegateAgyFloor not named (cm 5) | Named |
| 11 | Nit | agy-quota-stop | Env var not in saved-env list (cm 6) | Added |
| 12 | Nit | agy-quota-stop | Unknown-usage branch untested (cm 7) | Case 7 |
| 13 | Nit | agy-quota-stop | "Log order" not checkable with Read-FakeAgyLog (cm 8, ir 7) | Extend it with an ordered command list; case 5 |
| 14 | Nit | agy-quota-stop | Doubled "quota: " prefix in the note (ir 8) | Exact string given |
