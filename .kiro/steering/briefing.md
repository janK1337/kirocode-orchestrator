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
| `SKILLS` | One to three installed skills worth loading for this task, named exactly. |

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

A report that claims success with nothing under `VERIFIED` is not a success. The orchestrator treats it as unverified and re-briefs with the gate commands spelled out.
