# Orchestration guide

The operator manual for the eight-agent team. It assumes the methodology in [orchestration.md](../.kiro/steering/orchestration.md) and shows how a human drives it: which track to pick, what a good brief and a good report look like, how findings and failures move between agents, and what lands on disk.

The vocabulary is fixed. Tracks are `QUESTION | TRIVIAL | SMALL | MEDIUM/LARGE | BUG`; a brief has eleven sections; every worker report uses the five-section envelope; a review ends in a verdict token. Use these words unchanged in chat, in briefs and in artifacts.

## Tracks

Pick the lightest track that fits and name it in your first line. Ties go to the lighter track; anything touching auth, security, payments or user data takes the heavier one.

| Symptom | Track | Who runs | What changes |
|---|---|---|---|
| A question about how the code works, or which command to run; no edit wanted. | `QUESTION` | Explorers, several in parallel when the question is broad; an architect only to synthesize a long investigation. | Nothing. The answer names file paths and commands. |
| One obvious edit in one or two files, no design choice. | `TRIVIAL` | Implementer alone. | The edit and its VERIFY command. No plan, no review, unless the edit touches auth, security, payments or user data. |
| A few files with an approach obvious from the code. | `SMALL` | Explorer → the orchestrator's own plan → implementer and tester wave(s) → tester VERIFY and reviewer → fix rounds. | The planned files, tests when the criteria are clear, and the report. |
| A new feature, several modules or layers, or an approach that is not yet clear. | `MEDIUM/LARGE` | Architect → plan → waves → one serial integration task → checks → fix rounds. | A plan with task ownership, then the written change and tests. |
| A bug report, a crash or a failing check. | `BUG` | Debugger with the exact symptom, error text and repro steps → tester VERIFY and reviewer. | A minimal fix, a regression test and `repro.json`. |

**QUESTION — "Where are HTTP routes registered?"**
Two explorers in one message: one maps the router files, one returns the test, lint and build commands. No architect is needed for a question this small. The answer cites `src/http/app.ts:24` and `src/http/routes.ts:7`, and nothing in the tree changes.

**TRIVIAL — rename `fetchUser` to `getUser`.**
One implementer owns `src/users/api.ts` and `src/users/page.tsx`. The brief carries GOAL, FILES YOU OWN, ACCEPTANCE CRITERIA and VERIFY; no plan and no review, because the rename touches no auth, payment or user data. `npm run typecheck && npm test -- users` passes and its output is the evidence.

**SMALL — add a `limit` parameter to the existing search endpoint.**
Two explorers (handler and test conventions) → a one-wave plan in `plan.md` → implementer on `src/search/handler.ts` beside tester WRITE on `tests/search/handler.test.ts`, both given the same CONTRACT → tester VERIFY and reviewer in one message → one fix round for a MEDIUM finding → report.

**MEDIUM/LARGE — saved searches with storage, API and UI.**
Architect writes approach, contracts, task ownership and waves to `plan.md` → W1 API and tests, W2 UI, then the serial integration task for the route registry → tester VERIFY plus two reviewers with a FOCUS each (correctness; security) → fix rounds → report. A job this size may start from a spec under `.kiro/specs/saved-searches/`; see [Specs](#specs).

**BUG — CI fails on "monthly report includes the last day of the month".**
Debugger gets MODE DIAGNOSE, the failing command, the assertion text verbatim and the fixture path. It writes `repro.json`, proves the boundary error, fixes it and adds a regression test → tester VERIFY runs the gate and writes `verdict.json` → reviewer writes `review.md` → report.

## Writing a brief

A worker starts from zero: it sees neither the conversation nor another worker's report. The brief is its whole world. Every brief has the same eleven sections, in this order: `GOAL, MODE, CONTEXT, FILES YOU OWN, READ FOR PATTERNS, CONTRACT, OUT OF SCOPE, ACCEPTANCE CRITERIA, VERIFY, PARALLEL, SKILLS`. The full rules are in [briefing.md](../.kiro/steering/briefing.md); the table below is the quality bar for each section.

| Section | Quality rule | Defect it prevents |
|---|---|---|
| `GOAL` | One sentence stated as an outcome ("every request carries an id"), not as keystrokes. | A worker that follows steps without knowing when it is done. |
| `MODE` | One of `WRITE \| VERIFY \| REVIEW \| FIX \| DIAGNOSE`; omitted only for a plain builder. | A verifier that edits, or a writer that stops at analysis. |
| `CONTEXT` | Why the work exists, plus every known fact pasted verbatim: paths, signatures, commands, the exact error. Say "unknown" where it is unknown, and where it could be established. | A worker spending its turn rediscovering a fact, or building on a different answer than the plan assumed. |
| `FILES YOU OWN` | Exact paths, marked `(new)` where it creates, taken from explorer or architect. Disjoint from every brief in the same wave. | Two writers on one file, or a worker widening its own scope. |
| `READ FOR PATTERNS` | Named existing files that show the house style: naming, error handling, logging, test setup. | A correct change that does not look like the codebase. |
| `CONTRACT` | Interfaces verbatim, identical in every brief that shares them: signatures, headers, payloads, error codes. | Two incompatible halves that fail checks for a reason no brief admits. |
| `OUT OF SCOPE` | Named files and topics to leave alone: shared files, generated code, other modules. | A keen worker refactoring beyond its task. |
| `ACCEPTANCE CRITERIA` | Numbered, each one checkable by someone who did not write the code, including the edge cases. | A worker that cannot self-check and a reviewer with nothing to review against. |
| `VERIFY` | The exact commands that prove this task, not a weaker smoke check; the gate stages it must pass. | "Tests pass" with no command behind it. |
| `PARALLEL` | `alone`, or `parallel with N agents; they own: <paths>`, matching the wave. | A worker that waits for, or collides with, a sibling. |
| `SKILLS` | One to three installed skills, named exactly. | A worker missing the method the job needs. |

Two rules decide whether a brief is usable at all. The `CONTRACT` comes from one source and is pasted, never paraphrased: two versions in one wave produce two incompatible halves. And `CONTEXT` carries the facts instead of pointing at them: a worker sent to search for a path may come back with a different answer than the plan was built on.

### Example brief

The block below is one complete brief for a SMALL task in a made-up Express app. It is an example, and every path in it belongs to that project. Note the numbered criteria, the exact commands, and that the test file is named because no tester shares this wave.

```
GOAL: Every HTTP request to the API carries a request id that is echoed to the client and included in exactly one access log line.
MODE: WRITE
CONTEXT: Support cannot correlate a client report with a log line. `src/http/app.ts` builds the Express app; `requestLogger` there already emits one JSON line per request and reads `res.locals.requestId`. `src/middleware/logger.ts` shows the middleware shape and the log fields. Node 22, Express 4, TypeScript strict; `crypto.randomUUID` is available.
FILES YOU OWN: `src/middleware/requestId.ts` (new), `src/http/app.ts`, `test/middleware/requestId.test.ts` (new)
READ FOR PATTERNS: `src/middleware/logger.ts` (middleware shape and log call), `test/http/health.test.ts` (supertest setup)
CONTRACT: Header `x-request-id`. An incoming value is kept when it matches /^[A-Za-z0-9._-]{1,128}$/; otherwise generate a UUID v4. Set the header on every response and attach the id to `res.locals.requestId`. The access line is {"level":"info","msg":"request","requestId":"<id>","method":"GET","path":"/health","status":200,"durationMs":3}.
OUT OF SCOPE: Route handlers, logger formatting, auth, CORS, `package.json` and the lockfile.
ACCEPTANCE CRITERIA:
1. A request with `x-request-id: abc-123` receives `x-request-id: abc-123`.
2. A request without the header receives an RFC 4122 v4 UUID in `x-request-id`.
3. A value with invalid characters or more than 128 characters is replaced by a generated UUID.
4. Exactly one access log line per request carries the same id plus method, path, status and durationMs.
5. `GET /health` still returns 200 with {"status":"ok"}.
6. Tests cover criteria 1-3 and fail when the response header is absent.
VERIFY: npm run typecheck && npm test -- request-id && npm run lint -- src/middleware/requestId.ts src/http/app.ts
PARALLEL: alone; no other writer owns these paths.
SKILLS: input-validation, structured-logging
```

### Example report

Every worker's final message ends with the envelope `RESULT / CHANGED / VERIFIED / REVIEW / OPEN`. This is a complete report for the brief above.

```
RESULT: done
CHANGED:
- src/middleware/requestId.ts (new): validates or generates the id, sets res.locals and the response header.
- src/http/app.ts: mounts requestId before requestLogger.
- test/middleware/requestId.test.ts (new): 6 cases, including invalid-character and 129-character headers.
VERIFIED:
- `npm run typecheck` -> `tsc --noEmit` exited 0.
- `npm test -- request-id` -> `Tests  6 passed (6)`.
- `npm run lint -- src/middleware/requestId.ts src/http/app.ts` -> `0 problems`.
REVIEW: All six criteria met; no fixes were needed after the first green run. The logger already read res.locals.requestId, so criterion 4 is covered by the app-level test.
OPEN: The regex accepts dots and underscores. Values from an upstream gateway that uses other characters are replaced rather than rejected. No shared file was touched.
```

## Reading a report

The orchestrator reads the envelope, not the prose above it. Each section has one job.

| Section | Read it as | What makes it unacceptable |
|---|---|---|
| `RESULT` | One of `done \| partial \| blocked \| needs-context`, with the exact meaning below. | `done` with nothing under `VERIFIED`. |
| `CHANGED` | Files and areas actually touched. Compare them with `FILES YOU OWN`. | A path outside the owned list, which is a boundary violation rather than a change to merge. |
| `VERIFIED` | Commands run and their result lines, quoted. | A summary such as "tests pass", or a broader suite offered in place of the brief's VERIFY commands. |
| `REVIEW` | For a reviewer: the verdict token and findings with severity and `path:line`. For a worker: checks run, fixes applied, what remains. | No `VERDICT:` token; a finding with no location; a PASS beside a HIGH or MEDIUM finding. |
| `OPEN` | Assumptions, risks, follow-ups, `NEEDS FROM OTHERS`, and decisions the orchestrator must make. | Silence about a known risk or an unowned shared-file edit. |

The four `RESULT` values mean exactly this:

- `done` — every acceptance criterion is met and the `VERIFY` commands passed.
- `partial` — some criteria are met; the rest are listed in `OPEN`.
- `blocked` — the task cannot proceed; the blocker and its exact error are in `OPEN`.
- `needs-context` — the brief lacks a fact the worker cannot establish itself; it names that fact rather than guessing.

Evidence is a command name plus output, quoted. "Tests pass" is not evidence; `Tests  6 passed (6)` is. Unverified work is worse than missing work, because it looks finished. A report that claims success without command results is treated as unverified, and the task is re-briefed with the gate commands spelled out.

`needs-context` is neither a failure nor a rung on the ladder. The orchestrator supplies the missing fact, from its own context or from an explorer, and re-dispatches the same agent with a new brief that repeats the whole task and pastes the fact into `CONTEXT`. A missing product decision is the one case that goes to the user. The worker is never told to guess.

`CHANGED` outside `FILES YOU OWN` is a boundary violation. Do not merge around it: re-brief the owner with the correct list, or, if the path is shared, route the edit to the integration task. A task that touched a file it did not own is redone, not patched.

## Fix rounds and the ladder

There are max 2 fix rounds, then the run reports what remains. Rounds are counted in `plan.md` under `## Rounds`, one line per round with its number, the findings it closed and what is still open. A third round is a workflow violation: stop and report the remaining findings with severity instead.

Every failed check and every `HIGH` or `MEDIUM` finding enters a fix round. `LOW` findings are reported and not chased unless the user asks. Each round is a brief to the agent that owns the affected files, never a reference to earlier context.

### A finding becomes a FIX brief

A reviewer finding is turned into a `MODE: FIX` brief to the owner of the file it names. The brief repeats the task's acceptance criteria and adds the finding verbatim: `path:line`, what is wrong, the smallest fix, and the failing command with its output. It names only the files the finding concerns in `FILES YOU OWN`, and it lists the check that failed plus the task's original `VERIFY`. Fix briefs for disjoint files can run in parallel; two findings on one file go to one agent.

### When the debugger takes over

The debugger takes over when the cause is unclear: a check fails with no finding that explains it, the error moves when a fix lands, or a fix round closes without moving the failure. The brief is `MODE: DIAGNOSE` and carries the failing report and the exact error output, verbatim, plus the reproduction steps. The debugger proves a cause before it edits.

### When implementer-alt takes over

`implementer-alt` is the last rung before a report. It takes over when the implementer has failed twice on the same failure, when the debugger's turn did not close it, or immediately when the code is private, client or secret. It receives everything learned: the original brief, the findings, the error text, what was tried and why it did not work. Never a fresh, identical brief.

The ladder is fixed:

```
implementer → debugger → implementer-alt → report
```

Never retry the same agent on the same failure. A `blocked` result on a technical failure enters the ladder; one blocked on a missing secret or a product decision escalates instead. A `needs-context` result does not enter the ladder.

### What the final report says when something remains

When rounds or the ladder run out, the report says so plainly. `RESULT` is `partial` or `blocked`, never `done`. `REVIEW` carries `VERDICT: FAIL` when a review failed, and every remaining finding with its severity and `path:line`. The report names the rounds used ("2 of 2"), quotes what actually passed, states what was not run and why, and gives the next action. It is written to `report.md` and repeated in chat in at most 12 lines.

## A BUG walkthrough

A failing CI job on a made-up service, end to end. The repository is `catalog-service`, the failing job is `test`, and the failure is reproducible on a laptop.

**1. Pick the track and open the job.** The symptom is a bug, so the track is `BUG`. The orchestrator writes `.kiro/orchestration/monthly-boundary/plan.md` with T1 (debugger, `DIAGNOSE`) and the check stage that follows it.

**2. Brief the debugger.** `.kiro/orchestration/monthly-boundary/briefs/T1.md` carries:

- `GOAL`: January's monthly report includes orders placed on 31 January, with a regression test.
- `MODE: DIAGNOSE`.
- `CONTEXT`: CI job `test` is red on `main`; the same failure appears locally. Exact error, quoted:

```
FAIL  tests/reports/monthly.test.ts > monthly report > includes the last day of the month
AssertionError: expected [ '2026-01-02' ] to deeply equal [ '2026-01-02', '2026-01-31' ]
```

- `FILES YOU OWN`: `src/reports/monthly.ts`, `tests/reports/monthly.test.ts`, `tests/fixtures/orders-january.json`.
- `ACCEPTANCE CRITERIA`: 1. `repro.json` records the command, input, observed and expected output. 2. The January report returns both fixtures. 3. The regression test fails on the old code and passes on the fix. 4. No other month boundary changes.
- `VERIFY`: `npm test -- reports/monthly && npm run typecheck`.
- `PARALLEL`: alone.

**3. Reproduce and record.** The debugger reproduces with `npm test -- reports/monthly`, then writes `.kiro/orchestration/monthly-boundary/repro.json`:

```json
{
  "command": "npm test -- reports/monthly",
  "input": "tests/fixtures/orders-january.json (orders on 2026-01-02 and 2026-01-31)",
  "observed": "1 row: 2026-01-02",
  "expected": "2 rows: 2026-01-02 and 2026-01-31"
}
```

The cause is a boundary: `src/reports/monthly.ts:41` computes the end as midnight of the last day and filters with `< end`, so an order placed later on 31 January falls outside the window. The fix is the smallest one: make the end exclusive at the first day of the next month and keep the comparison. The debugger adds a regression test that asserts both boundary rows and reports `done` with the before-and-after command output quoted under `VERIFIED`.

**4. Gate the fix.** The orchestrator writes `briefs/T2.md` for the tester with `MODE: VERIFY`, the changed files and the gate commands. The tester runs typecheck, lint, the full test suite and the build, in that order, and writes `.kiro/orchestration/monthly-boundary/verdict.json`:

```json
{"verdict": "PASS", "findings": [], "evidence": "typecheck 0; lint 0; tests 214 passed; build 0"}
```

**5. Review.** `briefs/T3.md` gives the reviewer `MODE: REVIEW`, the acceptance criteria, the changed files and `FOCUS: boundary arithmetic and regression coverage`. The reviewer writes `.kiro/orchestration/monthly-boundary/review.md` with one LOW finding (the range helper has no comment explaining the exclusive end), and ends its message with `VERDICT: PASS`. A LOW alone leaves the verdict at PASS.

**6. Report.** The orchestrator writes `.kiro/orchestration/monthly-boundary/report.md`: `RESULT: done`, the changed files, the tester's quoted gate output, `VERDICT: PASS` with the LOW noted as open, and the root cause in `OPEN` as a follow-up for the report module's empty-month handling. If the reviewer had returned a HIGH or MEDIUM finding, step 5 would have produced a FIX brief to the debugger and a fresh gate, within the max 2 fix rounds.

Every artifact written along the way: `plan.md`, `briefs/T1.md`, `repro.json`, `briefs/T2.md`, `verdict.json`, `briefs/T3.md`, `review.md`, `report.md`.

## Workflows instead of chat

Three recipes package the common jobs as fixed background runs. They are for work whose shape is already known; for dynamic waves, extra reviewers or mid-run decisions, use the interactive orchestrator agent.

### deliver-feature

```
/workflow run deliver-feature --slug catalog-search --task "Add saved searches to the catalog page"
```

The architect writes `plan.md` and three briefs, `T1` and `T2` for implementers on disjoint files and `T3` for the tester in WRITE mode. The build step runs all three in parallel. The tester then runs the full gate and writes `gate.json`; the reviewer reads that gate record before writing `review.md` and its own `verdict.json`. A repeat node runs a fix step by the implementer, a tester re-verify, and a re-review, at most twice, stopping on `VERDICT: PASS`. The skeleton is one fixed wave of three tasks; a larger job belongs to the interactive orchestrator.

### troubleshoot-until-verified

```
/workflow run troubleshoot-until-verified --slug monthly-boundary --issue "CI fails: monthly report omits orders placed on the last day of the month"
```

The debugger reproduces the issue and writes `repro.json`. A repeat node then alternates a debugger fix with a tester VERIFY step that runs the full gate and writes `verdict.json`; the loop stops when `verdict.json` holds `"verdict": "PASS"` and pauses for a human after two iterations. This is the `BUG` track's skeleton.

### investigate

```
/workflow run investigate --slug route-map --question "How are HTTP routes registered and tested?"
```

Three explorers run in parallel, each writing a cited file: `findings-structure.md`, `findings-conventions.md`, `findings-risks.md`. The architect then synthesizes them into one `report.md` that leads with the answer. The run is read-only and is the `QUESTION` track's skeleton.

A workflow run parks in the background and writes its state under `.kiro/orchestration/<slug>/`; the artifacts, not the chat, tell you what happened. Use a fresh slug for each run, because artifacts of the same name are overwritten.

Both repair loops evaluate their stop condition after an iteration, so the body runs at least once. In `deliver-feature`, a first-pass `VERDICT: PASS` still gets one confirming re-review; read the latest verdict, not the first. When a loop exhausts its iterations without a pass, it pauses rather than escalating on its own.

## Specs

A `MEDIUM/LARGE` job should start from a spec when it spans more than one wave, crosses several modules or layers, needs sign-off before code exists, or will be handed to another session. A `SMALL` job does not need one.

Create `.kiro/specs/<feature>/` by copying the three files from `_template` and replacing every placeholder:

1. `requirements.md` — one behavior per requirement, in EARS form: `WHEN <event> THE system SHALL <response>`. Non-functional requirements add a measurable target. Acceptance scenarios are Given/When/Then blocks, and their `AC` ids are the hand-off contract: implementers copy the scenarios they cover into `ACCEPTANCE CRITERIA`, and the tester turns the same ids into tests.
2. `design.md` — `APPROACH`, `CONTRACTS`, `TASKS`, `WAVES`, `INTEGRATION`, `VERIFY ALL`, `RISKS`, `UNKNOWNS`. The sections mirror the architect's plan, so a plan can be pasted in without translation.
3. `tasks.md` — one block per task, tagged `[implementer]`, `[tester]` or `[debugger]`, with `OWNS:`, `READS:`, `DO:`, `ACCEPT:`, `VERIFY:` and `DEPENDS:`. See [the tasks template](../.kiro/specs/_template/tasks.md) for the exact format and the wave rules.

The spec's task list is the wave plan; it does not get a second translation step.

| Spec element | Becomes |
|---|---|
| `## W1` … `## Wn` | The waves. One message per wave, at most 4 writers, each wave starting only after the previous reports are read. |
| A task block | `briefs/T<n>.md`: `OWNS:` → `FILES YOU OWN`, `READS:` → `READ FOR PATTERNS`, `DO:` → `GOAL` and `CONTEXT`, `ACCEPT:` → numbered `ACCEPTANCE CRITERIA`, `VERIFY:` → `VERIFY`, `DEPENDS:` → `PARALLEL`. |
| `## CONTRACTS` | The one `CONTRACT` text pasted unchanged into every brief in the wave. |
| A wave's shared files | The serial integration task after that wave. |
| `## VERIFY ALL` | The tester VERIFY brief and the gate order: typecheck, lint, tests, build. |
| A `[tester]` task | Tester WRITE in the same wave as the implementers, same `CONTRACT`, test files only. |
| A `[debugger]` task | Debugger `DIAGNOSE` with the symptom, error text and reproduction steps. |

A checked box in `tasks.md` means built and verified, not merely attempted. The spec is done when `VERIFY ALL` is green and the review passes; the orchestrator's `report.md` then cites the spec directory rather than repeating the plan.

## Escalation

The orchestrator stops and asks the human in four situations. The hard rules behind them are in [boundaries.md](../.kiro/steering/boundaries.md).

| Trigger | What the orchestrator does |
|---|---|
| A destructive or irreversible action: force push, hard reset, `clean -f`, branch deletion, history rewrite, dropping or rewriting data, deleting files or data. | Stop before dispatching anything. These are out of bounds in every brief, even when a fix would need one; report why instead. |
| A public-facing change: a public API contract, the auth or permission model, payments or pricing, user-visible behavior, published URLs or documentation. | Present the plan and wait for approval before the wave that changes it. |
| A missing credential or secret. | A worker reports `blocked` with the variable's name. The orchestrator asks the user; the value never enters a brief, a report or a log line. |
| An ambiguous product decision: two defensible behaviors with different user outcomes, a scope cut, a UX tradeoff. | Ask one short question. If the choice is reversible, state the assumption in one line and continue instead of spending the turn. |

Three more cases stop the run rather than ask a design question. A third fix round is a workflow violation: stop and report what remains with severity. A ladder that ends without a fix is reported with the evidence gathered. A task that needs a dependency change, a git state change or an agent outside the roster goes back to the user; the orchestrator does not improvise the role.

Git is read-only for the team: no commits, pushes, stashes, resets, rebases or cleans unless the user asked for that exact operation. A commit the user asks for is not an escalation; a force push is refused even when asked.

## Artifacts

Runtime artifacts live under `.kiro/orchestration/<slug>/`, where `<slug>` is a short kebab-case name for the job. The directory is gitignored: it records how a job ran, not what it delivered. Write an artifact only when the work reaches the stage that owns it; an empty `verdict.json` or a template `review.md` is worse than no file, because a later reader cannot tell an unfinished job from a finished one.

| Path | Written by | Purpose |
|---|---|---|
| `plan.md` | orchestrator | Track, tasks with file ownership, waves `W1..Wn`, and the `## Rounds` heading with one line per fix round. |
| `briefs/T1.md`, `briefs/T2.md`, … | orchestrator | One file per task, the full eleven-section brief. The same text is passed in the subagent prompt. |
| `review.md` | reviewer | Findings by severity with `path:line`, and the latest verdict. |
| `verdict.json` | reviewer after a review; tester at the troubleshoot gate | The machine-readable verdict: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `gate.json` | tester at the deliver-feature verify steps | The full-gate record, same three-key shape: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `repro.json` | debugger | The exact reproduction: command, input, observed output, expected output. |
| `report.md` | orchestrator; architect in the investigate workflow | The final user-facing report, condensed from the workers' envelopes. |

`verdict.json` is not the orchestrator's file. In `deliver-feature` the tester's gate record is `gate.json` and the reviewer's verdict is `verdict.json`; in `troubleshoot-until-verified` the tester's `verdict.json` is the loop's gate file. The orchestrator reads the latest verdict and reports it.

The workflow recipes add their own step outputs under the same slug:

| Path | Written by | Purpose |
|---|---|---|
| `code-summary-a.md`, `code-summary-b.md` | implementer, `deliver-feature` build steps | Short summary of each task's changes and the checks it ran. |
| `test-summary.md` | tester, `deliver-feature` test step | The tests added and their results. |
| `findings-structure.md`, `findings-conventions.md`, `findings-risks.md` | explorer, `investigate` scout steps | Cited findings that the architect synthesizes into `report.md`. |

Only the latest verdict is read. An earlier `VERDICT: PASS` never survives a later `VERDICT: FAIL`, and a `verdict.json` without a green gate is not a pass.
