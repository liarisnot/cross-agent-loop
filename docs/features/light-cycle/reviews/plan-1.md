# Plan review 1: `docs/features/light-cycle/plan.md`

Target: the first imported plan (4 phases, 12 tasks). Built from `reviews/raw/light-cycle-p1-cm.md` and `reviews/raw/light-cycle-p1-ir.md`.

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| light-cycle-p1-cm | comprehension | cursor/composer-2.5 | none |
| light-cycle-p1-ir | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |

The comprehension paraphrase matches the intent. Every finding below was fixed in the re-imported plan (4 phases, 13 tasks). None were dismissed.

## Blockers
1. `Resolve-Repository` reads `feature.ps1`'s script-level `$Repo`/`$Cwd`, so it cannot move unchanged (ir 1, verified at feature.ps1:94). It gains `-Repo`/`-Cwd`, every caller passes them, there is a new test from another folder, and the change is declared as a deviation.
2. `Test-CachePath` must move too, because `Test-MergeBlockingPorcelainLine` calls it (ir 2, verified at feature.ps1:2606). It is now on the moved list, and the `cache path (unit)` block imports it from the module.
3. The bench acceptance command lost its backticks inside PowerShell double quotes (ir 3). It now builds them with `chr(96)`.

## Majors
4. The timestamp format was unpinned across three tasks. All three now use UTC `yyyy-MM-ddTHH:mm:ssZ`. (ir 4)
5. The D10 title rule was missing from `cycle-core`. (ir 5)
6. `nextRunId` was undefined. There is now a phase → id table in `cycle-core`. (ir 6)
7. The homes of `Test-PrimaryPath` and the guard-path check are now fixed in `cycle-core`, and `cycle-test-merge` reuses them. (ir 7)
8. Folder globs in `files` replaced by exact paths. (ir 8)
9. Phase gates used `-Fast`, which skips the Slow-tagged merge and lock tests. Gates now run without `-Fast`, and new tests must not be tagged Slow. (ir 9)
10. The phase-4 full suite cannot pass in the sandbox because of the delegate tests. Now: a sandboxed run of the feature and light-cycle suites, plus one host run of the delegate suite. (ir 10, cm 4)
11. `workguard-move` was too big. It is split into the move and a lock-stack task (`workguard-lock`). (ir 11)
12. No launch timeouts were given. Now: code 1200 s, code-hard 2400 s, phase runs 3600 s. (ir 12)
13. CreateNew did not match today's lock body. The decision follows the design: switch to `CreateNew`, delete a stale file, and retry once. (ir 13)
14. The home of `New-FakeRun` and its `runs.jsonl` line shape. (ir 14, cm 1)
15. Schema vs script path rules: the schema now rejects `..` and a trailing `/`, as design file 6 says. (ir 15, cm 5)
16. "Export every function" is now the listed set only. (cm 2)
17. Module imports are resolved from `$PSScriptRoot`. (cm 3)

## Nits (fixed)
18. Binary numstat counting (ir 16). `stop` order (ir 17). `Exit-WorkLock` edge cases and parent folder (ir 18). The merge task's filter now covers all light-cycle Describes (ir 19). A `scripts/test.ps1` candidate assertion (ir 20). The live-skill rule now covers every skills/feature or brainstorm merge (ir 21). A work-lock refusal test (ir 22). Stronger docs checks (ir 23). The doctor test expects 3 (cm 6). Named standards to copy (cm 7). fake-delegate modes listed (cm 8).
