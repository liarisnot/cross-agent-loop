# Design review 1: base-branch

Design doc: `docs/designs/base-branch.md`. Phases 5–9 ran back to back. Each phase's fixes were committed before the next phase started.

## Lens runs

| Run id | Persona | Agent/model | Fallbacks |
|---|---|---|---|
| base-branch-d1-zo-p5 | zoom_out | cursor/grok-4.7-medium | none |
| base-branch-d1-ic-p5 | inventive_catalyst | cursor/glm-5.2-high | none |
| base-branch-d1-cm-p6 | comprehension | cursor/composer-2.5 | none |
| base-branch-d1-dc-p7 | design_critic | agy/gemini-4-neon-medium | none |
| base-branch-d1-st-p7 | structural | cursor/grok-4.7-medium | none |
| base-branch-d1-sy-p7 | style | cursor/glm-5.2-high | none |
| base-branch-d1-zo-p8 | zoom_out | cursor/grok-4.7-medium | none |
| base-branch-d1-ir-p9 | implementation_readiness | cursor/grok-4.7-high | none (pinned by the user; see note) |
| base-branch-d1-cd-p9 | codebase_details | agy/gemini-4-neon-medium | none |
| base-branch-d1-sy-p9 | style | cursor/composer-2.5 | none (pinned by the user; see note) |

Note: the first phase 9 implementation_readiness run hit Cursor's usage limit for its "other models" pool, which covers DeepSeek and GLM. The user chose to finish phase 9 on Composer, Grok and Gemini only. The readiness and style lenses were pinned to the models above, not to their roles' DeepSeek and GLM candidates (decisions log, 2026-12-10).

Raw reports: `reviews/raw/base-branch-d1-{zo-p5,ic-p5,cm-p6,dc-p7,st-p7,sy-p7,zo-p8,ir-p9,cd-p9,sy-p9}.md`.

## Fix commits

| Phase | Commit | Covers |
|---|---|---|
| 5 | 9f3d3b2 | zo-p5, ic-p5 |
| 6–7 | c3283b7 | cm-p6, dc-p7 |
| 7 | 39b06eb | st-p7, sy-p7 |
| 8 | cb6cdc2 | zo-p8 |
| 9 | e0e3b04 | ir-p9, cd-p9, sy-p9 |

## Findings, ranked and de-duplicated

### Blockers (all fixed)

1. **Undelivered check flagged every base branch** (dc-p7). The first-parent chain runs into `main`'s history. Fixed: a `start` lower bound and the boundary commit `K`.
2. **Two base-choice procedures, and a brief/feature disagreement taken silently** (zo-p5, ir-p9 Major). Fixed: one `Resolve-BaseBranch`, with a brief vote and one refusal against the situation (the feature's base or the checkout).
3. **Recorded-base set could not see a brief-only branch** (cm-p6, zo-p5 #2). Fixed: candidate branches are every local branch except `main`, `feature/*` and `fix/*`.
4. **No phase split** (ir-p9, cd-p9 Major). Fixed: five phases, each ending with `scripts/test.ps1` green.
5. **Done rule crashed or dropped features whose branch was deleted** (ir-p9, cd-p9 ancestry helper, dc-p7 shippedToMain). Fixed: missing-ref branch in the pseudocode, `shippedToMain` taken from `gates.signed-off.sha`, and a new `Test-CommitIsAncestor` that works on SHAs.
6. **Status JSON not specified** (ir-p9, cd-p9 Major). Fixed: a status fields table, optional schema fields and the full next-step strings.
7. **Deliver read the sandbox result through a converter that loses `timeout`; `-SandboxEnv -Apply` would build `main`'s environment** (ir-p9, cd-p9). Fixed: stdout JSON read directly, a status vocabulary, `-SandboxEnv -Apply -Base <b>`, and `Invoke-DeliverSandboxRun` with no `-Worktree`.
8. **Nobody switched to `main` before deliver** (ir-p9). Fixed: `stages/deliver.md` switches from a clean `<b>` and stops when the tree is dirty.
9. **Existing tests that must change were claimed unchanged** (cd-p9: the export list in `WorkGuard.Tests.ps1`, light-cycle `Routing.Tests.ps1` `-Base main`). Fixed: both are named in the Verification Plan and in items 16 and 20.
10. **Light-cycle checklist review read `main`'s tree** (cd-p9, ir-p9). Fixed: `-Base <target>`, and `target` returned by `start`/`status`.
11. **`base` regex weaker than its prose** (cd-p9, ir-p9). Fixed: full pattern with lookaheads, tested with `Test-Json`.

### Majors (fixed unless marked)

*   Deliver concurrency: lock held for up to an hour; `main` not re-checked (dc-p7). Fixed: lock released during the test; both SHAs re-checked before the merge.
*   Unadopted docs blocked delivery (zo-p5 #3). Fixed: listed, not refused.
*   Claims scanned `main`'s own docs (dc-p7). Fixed: paths in `main`'s tree are dropped.
*   `startSha` duplicated the start-commit scan (zo-p5 #4). Fixed: dropped (Alternative X).
*   Hook installed too late; relied on `PATH`; zero-sha and `<b>:main` pushes (zo-p5 #5, ic-p5 #1, dc-p7). Fixed: installed at `new`, absolute paths, checks what is pushed. The hook-state order and the `check-push` output were specified in phase 9 (ir-p9).
*   Repo-wide reconcile and auto-selection (dc-p7, cd-p9). Fixed: without `-Name` it selects as today; it runs only repo-wide checks when nothing is selected.
*   `base-missing` not skipped by selection; a not-signed-off feature with its base gone (cd-p9, ir-p9). Fixed.
*   Design-doc checks read the wrong tree; name collision predicate; review-file adoption details; `commit-file` over an existing brief (ir-p9, cd-p9). Fixed.
*   Abandon with a dirty tree or the base checked out elsewhere (dc-p7, ir-p9). Fixed.
*   `Get-FeatureList` on a base tree inherits `main`'s records; `merged-without-signoff` reported twice; exact trailer token (cd-p9). Fixed.
*   `deliver -OnHost` timeout, `-Quote` pairing, result fields, error strings, default command detection (ir-p9, cd-p9). Fixed.
*   `main`-literal test had no allow-list (ir-p9). Fixed.
*   Batch object reader designed up front (zo-p8 #1, dc-p7). Fixed: plain `git show` reads; a batch reader only if the measured budget is missed. The broad candidate-branch discovery is kept (dismissed part).
*   Host-run worktree and result path duplicated existing helpers (zo-p8 #4). Fixed: `Invoke-TaskTestCommand` plus one `New-TempWorktree` helper, whose sweep keeps live runs.
*   `new -DryRun` duplicated `resolve-base`; repeatable `-Path` pairs (zo-p8 #6). Fixed: dropped.
*   Status route hint classified docs by headings (zo-p8 #3, part). Fixed: the row names the file only; the lead offers both routes.
*   **Pre-push hook as a whole** (zo-p8 #2). **Dismissed:** the user decided in brainstorm round 2 to keep it. Raised here for the user.
*   **Review-file moves at adoption** (zo-p8 #3, part; zo-p5 #7). **Dismissed:** in the approved brief. Raised here for the user.
*   Terms, vocabulary, cross-links, section order, Why lines, the security NFR, light-cycle `main` counts, verification wording and subjective Alternatives lines (cm-p6, st-p7, sy-p7, sy-p9). Fixed, apart from the dismissals below.

### Nits

All fixed apart from the dismissals below: the commit-worktree location (dc-p7), `n = 0` in the boundary step (ir-p9), `target` written only when not `main` (ir-p9), HANDOFF contents (ir-p9), identical-content `commit-file` (cd-p9), and the style wording items (sy-p9 #7–#9, #13).

## Dismissed (logged in decisions.md)

*   zo-p5 #7 (keep `reviews/adopted/`), zo-p5 #8 (keep detail in the architecture).
*   ic-p5 #1 part (fail-open marker), ic-p5 #2 (install into `core.hooksPath`).
*   dc-p7 brief-collision nit (covered by the global name check).
*   st-p7 #6 part (Why lines for test and doc items).
*   sy-p7 N2 ("goes stale").
*   zo-p8 #1 part (broad discovery kept), #2 (hook), #3 part (review moves), #5 (keep the git recipe).
*   sy-p9 #10 (Problem vs Overview), #11 (collapse Alternatives), #12 (Type/Scope labels: already varied).

## For the user to decide

1.  **Keep the pre-push hook?** zoom_out (phase 8) says it is a new subsystem for an accident that the next `feature` turn already reports. You chose to keep it in brainstorm round 2.
2.  **Keep review-file moves at adoption?** zoom_out (phases 5 and 8) says to leave stray reviews where they are. The approved brief moves the files you name into `reviews/adopted/`.
