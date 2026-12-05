# Decisions: brainstorm

Append-only. One line per entry: `- <ISO time> [<kind>] <text>`. Written only by feature.ps1.

- 2026-12-05T04:37:09Z [stage] design -> design-review
- 2026-12-05T04:50:16Z [dismiss] zoom_out p5 #1: .xagent/brainstorm/ not gitignored — wrong: .gitignore line 7 '*.xagent/' already ignores .xagent/ (git check-ignore confirmed)
- 2026-12-05T04:50:17Z [dismiss] zoom_out p5 #7: optional lenses only on user request — author keeps D3; the lead states the lens count before launch, where the user can veto
- 2026-12-05T04:50:18Z [decision] zoom_out p5 #4 project mark: option (c) — keep the stages/design.md rule here; backfill of the five existing design docs moves to the README-refresh item
- 2026-12-05T04:51:36Z [dismiss] comprehension p6 #13 (how skill firing works) and #14 (restate feature-skill G1 inline): Nits; the doc states the rule in words and links its source
- 2026-12-05T04:59:42Z [dismiss] structural p7 #3 (part): 'Rejected by author' needs no link — the standard requires a link only for a rejection attributed to a maintainer; the concrete trade-offs for D, E, F were added
- 2026-12-05T04:59:43Z [decision] design p7: brief name uses feature's 31-char pattern; agy brainstorm runs drop --json-schema (Alternative G); default branch stays main, matching feature.ps1 new
- 2026-12-05T05:05:00Z [dismiss] zoom_out p8 #1 project mark and #3 optional lenses on request: settled by the author at phase 5 (option c; D3 kept); not reopened
- 2026-12-05T05:16:01Z [decision] design p9: agy brainstorm runs use a one-field brainstorm.schema.json (report), reversing the p7 no-schema choice — probe P1 showed agy plan mode without a schema writes a plan file instead of answering (codebase_details, Gemini)
- 2026-12-05T05:16:02Z [dismiss] implementation_readiness p9 #2 (part): no allow rule or feature.ps1 subcommand for the brief commit — it is a plain one-path git commit like build-stage merges; outside auto mode the user approves it once, which is the intended check before publishing
- 2026-12-05T05:27:29Z [dismiss] zoom_out d2-p5 #1 (ask to switch to main on approval) and #3 (project mark): #1 reverses the p8 fix, which works; CUJ 2 now says the off-main brief stays local; #3 settled by the author (option c)
- 2026-12-05T05:27:30Z [dismiss] zoom_out d2-p5 #4 (part): line anchors in file 1 kept — implementation_readiness p9 relied on them and found them accurate; the failure ladder is now cited, not restated
- 2026-12-05T05:36:46Z [dismiss] d2 p6/p7 nits not applied: comprehension #9 scratch/, #11 plugin-root layouts; structural #1 Architecture as H3, #4 Alternatives D/G layout; design_critic nit runs.jsonl mode (bench.py file 13 groups bs- runs already)
- 2026-12-05T05:49:42Z [dismiss] zo-p8 d2 #1 (publish briefs only on main, drop feature-side copy): kept the round-1 design; switching branches mid-session risks a dirty tree, and the copies it found inconsistent (zo #2, cd-p9) are now aligned
- 2026-12-05T05:49:42Z [dismiss] zo-p8 d2 #4 (move the Draft-stage project mark into the backfill item): author chose option (c), stage rule stays
- 2026-12-05T05:49:43Z [dismiss] zo-p8 d2 #3, ir-p9 d2 #10 line anchors: kept with content anchors added beside them
- 2026-12-05T05:52:01Z [gate] design-locked: "yes let's lock now and move on"
- 2026-12-05T05:52:02Z [stage] design-review -> plan
- 2026-12-05T06:19:33Z [dismiss] plan p2 comprehension nits 8-10 (check-in mode text, per-task sandbox notes, junction prose check): lead knowledge or a sign-off step
- 2026-12-05T06:19:36Z [dismiss] plan p2 comprehension nits 8-10 (check-in mode text, per-task sandbox notes, junction prose check): lead knowledge or a sign-off step
- 2026-12-05T06:31:43Z [decision] review plan-3: declined by the user
- 2026-12-05T06:31:44Z [gate] plan-approved: "approve the plan and build it"
- 2026-12-05T06:31:44Z [decision] checkin: on-problems
- 2026-12-05T06:31:45Z [stage] plan -> build
- 2026-12-05T06:52:27Z [fix-up] feature-text: 1 files, 1 lines - removed a comment line the worker added to satisfy a broken check (form feed in place of the backtick in feature)
- 2026-12-05T06:52:28Z [decision] feature-text: acceptance check's project-mark clause is a lead bug (double-quoted PowerShell string turns the backtick before feature into a form feed), so it fails on correct text; the exact mark was checked by hand (grep -F, 1 match) and the rest of the check passes
- 2026-12-05T07:11:24Z [fix-up] delegate-mode: 1 files, 6 lines - moved the .PARAMETER Mode help block below the DESCRIPTION's Layout text, before .EXAMPLE
- 2026-12-05T08:29:55Z [decision] host run: delegate-mode, approved: yes go ahead
- 2026-12-05T09:03:38Z [decision] host runs: standing approval for this build, approved: yes you have the standing approval for the host runs
- 2026-12-05T09:03:39Z [decision] host run: phase 1, approved: standing approval for this build
- 2026-12-05T09:19:54Z [fix-up] brainstorm-skill: 1 files, 5 lines - feature paths via <feature dir> (repo-relative paths break in other repos), dropped a delegate.ps1 line number, 'problem stops' reworded
- 2026-12-05T09:20:18Z [decision] host run: phase 2, approved: standing approval for this build
- 2026-12-05T09:36:51Z [fix-up] docs-report: 1 files, 1 lines - HANDOFF backfill list named brainstorm.md (already marked) instead of feature-skill.md
- 2026-12-05T09:37:04Z [decision] host run: phase 3, approved: standing approval for this build
- 2026-12-05T09:58:03Z [stage] build -> signoff
- 2026-12-05T19:15:42Z [decision] full suite: reused phase 3 run at 0da6742, only feature records changed since
