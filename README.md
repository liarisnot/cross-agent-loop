# cross-agent-loop

Claude Code skills for Windows that take a feature from design through review to merged code, with **Claude Code as the lead** and models from other vendors doing the reviews and the coding (Grok, GLM, DeepSeek and Composer through the Cursor CLI; Gemini through Google's Antigravity CLI, `agy`, for reviews only):

- **`feature`** runs the whole flow: design the feature with you section by section, review the design with cross-vendor reviewers and lock it, plan the tasks, build them, then test and sign off against the locked design. You approve each major gate in plain language. Its design and review stages build on Google's [Elephant-Goldfish Model](https://github.com/google/elephant-goldfish-model) (see [below](#built-on-googles-elephant-goldfish-model-egm)).
- **`delegate`** is the engine underneath, and also usable on its own (see [below](#the-delegate-skill)): it sends a coding task to a Cursor worker in an isolated, sandboxed git worktree, runs a read-only review of a document or diff with another model family (Grok, GLM, DeepSeek, Gemini), or convenes a three-seat multi-model council on a hard decision. Claude Code reviews every result and iterates before merging.
- **`brainstorm`** (optional) comes before `feature`: it questions a rough idea, has cross-vendor reviewers poke holes in it, and writes a short concepts brief that `feature` then drafts the design from. See [below](#the-brainstorm-skill).
- **`light-cycle`** runs one guarded small fix on `main` or a recorded base branch: a checklist, one goldfish checklist review, one approval in plain words, a sandboxed Cursor worker, a cross-family diff review, sandboxed tests, then a guarded merge with trailer `Xagent-Cycle: <name>`. See [below](#the-light-cycle-skill).

Without it, the options were Claude-only sub-agents, which share the author's blind spots and use up the Claude quota, or copying instructions and results by hand between tools.

## Large work on a base branch

Some work is too large for one feature and none of the pieces is working software on its own. Those pieces share a long-lived **base branch**: `feature new` records `base` in `feature.json` and cuts `feature/<name>` from it; **finish** merges back into the base branch, not into `main`. When the base branch holds a working increment, **deliver** runs the full suite on its tip and merges into `main` with a recorded trailer. Check out the base branch (or keep building a feature while briefs land on the base through off-checkout commits) and use the same plain-language entry phrases as on `main`.

The first feature on a base branch installs a `pre-push` hook (marker `# xagent-pre-push v1`). On a push of `main` it refuses when base-branch commits reached `main` without a delivery, so half-finished work is not published by a hand merge. It fails open if the checker is missing, and leaves a hook it did not write alone.

```text
                 brainstorm approve ──commit-file──►  <base> ──deliver──► main
                                                       ▲      │        (tested, trailer)
                         finish (merge, signed-off) ───┘      │ new -Base / auto
                                                              ▼
                                                        feature/<name>
                 light-cycle: fix/<name> from and back into the resolved target
```

**Vocabulary** (same words in status, scripts and stage files):

- **done** — signed off and merged into the feature's base branch
- **finish** — merge a signed-off feature into its base branch
- **deliver** — merge a tested base branch into `main`
- **delivered** — a base-branch increment reached `main` through `deliver`
- **shipped to main** — the feature's sign-off commit is an ancestor of `main`

Example requests: "design a feature for X on `<branch>`" (or put `Base: <branch>` in the brief); on the base branch, "small fix: X"; when the increment is ready, "deliver `<branch>`"; "status on `<branch>`" to see its features, briefs and how far it is behind `main`.

## Why this project

We develop on Windows and wanted one workflow: Claude Code leads, other vendors' models review the designs and write and review the code in isolated worktrees, and a feature goes from design to merge with the user approving each major step. Before building, we surveyed similar projects ([research §4 and §7](docs/research.md#7-landscape-survey-similar-projects-2026-11-09), November 2026). Parts of the loop existed, but nothing covered it end to end, and the most complete tools assumed Linux or macOS:

- Delegating to another vendor's CLI was well covered. The closest match, delegate-skills, even records native Windows runs, but it has no worktrees, council or design-to-merge flow.
- The feature-level frameworks (Superpowers, GitHub Spec Kit, BMAD and others) run every stage on Claude only. kodo, the closest to our `feature` skill, has no independent verification gate and bypasses permission checks.
- The heavier orchestrators that isolate workers do it with Linux or macOS sandboxing. Omnigent, for example, is documented as degraded on Windows, with no filesystem or network isolation.

So we built it for native Windows and PowerShell. That includes a worker sandbox based on Windows AppContainers.

**Built with itself.** Once the first `delegate` draft worked, the skills were built with themselves while they were still being written. Cross-vendor goldfish lenses run through `delegate` reviewed the `feature` skill's design. From its second build step on, Cursor workers wrote the code through `delegate`, with a goldfish preflight on each task file. The later features (`worker-sandbox`, `sandbox-env`, `sandbox-verify`, `model-roles`, `brainstorm`, `light-cycle`, `base-branch`) each ran through `feature`, from design to merge; the last two started from briefs written with `brainstorm`. `base-branch` was then tried on a private project, where a brainstorm was split into several features on a shared base branch and the first was built and merged into it. Their records are in `docs/features/`. What went wrong along the way, and what it fixed, is logged in the [test plan](docs/test-plan.md) (the "Dogfooding `delegate`" rows, the `feature` manual checklist and each feature's live checks).

**Which agent does what:** coding workers run on the Cursor CLI (`agent`) only. Gemini runs through Google Antigravity (`agy`) under the [2026-12-01 terms](docs/test-plan.md#t0-policy-check-antigravity) (FAQ wording checked 2026-12-02): the unmodified harness, in the AppContainer sandbox, for **read-only** roles (two review lenses, the third council seat, and brainstorm lenses). Gemini *workers*, which need shell commands inside the container, are still out of scope (P7). `agy` is optional: without it signed in, those roles fall back to their next Cursor candidate.

**Swappable models:** every job maps to a named **role** in `skills/delegate/models.json` (version 2). Change a model or move a role to `agy` by editing that file only; skill and stage commands pass `-Profile`, `-Persona`, or `-Seat`, not model ids. Run `feature.ps1 doctor` to verify candidates.

## Results so far

These numbers cover **only this repo**: the runs made while building it, plus the throwaway test repos its own checklists create. Runs the skills made in any other repo are left out. They come from the log `delegate.ps1` writes for every run, totalled in [benchmarks/REPORT.md](benchmarks/REPORT.md) (`python benchmarks/bench.py usage`).

- **493 `delegate` runs** from 2026-11-09 to 2026-12-11, 310 of them in the Windows AppContainer sandbox.
- **Building this repo:** 108 runs for the `feature` skill's own design reviews and build and for one-off fixes (made with `delegate` directly, before `feature` existed), then 80 for `worker-sandbox`, 47 for `sandbox-env`, 27 for `sandbox-verify`, 53 for `model-roles`, 33 for `brainstorm`, 53 for `light-cycle` and 33 for `base-branch`, each run through `feature`, plus 23 lens runs of the `brainstorm` skill. The rest are throwaway test repos from the checklists.
- **Who did what:** Composer 2.5 wrote most of the code (95 runs) and ran the quick comprehension checks (97). DeepSeek V4.1 Flash ran the readiness reviews (104). Grok 4.7 and GLM 5.2 were the design and code reviewers (119 runs together) and council seats. Grok 4.7 high took the 27 hardest coding tasks. Since 2026-12-04, Gemini through `agy` ran 30 read-only runs: 27 review lenses and 3 council seats.
- **Reliability:** 482 of 493 runs finished cleanly; 8 timed out.

A clean finish says nothing about quality. The quality side is written up, not counted, in the [test plan](docs/test-plan.md): the lead's probes found real bugs that the workers' passing tests missed (rows D11 and D14), and the first real use of `feature` found seven problems (S1-S7) that three rounds of design review had not caught. Treat all of this as one project's experience, not a benchmark.

## Constraints

- **Local only** (for now): no cloud agents, no Cursor Cloud Agents API.
- **Subscriptions**: Pro-level (~$20/mo) on Claude and Cursor for the automated loop; optionally a Google account signed in to Antigravity for the Gemini roles.
- **Platform**: Windows 11 build 26300 or later, PowerShell 7 + Git Bash.
- **Pester**: 5.5 or later, installed for all users (needed to run the test suites).

## Sandbox

### Requirements

- Windows 11 build 26300 or later (AppContainer support).
- Pester 5.5+ for all users.
- A Cursor CLI install under `%LOCALAPPDATA%\cursor-agent`.
- Optional: the Antigravity CLI under `%LOCALAPPDATA%\agy`, signed in once inside the sandbox with `delegate.ps1 -AgyLogin` (`-AgyLogout` removes the login).
- Three free drive letters (`D`–`Z`) reserved on first use.
- `uv` on the host for repos with Python projects run in the sandbox (the skill builds their environments with it and does not install it).

### Setup

The first sandboxed `delegate.ps1` run fails until drive letters are reserved. Approve three letters, then run:

```text
pwsh -NoProfile -File <skills dir>/delegate/scripts/delegate.ps1 -SandboxCheck -Reserve <a>,<b>,<c> -Repo <repo>
```

`<skills dir>` is the folder `### Installation` installs the skills into. With `-Repo`, the command also runs the sandbox canary in a detached worktree. Add per-user toolchain paths in `%LOCALAPPDATA%\xagent\sandbox.json` if workers need them.

**In File Explorer** the three reserved drives (for example Z, Y and X) show the name of the drive they live on, such as "OS". They belong to the sandbox: the first is the Cursor runtime, the other two are run slots, mapped with `subst` into `%LOCALAPPDATA%\xagent\sandbox`. Windows can't give a `subst` drive its own name or icon without clearing the host drive's label, so they keep it. `-SandboxCheck -Release` removes them.

### What it blocks

- Reading or writing outside the worktree, the run home, installed system tools and paths on the read list.
- The user's profile, other repos, other drives and `~\.ssh`.
- Host `localhost` (unless an admin loopback exemption was added for a slot).
- `git add`, `git commit` and hook or config changes under `.git`.
- `taskkill.exe` inside the container (it hangs; use `Stop-Process -Force`).

It does **not** block the network; reading the user's registry (including user environment variables — do not keep secrets there); or the Cursor login copied into each run's home for the session.

### Uninstall

When you no longer want sandboxing:

```text
pwsh -NoProfile -File <skills dir>/delegate/scripts/delegate.ps1 -SandboxCheck -Release
```

This removes the letter mappings, slot containers and runtime cache. It keeps the read list in `sandbox.json` and prints any loopback exemption still registered for a slot SID, with the admin command to remove it.

## Layout

| Path | Contents |
|---|---|
| [docs/research.md](docs/research.md) | Research findings (Nov 2026): APIs and CLIs, existing harnesses, shared-channel options |
| [docs/design.md](docs/design.md) | Draft design of the `delegate` skill and the dev loop |
| [docs/designs/](docs/designs/) | Locked design of each feature (`feature-skill.md` is the `feature` skill itself), with as-built notes folded in |
| `docs/features/<name>/` | Each feature's plan, decisions, gates and review reports |
| [docs/test-plan.md](docs/test-plan.md) | Feasibility tests, the `feature` manual checklist and each feature's live checks |
| [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) | Licenses and attribution for vendored third-party material (Google EGM, Apache-2.0) |
| [benchmarks/REPORT.md](benchmarks/REPORT.md) | Usage totals of every `delegate` run in this repo (`bench.py usage`); the head-to-head mode in `bench.py` is dormant |
| `skills/delegate/` | Claude Code skill: `SKILL.md` + `scripts/delegate.ps1` |
| `skills/feature/` | Claude Code skill: router, stages, `feature.ps1`, `WorkGuard.psm1`, the `pre-push` hook, schemas, and the vendored EGM workflow (`egm/`) |
| `skills/brainstorm/` | Claude Code skill: shape a rough idea into a concepts brief before design |
| `skills/light-cycle/` | Claude Code skill: one reviewed checklist, one approval, one guarded merge for small fixes on `main` or a base branch |
| `docs/briefs/` | Approved concepts briefs, committed on `main` or on their base branch, for `feature` to draft from |

## Status

Current version: **0.4.0**. What changed in each version is in [CHANGELOG.md](CHANGELOG.md); releases are tagged `v<version>` on GitHub.

- [x] Research and feasibility tests (see the [test plan](docs/test-plan.md))
- [x] T0 Antigravity policy check (2026-12-01 terms: `agy` allowed unmodified; read-only automation in sandbox)
- [x] `delegate` skill: workers, goldfish review lenses and a model council through the Cursor CLI
- [x] `feature` skill v1: design, review, plan, build and sign-off with recorded gates
- [x] Worker sandbox (Windows AppContainer), per-repo Python environments, tests run in the sandbox
- [x] First trial on a real repo outside this one (a private project, on a base branch)
- [x] Swappable models through one config file (`models.json` roles, lenses, council map)
- [x] Gemini through Antigravity for read-only roles (review lenses, a council seat)
- [x] `brainstorm` skill: shape a rough idea into a brief before design
- [x] A lighter path for small changes (`light-cycle`, around EGM's `egm-lite`)
- [x] Base branches for work too large for one feature (`deliver`, `pre-push` hook)
- [ ] Plugin packaging

### Known issues

- Pester's HKCU test registry is denied inside the sandbox; sandboxed task tests set `TestRegistry.Enabled = $false`.
- This repo's own full test suite needs a host run (some `delegate` tests read the host drive), which `feature` asks you to approve.
- Cursor's bundled Node hangs on piped child spawns inside an AppContainer; the sandbox runtime uses a patched copy of `node.exe` until Node ships libuv 1.53.
- Under some Python environments, pytest's `tmp_path` fails inside the sandbox (access denied on a folder made with mode `0o700`); run those tests on the host for now (test plan, S1).
- A worker whose Cursor connection drops is noticed only at its time limit (up to an hour); a stall watchdog is planned (test plan, S2).
- After a hand merge of a base branch into `main` that fast-forwarded, the push refusal suggests `deliver`, which cannot help; reset `main` instead (test plan, F2).

## The `feature` skill

`feature` takes one feature from a problem statement to a merge into `main`, or into its base branch (see [Large work on a base branch](#large-work-on-a-base-branch)). You speak in plain language; Claude Code is the lead, Cursor workers code through `delegate`, and you approve each major gate. State lives in the repo (`feature/<name>`, `docs/features/<name>/`, `docs/designs/<name>.md`), so work survives `/clear` and new sessions.

### Built on Google's Elephant-Goldfish Model (EGM)

The design half of `feature`, and the reviewer personas in `delegate`, come from **[Elephant-Goldfish Model (EGM)](https://github.com/google/elephant-goldfish-model)**, an Apache-2.0 Claude Code plugin published by Google. We vendored it at commit `b7d9e27` (2026-11-09) and updated it to v0.2.0 (`95a088f`) on 2026-12-04. EGM is "not an officially supported Google product", and nothing here implies endorsement by Google or its authors. The full file list, upstream paths and license are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md); the reasoning is in [decision 001](docs/decisions/001-vendor-egm-workflow.md).

**EGM terms you will see in this repo:**

| Term | Meaning |
|---|---|
| Elephant | The lead (Claude Code here), which holds the whole conversation's context. |
| Goldfish | A reviewer or worker that sees only one document or task file and no conversation history, so it notices what the elephant left unsaid. |
| Lens / persona | One goldfish reviewer's angle: zoom out, comprehension, design critic, implementation readiness, inventive catalyst, codebase details, structural, style. Each is a prompt file in `skills/delegate/personas/`. |
| Standard | A checklist a persona applies (implementation readiness, zoom out, feature spec). |
| Synthesizer | Merges the lenses' findings into one deduplicated report ranked Blocker / Major / Nit. |
| Phases 5-9 | EGM's review phases: 5 initial zoom out, 6 comprehension, 7 critic, 8 intermediate zoom out, 9 implementation readiness. Review records name them ("stage 9 round 2"). |
| Drift report | A check of what was built against the design. |

**What we use unchanged:** EGM's draft, review, review-loop and resolve workflows, `egm-brainstorm` (followed by the `brainstorm` skill), `egm-lite` (vendored for reference; no stage uses it yet), the synthesizer, the execution instructions (all under `skills/feature/egm/`), the eight reviewer personas and three standards (under `skills/delegate/personas/`). These files are byte-identical to upstream.

**What we changed, and why:**

- **Wrapped, not edited.** EGM's skills set `disable-model-invocation`, so only a typed `/egm-*` command can start them. To keep plain-language entry, `feature` ships a copy of the workflow text, and its own stage files (`skills/feature/stages/design.md`, `design-review.md`) tell the lead to follow it "with these differences": write into the feature's design doc instead of `design_draft.md`, commit each approved section, never ask for a slash command.
- **Reviewers from other model families.** Where EGM spawns a Claude subagent for each lens, `feature` and `brainstorm` run each lens through `delegate` on a Cursor model (Grok, GLM, DeepSeek) or on Gemini through `agy`, read-only and sandboxed, so the reviewer does not share the author's blind spots. The lead does the synthesizer's job itself, following EGM's synthesizer text.
- **Recorded gates.** EGM's checkpoint questions stay chat questions. Only three gates (design-locked, plan-approved, signed-off) are recorded, with the user's own words, so work resumes from disk.
- **One adapted file.** `skills/delegate/personas/drift_report.md` is rewritten from EGM's drift-report skill into a single read-only pass over the locked design and the branch diff, returning missing, added and changed behaviour for sign-off. Its header states the changes (Apache-2.0 §4(b)).
- **Ideas reused without copying text:** the Blocker / Major / Nit format (`skills/delegate/review.schema.json`) and the anti-sycophancy rules in the council prompt. `delegate`'s goldfish preflight applies the goldfish idea to worker task files: a no-context model reads the task file before a worker runs.
- **Wrapped the same way:** `brainstorm` follows `egm-brainstorm` with its own differences (lenses through `delegate`, at most two at a time, the brief saved under `docs/briefs/` for `feature` to read).
- **Ours, not EGM's:** EGM stops at a reviewed design doc. The plan, build and sign-off stages, `feature.ps1` (state, resume after a killed session, locks), the multi-model council and the worker sandbox are this project's.

**Tracking upstream:** each month we compare upstream `HEAD` with the pinned commit (`95a088f`, EGM v0.2.0), per vendored file. Unchanged files are copied over when upstream changes; the adapted file is merged by hand.

**Example entry phrases** (paraphrases count; the skill must not fire on sentences that only mention a feature):

- design a feature for X
- let's design X
- review the design
- lock the design
- plan it
- plan the feature
- approve the plan
- build it
- continue
- check in every phase
- test and sign off
- sign off
- where are we?
- status
- get a second opinion on …
- convene a council
- go back to the design
- go back to the plan
- abandon this feature
- deliver `<branch>`
- status on `<branch>`
- adopt `<file>` (start a design from an existing doc on the base branch)

**Stages and gates:**

```text
design --> design-review --[GATE design-locked]--> plan --[GATE plan-approved]-->
build (phase 1..n) --> signoff --[GATE signed-off]--> done
                       any stage --> abandoned (user asks)
```

| Stage | Done when | Gate to leave |
|---|---|---|
| `design` | all sections of `docs/designs/<name>.md` approved | none |
| `design-review` | goldfish findings resolved | **design-locked** |
| `plan` | the plan imported and readiness-checked | **plan-approved** |
| `build` | every task merged into `feature/<name>` and each phase's test passes | none (opt-in phase check-ins and problem stops pause it) |
| `signoff` | full tests pass and the final check is shown | **signed-off**, then merge into `main` or the feature's base branch |

### Installation

1. Copy or clone this repo anywhere (`<repo>`).
2. Link or copy `skills/delegate`, `skills/feature`, `skills/brainstorm` and `skills/light-cycle` into `~\.claude\skills\`. Junctions point at your checkout so skill edits in a feature apply immediately; use a copy if a feature will change `skills/` itself. `brainstorm` needs `feature` and `delegate` installed beside it (for the vendored EGM text and lens runs). `light-cycle` needs `feature` and `delegate` installed beside it (it imports `feature`'s scripts and runs `delegate.ps1`).
   - `New-Item -ItemType Junction -Path "$env:USERPROFILE\.claude\skills\feature" -Target "<repo>\skills\feature"`
   - Same for `delegate`, `brainstorm` and `light-cycle`.
3. Run `pwsh -NoProfile -File <repo>/skills/feature/scripts/feature.ps1 doctor` and add the permission rules it prints (one each for `feature.ps1` and `delegate.ps1`, and one for `light-cycle.ps1` once `skills/light-cycle` is linked).
4. Optional for the manual sandbox only: a real `python` on `PATH` (not the Windows Store alias).

Logs from `delegate` land in `%LOCALAPPDATA%\xagent\` regardless of where the skills are installed.

The `pre-push` hook is not part of installation: `feature` installs it in a repo with the first feature on a base branch, and `status` reports it as present, absent or foreign.

## The `delegate` skill

`delegate` is what the other skills use to reach other vendors' models, and you can use it on its own. Ask Claude Code in plain language: "delegate this to Cursor", "get a second opinion on this diff from another model", "convene a council on X". Claude Code stays the lead: it writes the task file, launches the run through `skills/delegate/scripts/delegate.ps1`, reviews what comes back, and merges only what it accepts.

It does three kinds of run:

- **Worker:** a Cursor CLI agent codes one task in its own git worktree (`<repo>.xagent/<id>`, branch `xagent/<id>`) inside the AppContainer sandbox. A no-context **preflight** reads the task file first and flags gaps; a **size gate** splits tasks larger than about 20 minutes or 600 lines. The lead can resume the same worker conversation to ask for changes.
- **Review lens:** a read-only goldfish review of one document or diff by a persona from `skills/delegate/personas/` (zoom out, comprehension, design critic and others), returning Blocker / Major / Nit findings. Lenses run on other model families (Grok, GLM, DeepSeek, Gemini), never on Claude.
- **Council:** three read-only seats on different model families answer one neutral question, in up to three rounds; Claude Code fact-checks them and brings any real disagreement to you instead of settling it alone.

Which model does which job is set by roles in `skills/delegate/models.json` (see [Swappable models](#why-this-project)). Each run writes a JSON summary and logs under `%LOCALAPPDATA%\xagent\`; `python benchmarks/bench.py usage` totals them. Worktrees are removed with `-Cleanup`. Details, including every parameter, are in `skills/delegate/SKILL.md`.

## The `brainstorm` skill

`brainstorm` is optional and standalone: it questions a rough idea, runs cross-vendor goldfish lenses in `Mode: BRAINSTORM` through `delegate`, and writes a concepts brief. Work in progress stays under `<repo>/.xagent/brainstorm/<name>/`; when you approve the brief, it is saved to `docs/briefs/<name>.md` and committed on `main`, or on the base branch it names (`Base: <branch>`). Say "design a feature for it" later and `feature` reads that brief instead of asking the problem again. A brief does not have to become a feature.

Example entry phrases: let's brainstorm X, brainstorm an idea for X, continue the brainstorm, approve the brief. "Design a feature for X" still starts `feature`, not `brainstorm`.

## The `light-cycle` skill

`light-cycle` is for one small, guarded fix on `main` (or a recorded base branch) when a full `feature` run would be too heavy. You describe the fix in plain language; Claude Code is the lead. The cycle writes a checklist and `files.json`, runs one goldfish checklist review (`light-checklist-standard.md`), asks once for approval, then runs a sandboxed Cursor worker through `delegate`, a cross-family diff review (`light-diff-standard.md`), tests in the sandbox, and a guarded merge. The merge is a `--no-ff` commit on the target branch with trailer `Xagent-Cycle: <name>`; the script refuses unless reviews, approval and tests match the final commit. Work in progress lives under `<repo>/.xagent/light-cycle/<name>/` on branch `fix/<name>` (you stay on the target branch until merge). Say `drop the cycle` to stop and clean up review runs.

Example entry phrases: `small fix: X`, `fix X with a light cycle`, `light cycle for X`, `drop the cycle`. "Design a feature for X" still starts `feature`. Caps per cycle: 2 checklist-review rounds, 3 worker runs, 3 diff reviews, 12 model runs (`delegate` launches), 600 changed lines in the whole diff, 200 lines in the envelope outside `primary`. When the checklist names a change that fits the really-a-feature criteria in `skills/light-cycle/criteria.md` (stored-format changes, large scope, guard paths and the like), the checklist review stops the cycle and suggests a `feature` instead. Only one light cycle or one `feature` may be in progress per repo at a time.

## License

Apache License 2.0 (see [LICENSE](LICENSE) and [NOTICE](NOTICE)). Third-party material and its attribution are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
