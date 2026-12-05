# Design review round 1: `brainstorm`

Target: `docs/designs/brainstorm.md`. EGM phases 5–9, run 2026-12-04, each lens through `delegate.ps1 -Profile review` in the sandbox. Fixes were applied after each phase, so later phases reviewed the fixed text. The lead did the synthesizer's job.

## Runs

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| brainstorm-d1-zo-p5 | zoom_out | cursor/grok-4.7-medium | none |
| brainstorm-d1-ic-p5 | inventive_catalyst | cursor/glm-5.2-high | none |
| brainstorm-d1-cm-p6 | comprehension | cursor/composer-2.5 | none |
| brainstorm-d1-dc-p7 | design_critic | agy/gemini-4-neon-medium | none |
| brainstorm-d1-st-p7 | structural | cursor/grok-4.7-medium | none |
| brainstorm-d1-sy-p7 | style | cursor/glm-5.2-high | none |
| brainstorm-d1-zo-p8 | zoom_out | cursor/grok-4.7-medium | none |
| brainstorm-d1-ir-p9 | implementation_readiness | cursor/deepseek-v41-flash-1017-medium | none |
| brainstorm-d1-cd-p9 | codebase_details | agy/gemini-4-neon-medium | none |
| brainstorm-d1-sy-p9 | style | cursor/glm-5.2-high | none |

Built from `raw/brainstorm-d1-*.md` (ten files). Every lens ran; none is "not run". The two `agy` lenses are the first Gemini lenses in this repo's reviews.

Note: the task files for phases 7 and 8 carried a wrong line hint for `delegate.ps1` parameters (a line-range edit hit it); the reviewers read the whole file, and phase 9 had the right hint.

## Findings and resolution

Severity is the highest any lens gave. "Fixed" means applied to the design in the commit named.

### Blockers

| # | Finding | Lens | Resolution |
|---|---|---|---|
| B1 | `agy -p --mode plan` without `--json-schema` writes a plan file instead of answering (probe P1); the phase-7 no-schema choice would fail every round, since `design_critic` runs on `agy` | cd-p9, ir-p9 | Fixed (`53520db`): one-field `brainstorm.schema.json` (`report`); Alternative G rewritten |
| B2 | Fake `agy` always returns the review shape, so the brainstorm test could not pass with the listed files | cd-p9, ir-p9 | Fixed (`53520db`): `fake-agy.ps1` added to the files, with a brainstorm branch |
| B3 | `-Mode brainstorm` check placed inside `if ($isReview)` would never run for other profiles, and would run after role and agent checks | cd-p9 | Fixed (`53520db`): check moved to the early parameter block |
| B4 | No Risks & Mitigations section | dc-p7, st-p7 | Fixed (`be8a7e9`): table of six risks |
| B5 | Brief commit has no allow rule or script command | ir-p9 | Partly dismissed (logged): a plain one-path `git` commit, approved once outside auto mode; `git add` step and `docs/briefs/` creation added (`53520db`) |
| B6 | Name length: `bs-<name>-r<k>-<code>` could exceed 49 characters | dc-p7 | Fixed (`be8a7e9`): `<name>` uses `feature`'s 31-character pattern; arithmetic stated (style p7 nit 1 had the same point) |

### Majors

| # | Finding | Lens | Resolution |
|---|---|---|---|
| M1 | A round's intended lenses are not on disk, so resume misses optional lenses | ic-p5 | Fixed (`198f04c`): `Lenses:` line in `concept.md` |
| M2 | 12-character name cut aliases run ids | zo-p5 | Fixed (`198f04c`): full name |
| M3 | Brief committed off `main` never reaches the feature | zo-p5 | Fixed (`198f04c`, simplified `229fafa`): commit only on `main`; otherwise `feature` commits it to `docs/briefs/<name>.md` on the feature branch |
| M4 | Project mark is unrelated to brainstorming | zo-p5, zo-p8 | Author chose option (c) (logged): the stage rule stays, the backfill moved to the README refresh; re-raised at p8 and not reopened |
| M5 | `.xagent/brainstorm/` not gitignored | zo-p5 | Dismissed for this repo (logged); for other repos fixed at p7 (`be8a7e9`): exclude check before the first write (dc-p7) |
| M6 | Eleven undefined project terms | cm-p6 | Fixed (`599718a`): Terms entries |
| M7 | "Project mark below" without the mark | cm-p6 | Fixed (`599718a`) |
| M8 | Resume: "committed" check, `not run` lenses relaunched, default branch | cm-p6, dc-p7 | Fixed (`599718a`, `be8a7e9`): `.not-run.md` stubs, brief `Status:` line; `main` kept to match `feature.ps1 new` |
| M9 | Finalize: unscoped commit, existing brief, `new` refusing, name mismatch months later | dc-p7 | Fixed (`be8a7e9`): path-only commit, replace-or-rename question, error shown, name scan before `new` |
| M10 | `quota stop:` missing; contradictory `sandbox:` wording; second wait loop | dc-p7, zo-p8 | Fixed (`be8a7e9`, `229fafa`): `quota stop:` retried once; no-free-slot pauses the round |
| M11 | Future Improvements under the wrong parent; rejection reasons D/E/F without trade-offs | st-p7 | Fixed (`be8a7e9`); "Rejected by author" needs no link (logged) |
| M12 | Third home for the brief (`docs/features/<name>/brief.md`) | zo-p8 | Fixed (`229fafa`) |
| M13 | Review-format rewrite would overwrite a brainstorm report | cd-p9 | Fixed (`53520db`): skipped in brainstorm mode |
| M14 | `mode` summary key undefined for other runs; `SKILL.md` key list | cd-p9, ir-p9 | Fixed (`53520db`): unconditional, beside `profile` |
| M15 | Untracked brief: `git commit -- <path>` needs `git add` first | cd-p9 | Fixed (`53520db`) |
| M16 | Path paragraph cannot be copied verbatim | ir-p9 | Fixed (`53520db`): substitutions listed |
| M17 | Frontmatter must not set `disable-model-invocation`; descriptions not quoted | ir-p9 | Fixed (`53520db`): both descriptions verbatim |
| M18 | `## Lens Runs` has no shape for dropped findings | ir-p9 | Fixed (`53520db`): five columns, example rows |
| M19 | Relative `-TaskFile` | ir-p9 | Fixed (`53520db`): absolute `<work dir>` path in the launch line |
| M20 | Build steps lack exit criteria | ir-p9 | Fixed (`53520db`): "Done when" per step |
| M21 | "Byte-identical" review path claim outruns its test | sy-p9 | Fixed (`53520db`): claim narrowed; regression test checks task file and `agy` arguments |

### Nits

Fixed: `style` omission explained, guessed GoldfishContext dropped, brief kept from lenses on an adopted doc (zo-p5); brainstorm-map trigger (ic-p5); `feature` vs `feature.ps1`, models.json roles, task file vs `concept.md` (cm-p6); install coupling, Alternative D reason (dc-p7); Open Questions heading, Alternatives B and D lead sentences (st-p7); four wording nits (sy-p7); standard lookup lines, fixture harness scope, `-Mode`/`-Standard` behaviour, README `docs/briefs/` row (cd-p9, ir-p9); three wording nits (sy-p9).

Not applied: lenses-on-request (zo-p5 #7, zo-p8 #3; author kept D3, logged); how skill firing works and restating `feature-skill.md` G1 (cm-p6 #13, #14, logged); passive slot-contention lock file (ic-p5 #2: one developer, folded into the pause rule); long sentences (sy-p9 #5, optional; most were split while rewriting the plan).

## State after round 1

No Blocker or Major is open. Round 1 was not a clean round in EGM's sense (each phase found Majors), so convergence would need two clean rounds; that is the author's call (`docs/HANDOFF.md` records that the `feature` build stopped after three rounds for the same reason).
