# `brainstorm`: shape a rough idea into a concepts brief before design

*   **Author:** Eugene Chin
*   **Status:** Draft
*   **Date:** 2026-12-04

--------------------------------------------------------------------------------

## Overview

`feature` starts at drafting a design doc (`stages/design.md` follows the vendored `egm-draft`). It assumes the problem, goals and main approach are already clear. When they are not, nothing in this repo helps get them clear first.

This feature adds a second, standalone skill, `brainstorm`, built around the vendored EGM `egm-brainstorm` (`skills/feature/egm/skills/egm-brainstorm/SKILL.md`). It does the following:

1. It questions the user about the idea until the problem statement and boundaries are clear.
2. It runs goldfish lenses on the idea in `Mode: BRAINSTORM`, on non-Claude models through `delegate.ps1`.
3. It writes the result to a concepts brief and refines it with the user over rounds.
4. It hands the brief to `feature`, whose design stage drafts from it.

The user starts it in plain language ("let's brainstorm X") and can use it alone: a brief does not have to become a feature. `feature` keeps working without it.

### Terms

*   **Concepts brief:** the brainstorm's output file, in upstream's `concepts_brief.md` format: Overview, Analysis, Goals vs. Non-Goals, Alternatives Weighed, Key Decisions & Staging for Next Steps.
*   **Hypothesis:** the 2–3 sentence summary of the idea that the user confirms before any lens runs (upstream's readiness gate).
*   **Lens:** one read-only `delegate.ps1 -Profile review -Persona <name>` run. In this feature it runs in `Mode: BRAINSTORM` and reads the hypothesis, not a design doc.
*   **Round:** one pass of lenses plus the lead's synthesis into the brief.
*   **Lead:** the Claude Code session running the skill. It asks the questions, synthesizes and writes the brief.

## The Problem

*   **`feature` has no front end for unclear ideas.** Its design stage drafts section by section from a problem statement given in chat. When the idea is still rough, the drafting turns into the brainstorm. Lens critique then arrives only in design review, after a full doc is written. Rejected alternatives live only in the chat, and `egm-draft` Step 4 says it has "no other source for them" than the brief's Alternatives Weighed section.
*   **The installed plugin's `/egm:egm-brainstorm` does not fit this repo's loop.** All EGM skills set `disable-model-invocation: true`, so it needs a typed slash command (against the plain-language rule, `docs/designs/feature-skill.md` G1). Its lenses are Claude subagents, so they spend Claude quota and give no second model family. Its brief lands in the working folder or `scratch/`, and nothing in `feature` looks there.
*   **The pieces exist but are not wired.** The vendored copy is in the repo but unrouted (`docs/HANDOFF.md`). Eight of the nine personas in `skills/delegate/personas/` (all but `drift_report`) already have an `IF Mode: BRAINSTORM` section. But `delegate.ps1` always writes `Mode: REVIEW` into a lens prompt (`skills/delegate/scripts/delegate.ps1:1105`), so no lens can run in brainstorm mode today.
*   **A stage would tie it to `feature`.** The deferred plan (`docs/designs/feature-skill.md` Future Improvements) put brainstorming in front of `design` as a stage. That makes every brainstorm start a feature branch and state, even for an idea that ends up dropped or handled with `delegate` alone. The author prefers a separate skill (2026-12-04) so each user can pick the parts they want.

## Goals

*   **G1. Plain-language, standalone entry.** "Let's brainstorm X", "brainstorm an idea for X" and close paraphrases start the skill in any repo. No slash command or parameter is typed. No feature branch, `feature.ps1` state or feature in progress is needed. Pass: each phrase in a fresh session starts the skill, and "design a feature for X" still starts `feature`, not `brainstorm`.
*   **G2. Upstream's flow, with stated differences.** The skill follows the vendored `egm-brainstorm` steps in order: drill the problem in open-ended questions, readiness gate on the hypothesis, lenses and synthesis, iterate, finalize and hand off. Every place it departs from the vendored text is listed in its skill file, like `stages/design.md` does for `egm-draft`. The vendored file stays byte-identical to upstream (decision 001).
*   **G3. Non-Claude lenses through `delegate.ps1`.** Each lens is a `delegate.ps1 -Profile review` run in `Mode: BRAINSTORM`. The role comes from `models.json`, as for design review, so it is never a Claude model. No lens starts before the user confirms the hypothesis, and the lead says how many runs a round starts before starting them.
*   **G4. The brief is a file that `feature` finds.** The brief is saved at a fixed, documented path. When the user then asks `feature` to design that idea, the design stage reads the brief as its starting context: the problem, goals and alternatives come from it and are not asked again. `egm-draft` Step 6.1 (reconcile the draft against the brief) runs on it.
*   **G5. A new session can continue.** The brief and each round's lens reports are on disk, so a brainstorm interrupted by a closed session continues from the files, not from memory.

## Non-Goals

*   **`feature`-style state, gates and `reconcile`.** No `state.json`, recorded gates, locks or killed-run recovery. G5 asks only that the files survive. The waterfall question in `docs/HANDOFF.md` argues against adding more process weight.
*   **Changing the personas or the synthesizer.** The vendored files are used as they are. Which lenses run is a choice in the new skill, not an edit to them.
*   **Replacing `feature`'s design stage.** `feature` still drafts from chat when there is no brief.
*   **Publishing the brief as an RFC for a team.** Upstream's handoff option 0 writes the brief to `docs/designs/` for peer feedback. This is a one-developer setup with no team review step.
*   **A council inside the brainstorm by default.** Whether to offer one is an open question below. `feature` already offers councils on contested design choices.
*   **The `egm-lite` light path.** It is the next feature (`docs/HANDOFF.md`) and answers a different question: how small changes skip the full flow.
*   **Routing the installed plugin's `/egm:egm-brainstorm`.** It keeps working for anyone who types it. This skill does not call or change it.

## Open Questions

*   **Q1. Where the brief lives and how `feature` finds it.** In the target repo, committed or not? Under `docs/briefs/<name>.md`, `docs/features/<name>/`, or `.xagent/`? How `feature`'s `new` or design stage is pointed at it.
*   **Q2. How much state.** Only the brief and raw reports on disk, or a small run log so resume knows which lenses of a round finished.
*   **Q3. Which lenses, and on which roles.** Upstream's synthesizer runs seven personas, and in `Mode: BRAINSTORM` each persona takes one theme of upstream's lens table: `zoom_out` YAGNI and reuse, `design_critic` cost and quota, `comprehension` user experience, `implementation_readiness` migration, `codebase_details` observability, `structural` tech debt, `inventive_catalyst` contradictions. Seven runs per round, two at a time (two sandbox slots), may be more than a rough idea needs, and some themes (3 a.m. on-call, schema migration) rarely apply to a local tool.
*   **Q4. Script or no script.** A small `brainstorm.ps1`, or skill text that calls `delegate.ps1` directly. Either way, `delegate.ps1` needs a way to send `Mode: BRAINSTORM` (Q3 depends on how).
*   **Q5. Council.** Whether the skill offers a council on a contested hypothesis, as the deferred stage planned.
