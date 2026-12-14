# Usage report: delegate runs in this repo
_Generated 2026-12-13 by `python benchmarks/bench.py usage` from 493 runs, 2026-11-09 to 2026-12-11._

Every `delegate.ps1` run appends one line (model, profile, feature, seconds, tokens, exit code) to a log outside the repo. This report totals the runs made while building this repo, plus the throwaway test repos its checklists create. Runs in any other repo are left out.

A clean exit means the run finished; it says nothing about the quality of the result. Review rounds and the bugs the lead found are written up in `docs/test-plan.md` (the "Dogfooding `delegate`" rows and the manual checklist results).

## By feature

Runs from before the `feature` skill existed (its own design reviews and build) and one-off fixes carry no feature name. In this repo's history, `subtract-divide` and `power-and-mean` were throwaway sandbox repos for the `feature` manual checklist (2026-11-12), and `regress` and `feature` were the regression checks of build step 1 (2026-11-11). `light-cycle: <name>` rows are one light cycle's reviews and worker (run ids `lc-<name>-c1`, `-c2`, `-w`, `-d1` to `-d3`); `light-cycle (other)` holds any other `lc-` id.

| | runs | clean exits | timeouts | wall hours | median minutes | tokens excl. cache (M) | cache reads (M) |
|---|---|---|---|---|---|---|---|
| (no feature: `delegate` used directly) | 108 | 105 | 3 | 8.8 | 1.5 | 12.46 | 62.0 |
| `worker-sandbox` | 80 | 78 | 1 | 8.3 | 2.5 | 13.37 | 72.0 |
| `light-cycle` | 53 | 51 | 2 | 5.0 | 2.5 | 9.38 | 51.8 |
| `model-roles` | 53 | 53 | 0 | 4.5 | 1.9 | 8.99 | 64.5 |
| `sandbox-env` | 47 | 46 | 0 | 4.2 | 2.3 | 11.27 | 77.8 |
| `base-branch` | 33 | 30 | 2 | 6.2 | 4.7 | 5.09 | 54.3 |
| `brainstorm` | 33 | 33 | 0 | 2.3 | 2.6 | 5.48 | 29.1 |
| `sandbox-verify` | 27 | 27 | 0 | 2.6 | 3.8 | 4.94 | 26.9 |
| (brainstorm skill) | 23 | 23 | 0 | 0.9 | 2.5 | 2.07 | 8.2 |
| `subtract-divide` | 18 | 18 | 0 | 0.5 | 0.7 | 0.70 | 1.3 |
| `power-and-mean` | 11 | 11 | 0 | 0.2 | 0.7 | 0.49 | 1.0 |
| `regress` | 4 | 4 | 0 | 0.0 | 0.3 | 0.06 | 0.1 |
| `feature` | 2 | 2 | 0 | 0.0 | 1.5 | 0.19 | 0.9 |
| `light-cycle: guard-check` | 1 | 1 | 0 | 0.0 | 1.3 | 0.16 | 0.6 |

## By model and role

Rows are `<agent>/<model> (<profile>)`. The profile is the `delegate` role: `code` and `code-hard` write code; `review` is a read-only lens or preflight; `council` is one council seat.

| | runs | clean exits | timeouts | wall hours | median minutes | tokens excl. cache (M) | cache reads (M) |
|---|---|---|---|---|---|---|---|
| cursor/deepseek-v41-flash-1017-medium (review) | 104 | 103 | 0 | 7.8 | 2.9 | 32.01 | 127.3 |
| cursor/composer-2.5 (review) | 97 | 97 | 0 | 1.3 | 0.8 | 4.46 | 19.0 |
| cursor/composer-2.5 (code) | 95 | 91 | 3 | 10.7 | 2.8 | 12.96 | 128.2 |
| cursor/grok-4.7-medium (review) | 65 | 63 | 1 | 6.4 | 5.6 | 8.65 | 35.2 |
| cursor/glm-5.2-high (review) | 54 | 54 | 0 | 0.9 | 0.9 | 1.99 | 11.5 |
| cursor/grok-4.7-high (code-hard) | 27 | 24 | 3 | 12.7 | 23.7 | 8.35 | 102.7 |
| agy/gemini-4-neon-medium (review) | 18 | 18 | 0 | 0.8 | 2.7 | 2.30 | 10.0 |
| cursor/grok-4.7-high (review) | 11 | 10 | 1 | 1.9 | 9.8 | 1.84 | 4.8 |
| agy/gemini-3.8-flash-medium (review) | 5 | 5 | 0 | 0.0 | 0.1 | 0.12 | 0.0 |
| agy/gemini-4-argon-high (review) | 4 | 4 | 0 | 0.2 | 3.5 | 0.35 | 0.5 |
| cursor/glm-5.2-high (council) | 4 | 4 | 0 | 0.1 | 0.7 | 0.08 | 0.5 |
| cursor/grok-4.7-high (council) | 4 | 4 | 0 | 0.2 | 3.1 | 0.34 | 0.5 |
| agy/gemini-4-neon-high (council) | 2 | 2 | 0 | 0.0 | 1.3 | 0.26 | 0.8 |
| agy/gemini-3.8-flash-low (council) | 1 | 1 | 0 | 0.0 | 0.2 | 0.02 | 0.0 |
| agy/gemini-3.8-flash-medium (code) | 1 | 1 | 0 | 0.0 | 1.0 | 0.18 | 0.0 |
| cursor/grok-4.7-high (code) | 1 | 1 | 0 | 0.6 | 36.1 | 0.75 | 9.3 |

## Sandboxed or not

The worker sandbox became the default on 2026-11-16.

| | runs | clean exits | timeouts | wall hours | median minutes | tokens excl. cache (M) | cache reads (M) |
|---|---|---|---|---|---|---|---|
| AppContainer sandbox | 310 | 303 | 4 | 28.2 | 2.4 | 51.83 | 339.7 |
| no sandbox | 183 | 179 | 4 | 15.4 | 1.4 | 22.82 | 110.7 |

## Notes

- Tokens are as each CLI reports them (Cursor CLI or `agy`). Cache reads are listed apart because they are usually billed or rate-limited lower.
- The plans are flat-rate subscriptions, so there is no dollar cost per run; tokens and wall time are the cost measures.
- `agy` rows from 2026-12-04 on are read-only review lenses and council seats on Gemini, run under the 2026-12-01 Antigravity terms; earlier `agy` rows are trial runs from before the policy check (`docs/test-plan.md`, T0).
