# Design review 1: `docs/designs/light-cycle.md`

Target: `docs/designs/light-cycle.md` at `31e82d9` (lines 1–486). Ten lenses, EGM phases 5–9, run 2026-12-08.

| Run id | Persona | Agent/model that ran | Fallbacks |
|---|---|---|---|
| light-cycle-d1-zo-p5 | zoom_out | cursor/grok-4.7-medium | none |
| light-cycle-d1-ic-p5 | inventive_catalyst | cursor/glm-5.2-high | none |
| light-cycle-d1-cm-p6 | comprehension | cursor/composer-2.5 | none |
| light-cycle-d1-dc-p7 | design_critic | agy/gemini-4-neon-medium | none |
| light-cycle-d1-st-p7 | structural | cursor/grok-4.7-medium | none |
| light-cycle-d1-sy-p7 | style | cursor/glm-5.2-high | none |
| light-cycle-d1-zo-p8 | zoom_out | cursor/grok-4.7-medium | none |
| light-cycle-d1-ir-p9 | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |
| light-cycle-d1-cd-p9 | codebase_details | agy/gemini-4-neon-medium | none |
| light-cycle-d1-sy-p9 | style | cursor/glm-5.2-high | none |

Built from `reviews/raw/light-cycle-d1-*.md` (all ten). Findings verified against the code where they make claims about it. Findings that were dismissed are logged in `decisions.md` with `[dismiss]`.

## Blockers

1. **The `VERDICT:` last line cannot survive `delegate.ps1`.** (zo-p5, dc-p7, zo-p8, ir-p9 M1, cd-p9) Verified at `delegate.ps1` ~1431: when a review returns `review.schema.json` output (always for `agy`), the review file is rewritten as `## Verdict: ready|ready-with-fixes|not-ready` plus finding blocks, so no custom last line remains. A clean Gemini review would always read as `findings`.
2. **No persona is named for the two reviews, and `-Profile review` refuses without one.** (zo-p8, dc-p7, ir-p9 B3, cm-p6 5, cd-p9) The persona picks the role and so the family; `comprehension` resolves to `composer-2.5`, the worker's family. Its default standard would also be injected.
3. **Nothing commits the worker's work.** (dc-p7, ir-p9 B1, cd-p9) Verified: `delegate.ps1` tells workers "Do NOT git commit", and `stages/build.md` has the lead commit in the worktree with cache excludes. Without that step, `xagent/lc-<name>-w` never moves, and the diff review, tests and merge see nothing.
4. **The diff review is bound to the wrong commit.** (zo-p5 2, cd-p9, dc-p7) `record` stores the review's `baseSha`, but the review is not launched with `-Base fix/<name>`, so `baseSha` is `main` and merge check 3 can never pass. The diff itself is never handed to the reviewer (an `agy` reviewer cannot run `git diff`) (ir-p9 B5).
5. **Checklist hashes are not recorded at review time.** (ir-p9 B2, cd-p9, dc-p7) `approve` must compare "the current hashes" against the hashes the reviewer saw, and nothing stores the latter.
6. **The cleanup and branch deletion cannot run as written.** (dc-p7, cd-p9, ir-p9 M4–M5) Verified at `delegate.ps1` ~860: `merge` cannot delete `xagent/lc-<name>-w` while its worktree exists, and `-Cleanup` refuses an unmerged worker branch on a stop.
7. **The test fixture does not support the planned `-SandboxRun` call.** (dc-p7, ir-p9 M7, cd-p9) Verified: `fake-delegate.ps1` requires `-Worktree` and has no `-Base`.
8. **No Risks & Mitigations section.** (dc-p7, st-p7) The feature-spec standard requires one: locks and lock order, Windows path case, binary and rename line counts, untracked-file collisions, and which test suites need the host.
9. **Implementation details left to the implementer.** (ir-p9 B4, B6, B7, B8) No literal `delegate.ps1` command lines or task-file paths; the path-matching rule for `primary` is undefined; there are no implementation phases; and the worker's model comes from the lead's summary file, which overclaims D4.

## Majors

10. **The phase machine is incomplete.** (cm-p6 8–9, dc-p7, ir-p9 M2, cd-p9, zo-p8 4) `merging` is in the diagram but not in the schema; no command is assigned to `checklist-review`, `awaiting-approval` or `diff-review`; and `record` does not check the phase, so a worker could be recorded before `approve`.
11. **`CHANGELOG.md` is required and also forbidden.** (cm-p6 1, zo-p8 3, ir-p9 M3, dc-p7 nit) Check 6 allows it only with `envelope.changelog`, while check 7 always requires it.
12. **Run cap and test accounting are unclear.** (cm-p6 3, zo-p5 7, dc-p7, ir-p9 M11) Does `test` count toward the cap? A single retry on the worst clean path (8 runs) already nears 10. Who picks the next run id?
13. **Who decides "compliance".** (zo-p5 4 drops it; ic-p5 Major 2 moves it to the goldfish) The lead's `compliance -Result ok` is the lead's word recorded as evidence. **Decision for the author.**
14. **The lead chooses which runs to record.** (ic-p5 Major 1, ir-p9 B8) Counters only see what the lead records, and the worker's model comes from a lead-written file. **Decision for the author.**
15. **`WorkGuard.psm1` move list is incomplete.** (zo-p5 3, zo-p8 2, ir-p9 M6, cd-p9) `Invoke-GitRepo`, `Ensure-XagentExclude` and the scope-path helpers are in the call graph. The lock should reuse `Enter-FeatureLock` with a path parameter, with `work.lock` as the outer lock. The trailer is omitted for `finish`, which keeps its non-conflict failure branch.
16. **Envelope rule is too loose.** (zo-p5 5, zo-p8 5, dc-p7) `envelope.fixtures` globs add a second path language, and "name contains `test`" matches `greatest.ps1`.
17. **Missing files in the plan.** (cd-p9) `stages/design.md` and `stages/signoff.md` hold `new`'s and `finish`'s refusal lists. `feature` must report an open cycle with `light-cycle.ps1 status` (ir-p9 M8). The permission allow rule for `light-cycle.ps1` is missing, so every call would prompt the user (cd-p9, dc-p7).
18. **Sandbox environment step is unclear.** (ic-p5 nit 1, ir-p9 M9, zo-p5 7, dc-p7 nit, sy-p9 M1) Is it run at `-Base fix/<name>`? Who applies it? What does a failed build do to G2?
19. **Undefined parsing in tests and bench.** (ir-p9 M12, cd-p9, dc-p7) The routing test's phrase extraction, and `bench.py`'s `<name>` regex (names contain hyphens).
20. **Output fields per subcommand are undefined.** (ir-p9 M10) The skill must read them by name.
21. **The family check and its test disagree.** (dc-p7) G3's test expects a same-family review to be recorded and then refused by the merge, while `record` refuses it. Compare with all worker runs.
22. **Wording and terms.** (cm-p6 6–7, sy-p7 1, sy-p9 M2–M4) `-SandboxEnv` is not in Terms; the copied failure rules are not summarised; the `bench.py` sentence is in present tense; "about" is used against exact caps; "heavy" and "tangle".

## Nits

23. A `VERDICT: feature` must name its criterion and quote the line (ic-p5 nit 2).
24. An unreadable `cycle.json` blocks both skills, and `stop` cannot fix it (zo-p8 6).
25. Record failed runs in `runs[]` (ir-p9 N6). Define line counting with `--numstat` (N7). Remove the `tests[]` run id (N8). G4's "no conflict" is a stop, not a pre-check (N9). List fixture files by name (N1–N2). Name the `criteria.md` path from `brainstorm` (N3). Keep the cycle name rule separate from `Test-FeatureName` (N4).
26. Small wording: "primary set" vs `primary` (cm-p6 10), "skill" not in Terms (13), what "finish by hand" means (12), a "README skills table" that does not exist (cd-p9), and style nits (sy-p7 2–5, sy-p9 N1–N4).

## Dismissed (logged in `decisions.md`)

- st-p7 1 and dc-p7, Alternatives: "Rejected by author" without links. The standard's rule is about maintainers; `egm-draft` prescribes "Rejected by author". The rationales cite the brief, which will be linked.
- st-p7 3: heading titles differ from the standard's labels. They follow `egm-draft`'s template.
- ic-p5 Major 3: resume depends on undocumented `delegate.ps1` internals. The `xagent/<id>` branch and worktree, and rerunning the same `-TaskId` with `-Resume`, are documented in `skills/delegate/SKILL.md` (lines 27 and 106).
- zo-p5 5, second half: narrow the guard paths to five files. The author decided the wider list (D6) knowing that cost.
- dc-p7 (Risks item): add `skills/delegate/personas/`, `review.schema.json` and the sibling `SKILL.md` files to the guard paths. Taken in part: the light cycle's own reviewer standards and `review.schema.json` join the guard list, because they decide reviews. The other personas and the sibling skills do not gate a light-cycle merge.
- ic-p5 nit 2, second half: a "public surface" config list. That adds a config to maintain; naming the criterion is enough.
