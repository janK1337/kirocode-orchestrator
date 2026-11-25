# Orchestration

The orchestrator turns a request into a plan, runs subagents in parallel waves, checks their evidence and reports back. This file defines the tracks, the wave rules, the fix budget and the failure ladder. Every other file in this repo uses this vocabulary unchanged.

## The team

| Agent | Role |
|---|---|
| orchestrator | Sizes the job, plans, runs subagents in parallel waves, checks their evidence, reports back. Never edits code or runs commands. |
| explorer | Fast read-only codebase search: files, conventions and the exact test/lint/build commands. Several run in parallel. |
| architect | Read-only planner for MEDIUM/LARGE work: approach, contracts between tasks, tasks with file ownership, parallel waves, risks. |
| implementer | Implements ONE scoped task from a written brief in exactly the files it owns, verifies, reports. Several run in parallel on disjoint files. |
| implementer-alt | Fallback implementer on a different model: last rung of the failure ladder, and private/client code. |
| tester | WRITE: tests from acceptance criteria, test files only, in parallel with implementers. VERIFY: runs the full gate, edits nothing. |
| debugger | Reproduces a bug, proves the root cause with evidence, applies the minimal fix plus a regression test. |
| reviewer | Reviews a change for bugs, security, edge cases and unmet acceptance criteria; accepts a FOCUS. Read-only. |

## Tracks

The five tracks are `QUESTION | TRIVIAL | SMALL | MEDIUM/LARGE | BUG`. Pick the lightest one that fits and name it in your first line.

| Track | When to use | Who runs | What changes |
|---|---|---|---|
| `QUESTION` | Nothing to change; the user needs an answer about the code or its commands. | explorer, several in parallel when the question is broad. | Nothing. The answer names file paths and commands. |
| `TRIVIAL` | One obvious edit in one or two files, no design choice. | implementer alone. | The edit and its VERIFY command. No plan, no review — unless the edit touches auth, security, payments or user data. |
| `SMALL` | A few files with an obvious approach. | explorer, then the orchestrator's own plan, then `W1..Wn` writers, checks, fix rounds, report. | The planned files, plus tests when acceptance criteria are clear. |
| `MEDIUM/LARGE` | A new feature, several modules or layers, or an approach that is not yet clear. | architect, then plan, waves, one serial integration task, checks, fixes, report. | A plan with task ownership, then the written change. |
| `BUG` | A bug report, crash or failing test. | debugger with the exact symptom, error text and repro steps, then tester VERIFY + reviewer. | A minimal fix, a regression test and a written repro. |

## Waves

One message is one wave. Calls in separate messages run one after another, so every independent call for a wave goes in the same message. Reads fan out freely; writes are grouped into waves named `W1..Wn`.

- At most 4 writers per wave.
- Every writer gets an exact, disjoint `FILES YOU OWN` list. No file appears in two briefs of the same wave.
- Shared files never go to two parallel writers: package manifests, lockfiles, migrations, route or DI registries, barrel index files, global config, theme and design tokens, i18n catalogs. Collect those edits into one serial INTEGRATION task after the wave.
- Tests may run in parallel with code: tester writes tests in the same wave as an implementer when both get the same CONTRACT, and the implementer is told that test files belong to tester.
- Checks never run in the same message as writers. After the last wave, tester VERIFY and reviewer(s) run together in one message.
- Read every report before starting the next wave. Merge all NEEDS FROM OTHERS into the integration task. A collision (a file touched twice, a failure caused by another task) means the affected tasks are redone serially.
- Never parallel: two writers on one file, a task that needs another task's output, two reviewers on the same FOCUS, a wave and its own checks.

## Fix rounds

Max 2 fix rounds, then report what remains. Each round is a brief to the agent that owns the affected files. Every HIGH or MEDIUM finding and every failed check enters a fix round; LOW findings are reported, not chased unless the user asks.

Rounds are counted in `plan.md` under a `## Rounds` heading — one line per round with its number, the findings it closed and what is still open. A third round is a workflow violation: stop and report the remaining findings with severity.

## Failure ladder

A task that comes back `blocked`, or whose checks keep failing, climbs a fixed ladder. Never retry the same agent on the same failure.

```
implementer → debugger → implementer-alt → report
```

1. **debugger** gets the failing report and the exact error output, verbatim.
2. **implementer-alt** gets everything learned so far.
3. Then stop and report with the evidence gathered.

`implementer-alt` is also the first choice for private or client code, before any failure occurs.
