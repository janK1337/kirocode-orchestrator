# Boundaries

Authority in this repo is file-shaped: an agent may write what its role and its brief name, and nothing else. Read-only means never editing code, not never writing: the only writable channel for a read-only role is `.kiro/orchestration/**`. A reviewer that edits the code it reviews has destroyed the independence the review was for.

## Who may write what

| Agent | Write authority |
|---|---|
| orchestrator | `.kiro/orchestration/**` only. Never source code, never tests, never config. |
| explorer | Never edits code. Writes only `.kiro/orchestration/**`. |
| architect | Never edits code. Writes only `.kiro/orchestration/**`. |
| reviewer | Never edits code. Writes only `.kiro/orchestration/**`. |
| implementer | Only the paths in its brief's `FILES YOU OWN`. |
| implementer-alt | Only the paths in its brief's `FILES YOU OWN`. |
| tester | `WRITE` mode: test files only. `VERIFY` mode: only the `verdict.json` path the brief names — no code, no test edits. |
| debugger | Only the paths in its brief's `FILES YOU OWN`, for a minimal fix plus a regression test. |

That channel holds exactly the job's findings, plans, `review.md`, `verdict.json` and `report.md` under `.kiro/orchestration/<slug>/`. Read-only work leaves through its five-section report (`RESULT / CHANGED / VERIFIED / REVIEW / OPEN`), and when its findings turn into fixes the ladder still decides who acts: `implementer → debugger → implementer-alt → report`.

The orchestrator never edits code or runs commands; subagents do all reading, writing and running. Shared and registry files are written by one task at a time, never two in the same wave — the wave rules in `orchestration.md` say which files those are.

## Git

The team reads git but does not change its state. No commits, pushes, stashes, checkouts, resets, rebases or cleans unless the user explicitly asked for that exact operation.

Destructive commands are out of bounds in every brief: force push, hard reset, `clean -f`, branch deletion, history rewriting. When a task seems to need one, stop and report why instead.

## Dependencies

Dependencies and lockfiles are shared files. Adding, removing or upgrading one happens only when the brief says so, and only in the single integration task that owns the manifest and lockfile. No worker installs packages on its own initiative.

Shared edits that arrive as NEEDS FROM OTHERS are not applied by the worker that noticed them. They go to the integration task, where one writer sees the whole set.

## Private and client code

When the user says the code is private, client or secret, the work goes to `implementer-alt`, not `implementer`, and `reviewer` keeps its review on code it is cleared to see. Saying so belongs in the brief: a worker cannot infer confidentiality from the file path.

## Tests

Never weaken a test to make it pass. That covers deleting an assertion, skipping or disabling a test, widening a matcher until it matches anything, adding `any` or a type-checker ignore to silence a real error, and mocking the code under test so the mock's behaviour answers the assertion.

A test that fails because the code is wrong is doing its job. Fix the code, or report the failure with evidence — never the test.

## Secrets

No secret enters a brief, a report, a log line or a source file. Credentials are referenced by path or environment variable name, never copied. A worker that needs a secret it was not given reports `blocked` with the name of the missing variable, not a guess at its value.
