# Changelog

All notable changes to this project are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow [Semantic Versioning](https://semver.org/): while the version starts with `0.`, the middle number goes up when a feature is added or a behaviour changes, and the last number goes up for fixes only.

Each feature's design is in `docs/designs/`, and its test results are in `docs/test-plan.md`.

## [Unreleased]

## [0.4.0] - 2026-12-13

### Added

- **Base branches.** A feature can record an optional `base` branch in `feature.json`; **finish** merges into that branch instead of `main`. Status scopes to a recorded base branch (briefs, features, unadopted docs, behind/ahead of `main`, hook state) and summarizes every base branch from `main`.
- **`feature.ps1 deliver`.** Runs the repo test suite on a base branch tip and merges it into `main` with trailer `Xagent-Delivery: base=<branch> sha=<tip>`; refuses when `main` is not merged into the base branch, tests fail, or a light cycle is open.
- **`feature.ps1 resolve-base` and `check-push`.** `resolve-base` picks a feature's base from the request, the brief, the feature record or the checkout (default `main`) and says which source won; `check-push` is what the `pre-push` hook runs.
- **`feature.ps1 commit-file`.** Commits one repo-relative file onto a branch (including off-checkout via a temporary worktree); used when an approved brief lands on its base branch.
- **`pre-push` hook** (`skills/feature/hooks/pre-push`). On pushes of `main`, refuses when base-branch commits are not covered by a delivery; installed with the first feature on a base branch and refreshed by `deliver`. Fails open if the checker is missing.
- **`brainstorm` on a base branch.** Approval resolves the base with `resolve-base`, writes `Base:` (and `Source:` when seeding from an existing doc), and commits the brief through `commit-file`; rough docs on the base branch can be adopted through a "Starting from an existing doc" step.
- **`light-cycle` on a base branch.** Start on `main` or a recorded base branch; `fix/<name>` is cut from and merged back into the resolved target (stored in `cycle.json` as `target` when not `main`).
- **`light-cycle` skill.** One guarded small fix on `main`: checklist, one goldfish checklist review, one plain-language approval, a sandboxed worker, a cross-family diff review, sandboxed tests, then a guarded `--no-ff` merge with trailer `Xagent-Cycle: <name>`. Design: `docs/designs/light-cycle.md`.
- `skills/feature/scripts/WorkGuard.psm1`: shared repo lock, open-cycle check and merge helper used by `feature.ps1` and `light-cycle.ps1`.
- Review standards `skills/delegate/personas/light-checklist-standard.md` and `skills/delegate/personas/light-diff-standard.md` for light-cycle checklist and diff reviews.

### Changed

- `feature.ps1 new` and `finish` refuse while a light cycle is open or another session holds the repo's work lock.
- `feature`'s and `brainstorm`'s skill text route `small fix: X` to `light-cycle`; an approved brainstorm brief records a route line when the idea fits a light cycle.
- `bench.py usage` groups light-cycle runs.
- `feature.ps1 status` lists open light cycles (`openCycles`), and `feature` reports them before asking anything about a new design.
- README: a section for the `delegate` skill, base-branch phrases, current run counts from the regenerated `benchmarks/REPORT.md`, and known issues found on the first trial in a private project.

## [0.3.0] - 2026-12-06

### Added

- **`brainstorm` skill.** Shapes a rough idea before design: it questions the idea, runs cross-vendor goldfish lenses on it in `Mode: BRAINSTORM` (at most two at a time, at least one on Gemini when `agy` is available), handles their objections with you, and writes a concepts brief. Work in progress lives under `.xagent/brainstorm/<name>/` and survives a closed session; an approved brief is committed to `docs/briefs/<name>.md` on `main`. It follows EGM's `egm-brainstorm`. Design: `docs/designs/brainstorm.md`.
- `delegate.ps1 -Mode brainstorm` (with `-Profile review`) and `brainstorm.schema.json`: a lens returns a free-form report instead of Blocker / Major / Nit findings. A run with an empty report fails instead of passing with nothing.

### Changed

- `feature`'s design stage drafts from a brief when one exists: it proposes the brief's name, and confirms the problem and goals from the brief instead of asking again. The brief is never given to the design-review lenses.
- New designs end with a line saying they were drafted with the `feature` skill and EGM; the five earlier designs got the same line.
- `bench.py usage` labels models as `<agent>/<model> (<profile>)`, groups `brainstorm` skill runs, and its notes cover Gemini runs since 2026-12-04. `benchmarks/REPORT.md` regenerated.
- README refreshed for Gemini, the `brainstorm` skill and current run counts.

## [0.2.0] - 2026-12-04

### Added

- **Model roles.** Each job a model does (worker, review lens, preflight, council seat, drift check) is a named role in `skills/delegate/models.json`. A role is an ordered list of agent and model candidates. Changing a model, or moving a role to another agent, means editing that file only. Design: `docs/designs/model-roles.md`.
- **Gemini through Antigravity (`agy`), for read-only roles.** Under Google's 2026-12-01 terms, the unmodified `agy` runs in the AppContainer sandbox as two review lenses (`design_critic`, `codebase_details`) and a third council seat. It signs in once with `delegate.ps1 -AgyLogin`; each run gets its own `agy` home holding a copy of only the login file; and only one `agy` run happens at a time. Gemini workers are not supported yet.
- **Quota fallback for Gemini.** Before an `agy` run, `delegate.ps1` reads `agy usage`. When the quota is at or below a floor (5% by default), or `agy` is not signed in or is busy, the run moves to the role's next candidate and the reason is reported. Paid overage is never used.
- `delegate.ps1 -Role` and `-From <n>`. A review lens that fails twice is rerun once on its role's second candidate; council seats fall back the same way.
- `feature.ps1 doctor` checks every role's candidates against the models Cursor and `agy` offer, and reports which role a missing model affects.
- A three-seat council (Grok, GLM, Gemini).
- `egm-brainstorm` and `egm-lite` vendored from EGM v0.2.0, for reference. No stage uses them yet.
- `benchmarks/REPORT.md`: a usage report built from this repo's own `delegate` runs (`python benchmarks/bench.py usage`).

### Changed

- **`models.json` uses a new shape (version 2).** Files in the old shape are refused with a message naming the new one. The skill and stage text no longer name any model id.
- Vendored EGM updated from 0.1.1 (`b7d9e27`) to v0.2.0 (`95a088f`). The personas and standards are unchanged; the draft, review, resolve and review-loop workflow text was updated.
- Sign-off may reuse the last phase's full-suite test run when only the feature's own records changed since.

### Fixed

- `delegate.ps1 -SandboxRun` removes probe worktrees and pid files left behind by killed runs.

## [0.1.0] - 2026-11-23

First public version.

### Added

- **`delegate` skill.** Sends a coding task to a Cursor CLI worker in its own git worktree, runs read-only goldfish reviews of a document or diff with other model families (Grok, GLM, DeepSeek), and convenes a multi-model council on a hard decision. Claude Code reviews every result before merging. A no-context preflight checks each task file before a worker starts, and a size gate splits tasks larger than about 20 minutes or 600 lines.
- **`feature` skill.** Takes a feature from design through review, plan and build to sign-off, with plain-language gates recorded in the repo. It resumes from disk after a killed session and ends with a drift check of the merged code against the locked design. Its design and review stages follow Google's [Elephant-Goldfish Model](https://github.com/google/elephant-goldfish-model) (EGM 0.1.1, vendored; see `THIRD_PARTY_NOTICES.md`). It can adopt an existing design doc with `-DesignDoc`. Design: `docs/designs/feature-skill.md`.
- **Worker sandbox.** Every Cursor worker, review lens and council seat runs in a Windows AppContainer that can write only to its own worktree. Needs Windows 11 build 26300 or later. Design: `docs/designs/worker-sandbox.md`.
- **Python environments for sandboxed workers.** Before a worker starts, `delegate` checks whether the sandbox can reach the Python runtime and packages the repo's tests need. If it cannot, `delegate` explains why, proposes a fix with its cost, and on the user's approval builds environments the sandbox can reach. Design: `docs/designs/sandbox-env.md`.
- **Tests run in the sandbox.** The lead's acceptance check (`feature.ps1 verify`) runs a worker's tests inside the sandbox, so code a worker wrote runs only in a container until it is reviewed and merged. A run on the host needs the user's approval each time. Design: `docs/designs/sandbox-verify.md`.

[Unreleased]: https://github.com/liarisnot/cross-agent-loop/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/liarisnot/cross-agent-loop/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/liarisnot/cross-agent-loop/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/liarisnot/cross-agent-loop/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/liarisnot/cross-agent-loop/releases/tag/v0.1.0
