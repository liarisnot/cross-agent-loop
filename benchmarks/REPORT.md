# Usage report: delegate runs in this repo
_Generated 2026-12-06 by `python benchmarks/bench.py usage` from 394 runs, 2026-11-09 to 2026-12-06._

Every `delegate.ps1` run appends one line (model, profile, feature, seconds, tokens, exit code) to a log outside the repo. This report totals the runs made while building this repo, plus the throwaway test repos its checklists create. Runs in any other repo are left out.

A clean exit means the run finished; it says nothing about the quality of the result. Review rounds and the bugs the lead found are written up in `docs/test-plan.md` (the "Dogfooding `delegate`" rows and the manual checklist results).

## By feature

Runs from before the `feature` skill existed (its own design reviews and build) and one-off fixes carry no feature name. In this repo's history, `subtract-divide` and `power-and-mean` were throwaway sandbox repos for the `feature` manual checklist (2026-11-12), and `regress` and `feature` were the regression checks of build step 1 (2026-11-11).

| | runs | clean exits | timeouts | wall hours | median minutes | tokens excl. cache (M) | cache reads (M) |
|---|---|---|---|---|---|---|---|
| (no feature: `delegate` used directly) | 108 | 105 | 3 | 8.8 | 1.5 | 12.46 | 62.0 |
| `worker-sandbox` | 80 | 78 | 1 | 8.3 | 2.5 | 13.37 | 72.0 |
| `model-roles` | 53 | 53 | 0 | 4.5 | 1.9 | 8.99 | 64.5 |
| `sandbox-env` | 47 | 46 | 0 | 4.2 | 2.3 | 11.27 | 77.8 |
| `brainstorm` | 33 | 33 | 0 | 2.3 | 2.6 | 5.48 | 29.1 |
| `sandbox-verify` | 27 | 27 | 0 | 2.6 | 3.8 | 4.94 | 26.9 |
| `subtract-divide` | 18 | 18 | 0 | 0.5 | 0.7 | 0.70 | 1.3 |
| (brainstorm skill) | 11 | 11 | 0 | 0.4 | 2.6 | 0.72 | 2.5 |
| `power-and-mean` | 11 | 11 | 0 | 0.2 | 0.7 | 0.49 | 1.0 |
| `regress` | 4 | 4 | 0 | 0.0 | 0.3 | 0.06 | 0.1 |
| `feature` | 2 | 2 | 0 | 0.0 | 1.5 | 0.19 | 0.9 |

## By model and role

Rows are `<agent>/<model> (<profile>)`. The profile is the `delegate` role: `code` and `code-hard` write code; `review` is a read-only lens or preflight; `council` is one council seat.

| | runs | clean exits | timeouts | wall hours | median minutes | tokens excl. cache (M) | cache reads (M) |
|---|---|---|---|---|---|---|---|
| cursor/composer-2.5 (review) | 84 | 84 | 0 | 1.0 | 0.7 | 3.87 | 16.5 |
| cursor/deepseek-v41-flash-1017-medium (review) | 82 | 82 | 0 | 6.6 | 3.2 | 25.41 | 102.6 |
| cursor/composer-2.5 (code) | 72 | 70 | 1 | 8.4 | 2.9 | 11.25 | 105.2 |
| cursor/grok-4.7-medium (review) | 53 | 51 | 1 | 5.4 | 5.9 | 7.15 | 26.7 |
| cursor/glm-5.2-high (review) | 46 | 46 | 0 | 0.8 | 0.9 | 1.78 | 10.9 |
| cursor/grok-4.7-high (code-hard) | 16 | 15 | 1 | 6.8 | 20.6 | 4.98 | 59.7 |
| agy/gemini-4-neon-medium (review) | 11 | 11 | 0 | 0.3 | 1.5 | 0.99 | 3.8 |
| cursor/grok-4.7-high (review) | 8 | 7 | 1 | 1.3 | 9.5 | 1.15 | 1.1 |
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
| AppContainer sandbox | 211 | 209 | 0 | 16.5 | 1.9 | 35.85 | 227.3 |
| no sandbox | 183 | 179 | 4 | 15.4 | 1.4 | 22.82 | 110.7 |

## Notes

- Tokens are as each CLI reports them (Cursor CLI or `agy`). Cache reads are listed apart because they are usually billed or rate-limited lower.
- The plans are flat-rate subscriptions, so there is no dollar cost per run; tokens and wall time are the cost measures.
- `agy` rows from 2026-12-04 on are read-only review lenses and council seats on Gemini, run under the 2026-12-01 Antigravity terms; earlier `agy` rows are trial runs from before the policy check (`docs/test-plan.md`, T0).
