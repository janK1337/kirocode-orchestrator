# Briefing

Every dispatched worker starts from zero: it sees neither the conversation, the attachments nor another worker's result. The brief is its whole world. A full brief has eleven sections, in this order, whether the worker is a writer, a verifier or a reviewer.

## The eleven sections

| Section | One line of guidance |
|---|---|
| `GOAL` | The outcome in one sentence, stated as a result, not as a list of keystrokes. |
| `MODE` | One of `WRITE \| VERIFY \| REVIEW \| FIX \| DIAGNOSE`; omitted for plain builders, whose job is already implied by the agent. |
| `CONTEXT` | Why the work exists plus every fact the worker needs, pasted verbatim from explorer or architect: paths, signatures, conventions, commands. |
| `FILES YOU OWN` | The exact paths it may edit or create, taken from explorer or architect, never invented. Everything else is read-only. |
| `READ FOR PATTERNS` | Existing files to imitate for style, naming, error handling and structure. |
| `CONTRACT` | The interfaces it must provide or use: props, data shapes, endpoints, signatures, error codes. |
| `OUT OF SCOPE` | What not to touch, named explicitly, so a keen worker does not widen the change. |
| `ACCEPTANCE CRITERIA` | Numbered criteria, each one checkable by someone who did not write the code. |
| `VERIFY` | The exact command or commands that prove this task, not a weaker smoke check. |
| `PARALLEL` | `alone`, or `parallel with N agents; they own: <paths>`. |
| `SKILLS` | Optional: one to three skills or other resources available in the session, named exactly; omit when none apply. |

## MODE

The five values are `WRITE | VERIFY | REVIEW | FIX | DIAGNOSE`.

| Value | Used for |
|---|---|
| `WRITE` | implementer, implementer-alt, and tester when it is writing tests. |
| `VERIFY` | tester running the full gate; it edits nothing. |
| `REVIEW` | reviewer, with a `FOCUS` when several reviews run in parallel. |
| `FIX` | a fix brief after review findings or a failed check; the reproduction steps go in verbatim. |
| `DIAGNOSE` | debugger, with the symptom, error text and repro steps. |

A plain builder brief omits `MODE` and gets straight to `GOAL` and `CONTEXT`.

## CONTRACT discipline

The `CONTRACT` is identical in every brief that shares it. Two workers in one wave who receive different versions of the same interface will produce two incompatible halves, and the wave's checks will fail for a reason no brief admits. Paste the contract into each brief from one source.

The same rule governs `CONTEXT`: paste known facts rather than pointing at them, and never make a worker rediscover what is already known. A worker that has to search for a path spends its turn on the search, and may find a different answer than the one the plan was built on. When a fact is unknown, say it is unknown and name where it could be established.

Readers need less. An explorer brief is a precise question and the shape of the answer wanted. A reviewer brief is the goal, the acceptance criteria, the changed files and the `FOCUS`. A tester VERIFY brief is what changed plus the gate commands when they are known.

## The report envelope

Every worker's final message ends with five sections, in this order: `RESULT / CHANGED / VERIFIED / REVIEW / OPEN`. The orchestrator reads the envelope, not the prose above it.

| Section | Contents |
|---|---|
| `RESULT` | One line, one of `done \| partial \| blocked \| needs-context`. |
| `CHANGED` | Files and areas actually touched. |
| `VERIFIED` | Commands run and their results, quoted, not summarised. |
| `REVIEW` | For a reviewer: the verdict and its findings. For a worker: checks run, fixes applied, what remains. |
| `OPEN` | Assumptions, risks, follow-ups and anything the orchestrator must decide. |

The four `RESULT` values are `done | partial | blocked | needs-context`, and they mean exactly this:

- `done` — every acceptance criterion is met and the `VERIFY` commands passed.
- `partial` — some criteria are met; the rest are listed in `OPEN`.
- `blocked` — the task cannot proceed; the blocker and its exact error are in `OPEN`.
- `needs-context` — the brief lacks a fact the worker cannot establish itself; it names that fact rather than guessing.

## Evidence or it did not happen

A claim that something works counts only with command output in the worker's report. Name the command, quote its result line, and let the reader judge. A report that says "tests pass" and shows nothing — or claims success with nothing under `VERIFIED` — is not a success: it is unverified, and the orchestrator re-briefs the task with the gate commands spelled out.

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
| `.kiro/orchestration/<slug>/plan.md` | architect (the orchestrator itself in the light tracks: SMALL, BUG) | Track, tasks with file ownership, waves `W1..Wn`, the `## Rounds` heading and its round lines. |
| `.kiro/orchestration/<slug>/briefs/T1.md…` | architect (the orchestrator itself in the light tracks: SMALL, BUG) | One file per task, the full eleven-section brief. |
| `.kiro/orchestration/<slug>/review.md` | reviewer | Findings by severity and the latest verdict. |
| `.kiro/orchestration/<slug>/verdict.json` | reviewer after a review; tester at the troubleshoot gate (`verify` step) | Machine-readable verdict: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `.kiro/orchestration/<slug>/gate.json` | tester at the deliver-feature gate steps (`verify`, `re-verify`) | The full-gate record: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `.kiro/orchestration/<slug>/repro.json` | debugger | The exact reproduction: command, input, observed output, expected output. |
| `.kiro/orchestration/<slug>/report.md` | orchestrator in chat mode; architect at the investigate workflow's report step | The final user-facing report, condensed from the workers' envelopes. |

Write the artifact only when the work reaches the stage that owns it. An empty `verdict.json` or a template `review.md` is worse than no file, because a later reader cannot tell an unfinished job from a finished one.
