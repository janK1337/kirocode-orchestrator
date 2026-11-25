---
depth: standard
---

# Tasks: `<feature-name>`

Implements `requirements.md` and `design.md` from the same spec directory. A checked box means the task is built and its `VERIFY` command passed, not merely attempted.

Tag every task with exactly one role: `[implementer]`, `[tester]` or `[debugger]`.

## Rules

- **Max 4 writers per wave.** Waves are `## W1` … `## Wn` and run in order; a wave starts only after the previous wave's reports are read.
- **Disjoint `OWNS:` lists.** No file appears in two tasks of the same wave; everything outside a task's `OWNS:` list is read-only to that task.
- **Shared files are serial.** Package manifests, lockfiles, migrations and schema, route or DI registries, barrel index files, global config, theme and design tokens, i18n catalogs, and generated code go to ONE integration task after each wave, never to two parallel writers.
- **Tests run beside the code.** `[tester]` tasks take their cases from the same `CONTRACT` as the wave's implementers, and own test files only.
- **One `CONTRACT` per wave.** Copy it from `design.md` unchanged into every brief that shares it; two versions produce two incompatible halves.
- **Reports use the envelope.** Every dispatched task ends with `RESULT / CHANGED / VERIFIED / REVIEW / OPEN`; a `done` with nothing under `VERIFIED` is treated as unverified.

## Example — delete before use

The block below is an **example — delete before use**. It shows the format only; the goal is deliberately trivial.

- [ ] T0 [implementer] Add a health endpoint to a generic app
  OWNS: `src/http/health.ts` (new), `src/http/routes.ts`
  READS: `src/http/router.ts`, `tests/http/sample.test.ts`
  DO: Add a `GET /health` handler returning `{"status":"ok"}` with HTTP 200, and register it on the existing router.
  ACCEPT: 1. `GET /health` returns 200 and `{"status":"ok"}`. 2. Existing routes still resolve. 3. A test covers the status and the JSON body.
  VERIFY: `npm run typecheck` then `npm test -- health`
  DEPENDS: none

## W1

- [ ] T1 [implementer] `<one-line goal>`
  OWNS: `+<exact files>` (mark new files with `+`)
  READS: `<reference files to copy patterns from>`
  DO: `<what to build, 1–4 lines>`
  ACCEPT: 1. `<checkable criterion>` 2. `<checkable criterion>`
  VERIFY: `<exact commands>`
  DEPENDS: none

## W2

- [ ] T2 [implementer] `<one-line goal, starting from a W1 output>`
  OWNS: `+<exact files>`
  READS: `<reference files>`
  DO: `<what to build>`
  ACCEPT: 1. `<checkable criterion>`
  VERIFY: `<exact commands>`
  DEPENDS: T1

`<Repeat ## W3 … ## Wn as needed; each wave holds at most 4 writer tasks.>`

## Integration

After each wave, add one serial task tagged `[implementer]` whose `OWNS:` lists only the shared files that wave touched. Merge every `NEEDS FROM OTHERS` line from the wave's reports into it, run it alone before the next wave, and write `none` when the wave touched no shared file.
