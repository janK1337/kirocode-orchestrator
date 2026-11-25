# Verification

## Evidence or it did not happen

A claim that something works counts only with command output in the worker's report. Name the command, quote its result line, and let the reader judge. A report that says "tests pass" and shows nothing is unverified, and the orchestrator re-briefs the task with the gate commands spelled out.

Unverified work is worse than missing work: it looks finished, so nobody runs it again until the failure surfaces in a place that costs more to fix.

## Gate order

The full gate runs in this order, and a stage is reported whether it passed or not:

1. **typecheck** — the project's type checker over the changed code.
2. **lint** — the configured linter, on the changed files at minimum.
3. **tests** — the suite, or the targeted files when the suite is slow and the brief says so.
4. **build** — the production build, or the closest equivalent the project has.

Stop at the first failing stage only when a later stage would produce noise rather than information. Otherwise run all four, because two failures reported together save a round. When a project has no stage (no build step, for example), the report says so explicitly; an absent stage is never a pass.

Only the commands in the brief's `VERIFY` section count for a task. A broader suite may be run for confidence, but it does not replace the written check.

## Reviewer verdict

A reviewer ends its final message with a verdict token, alone on its own line, either:

VERDICT: PASS

or:

VERDICT: FAIL

`VERDICT: FAIL` whenever any HIGH or MEDIUM finding exists. A LOW finding alone leaves the verdict at `VERDICT: PASS` and is listed in `REVIEW`. Only the latest verdict is read; an earlier PASS never survives a later FAIL.

## Severities

Findings are graded `HIGH | MEDIUM | LOW`. Each one names a file and line, what is wrong, and the smallest change that fixes it. A finding with no location is not actionable and is treated as noise.

| Severity | Meaning |
|---|---|
| `HIGH` | Broken or blocking: a crash, data loss, a security hole, a leaked secret, a failing gate, or a stated acceptance criterion plainly unmet. |
| `MEDIUM` | Should fix before merging: wrong behaviour on a real edge case, a missing test for a stated criterion, an authorization check that is present but too broad. |
| `LOW` | Nice-to-have: naming, style, dead code, a clearer error message. Reported, not chased. |

## Artifacts

Runtime artifacts live under `.kiro/orchestration/<slug>/`, where `<slug>` is a short kebab-case name for the job. The directory is gitignored: it records how a job ran, not what it delivered.

| Path | Written by | Contents |
|---|---|---|
| `.kiro/orchestration/<slug>/plan.md` | orchestrator | Track, tasks with file ownership, waves `W1..Wn`, the `## Rounds` heading and its round lines. |
| `.kiro/orchestration/<slug>/briefs/T1.md…` | orchestrator | One file per task, the full eleven-section brief. |
| `.kiro/orchestration/<slug>/review.md` | reviewer | Findings by severity and the latest verdict. |
| `.kiro/orchestration/<slug>/verdict.json` | reviewer after a review; tester at the troubleshoot gate (`verify` step) | Machine-readable verdict: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `.kiro/orchestration/<slug>/gate.json` | tester at the deliver-feature gate steps (`verify`, `re-verify`) | The full-gate record: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `.kiro/orchestration/<slug>/repro.json` | debugger | The exact reproduction: command, input, observed output, expected output. |
| `.kiro/orchestration/<slug>/report.md` | orchestrator in chat mode; architect at the investigate workflow's report step | The final user-facing report, condensed from the workers' envelopes. |

Write the artifact only when the work reaches the stage that owns it. An empty `verdict.json` or a template `review.md` is worse than no file, because a later reader cannot tell an unfinished job from a finished one.
