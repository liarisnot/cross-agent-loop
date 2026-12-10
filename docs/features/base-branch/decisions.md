# Decisions: base-branch

Append-only. One line per entry: `- <ISO time> [<kind>] <text>`. Written only by feature.ps1.

- 2026-12-10T19:33:37Z [stage] design -> design-review
- 2026-12-10T19:42:26Z [dismiss] zoom_out p5 #7: drop reviews/adopted/ and the name-matching list — kept: the brief decided reviews move when the user names them, and the subfolder keeps adopted files out of review numbering by construction
- 2026-12-10T19:42:27Z [dismiss] zoom_out p5 #8: move retry count, temp path, hook layout and branch regex out of the architecture — kept: the builders need them and the plan cites them
- 2026-12-10T19:42:28Z [dismiss] inventive_catalyst p5 #1 (part): .xagent hook-failopen marker surfaced as a contradiction — new local state for a speed bump; the absolute pwsh path baked in at install (taken) removes the common fail-open cause
- 2026-12-10T19:42:28Z [dismiss] inventive_catalyst p5 #2: install into core.hooksPath, refuse on a foreign hook — conflicts with the author's round 2 decision not to install over other tools' hooks; status reports the state on every call
- 2026-12-10T19:49:11Z [dismiss] comprehension p6 #12 and design_critic p7 nit (brief collision check): covered — global name uniqueness already checks briefs on every recorded base branch before approval
- 2026-12-10T19:49:17Z [decision] correction to the previous dismiss line: comprehension p6 #12 (plain language vs CLI) was fixed in the NFR, not dismissed; only the design_critic p7 brief-collision nit was dismissed
- 2026-12-10T19:55:28Z [dismiss] structural p7 #6 (part): Why lines for test and doc files 16-25 — their purpose is the entry itself; Why added for the prose files 10-13 and 15
- 2026-12-10T19:55:29Z [dismiss] style p7 N2: 'goes stale' in Alternative E — clear and short; N3/N4 were informational, no change
- 2026-12-10T19:59:27Z [stop] design review 1, phase 9 implementation_readiness (base-branch-d1-ir-p9): Cursor usage limit, resets 2026-12-14
- 2026-12-10T20:56:32Z [dismiss] zoom_out p8 #1 (part): keep broad candidate-branch discovery — phase 5 broadened it so a brief-only base branch is found when not checked out; batch reader dropped as accepted
- 2026-12-10T20:56:33Z [dismiss] zoom_out p8 #2: drop the pre-push hook — user decision in brainstorm round 2 (keep the hook with its limits); raised again at resolve
- 2026-12-10T20:56:34Z [dismiss] zoom_out p8 #3 (part): drop review-file moves at adoption — in the approved brief (Adopting docs); route hint dropped as accepted; raised again at resolve
- 2026-12-10T20:56:35Z [dismiss] zoom_out p8 #5: trim the skipped-delivery git recipe — a phase 7 Blocker came from the vaguer rule; the exact steps stay for the implementer
- 2026-12-10T20:56:42Z [resume] user: continue phase 9 on Cursor Composer/Grok and Gemini only (Cursor other-models pool exhausted); ir on cursor/grok-4.7-high, cd pinned to agy, style on cursor/composer-2.5
- 2026-12-10T21:16:12Z [dismiss] style p9 #10: trim The Problem against the Overview — structural p7 set this section order; the Problem states the gaps the Goals answer
- 2026-12-10T21:16:13Z [dismiss] style p9 #11: collapse non-goal Alternatives into a short list — house format keeps Pros/Cons/Reason for every entry (structural p7)
- 2026-12-10T21:16:13Z [dismiss] style p9 #12: Type/Scope says Script or schema on every item — not so: prose, test and doc items carry their own labels
- 2026-12-10T21:16:14Z [decision] design review 1 phase 9 ran on cursor/grok-4.7-high (ir), agy/gemini-4-neon-medium (cd), cursor/composer-2.5 (style) by user choice; Cursor's other-models pool is exhausted
- 2026-12-10T22:14:34Z [decision] user keeps the pre-push hook and review-file moves at adoption (zoom_out p5/p8 dismissals confirmed)
- 2026-12-10T22:14:35Z [gate] design-locked: "I'm happy with keeping both, lock the design"
- 2026-12-10T22:14:37Z [stage] design-review -> plan
- 2026-12-10T22:14:44Z [stage] plan -> design-review: redo lock: Status line not yet Approved when the gate was recorded
- 2026-12-10T22:14:46Z [gate] design-locked: "I'm happy with keeping both, lock the design"
- 2026-12-10T22:14:46Z [stage] design-review -> plan
- 2026-12-10T22:16:54Z [decision] plan review 1: implementation_readiness pinned to cursor/grok-4.7-high (Cursor other-models pool exhausted until 2026-12-14), as in design review phase 9
- 2026-12-10T22:28:53Z [dismiss] comprehension p1 #1: name the .xagent brief path in the resolver brief — the design's step 2 names it exactly and the task file quotes that section
- 2026-12-10T22:28:54Z [dismiss] comprehension p1 #2 (part): prose tasks' tests do not prove prose — feature-prose now runs the routing tests that read the description; the rest is checked by the lead's diff review
- 2026-12-10T22:28:55Z [dismiss] comprehension p1 #7, #8: define check-in mode and delegate.ps1 in the plan — lead-only context defined in the feature skill
- 2026-12-10T22:28:56Z [dismiss] comprehension p1 #9: drop 'stage and gate' from finish-abandon's filter — abandon is tested in that Describe
- 2026-12-10T22:28:57Z [dismiss] implementation_readiness p1 main-literal (part): exact allow-list regexes in the brief — the code they match is written in phases 1-4; the brief fixes the categories and the one-line-per-entry rule
- 2026-12-10T22:32:42Z [decision] review plan-2: declined by the user
- 2026-12-10T22:32:43Z [gate] plan-approved: "yes I will aprove the plan and skip a second review round"
- 2026-12-10T22:32:43Z [decision] checkin: on-problems
- 2026-12-10T22:32:44Z [stage] plan -> build
- 2026-12-10T22:46:26Z [decision] base-readers: split into base-prims, base-stage — seam between read primitives plus fixture and the stage/list rewrite (comprehension preflight split verdict); readiness preflight findings folded into both task files
