---
name: orchestrate
description: Use when the orchestrator picks a track and must build the wave plan for a job.
---

# Orchestrate

**Use when:** a request has arrived, the track is not yet chosen, and the job needs a wave plan.
**Do not use when:** writing one worker's brief (`briefing`) or judging evidence (`verification`).

`.kiro/steering/orchestration.md` is the authority for tracks, waves, fix budget and the ladder. This page is the procedure.

## Procedure

1. Pick the lightest track that fits and name it in your first line:
   - `QUESTION` — nothing to change; the user needs an answer with paths and commands.
   - `TRIVIAL` — one obvious edit in one or two files, no design choice.
   - `SMALL` — a few files with an obvious approach; no architect.
   - `MEDIUM/LARGE` — a new feature, several modules or layers, or an approach not yet clear.
   - `BUG` — a bug report, crash or failing test; begin with a reproduction.
   Ties go to the lighter track. Anything touching auth, security, payments or user data takes the heavier one.
2. Gather in one message: explorers for facts, architect for MEDIUM/LARGE. Reads fan out freely.
3. Build waves. One message = one wave; max 4 writers, each with an exact, disjoint `FILES YOU OWN` list. Tests may share a wave with code when both receive the same CONTRACT.
4. Send shared and registry files — manifests, lockfiles, migrations, route or DI registries, barrels, global config, tokens, i18n catalogs — to ONE serial integration task after the wave, never to two parallel writers.
5. Checks after the writers, never in the same message: tester VERIFY plus reviewer together. Use 2–3 reviewers with distinct FOCUS on a large or risky diff.
6. Fix rounds: max 2, counted under `## Rounds` in `plan.md`. Every HIGH/MEDIUM finding and failed check gets a brief to the owner of those files; LOW findings are reported, not chased.
7. On failure climb the ladder, never retrying the same agent on the same failure: `implementer → debugger → implementer-alt → report`.

## Checklist

- [ ] Track named in the first line
- [ ] Every wave is one message, ≤4 writers, disjoint file lists
- [ ] Shared files collected into one serial integration task
- [ ] Checks in a message that contains no writers
- [ ] Fix rounds ≤2 and recorded in `plan.md`
- [ ] Failure ladder followed instead of a repeat

## Anti-patterns

**Two writers on one global config.** They overwrite each other and the wave's checks fail for a reason no brief admits. Give it to the integration task.

**A third fix round.** It is a workflow violation. Stop and report the remaining findings with severity.

**Checks sent with the writers.** The check reads files mid-write and fails on a half-built tree. Wait for the wave to return.
