---
name: briefing
description: Use when writing a brief for a worker agent.
---

# Briefing

**Use when:** dispatching a worker — explorer, architect, implementer, implementer-alt, tester, debugger or reviewer — that starts from zero.
**Do not use when:** planning waves (`orchestrate`) or recording gate evidence (`verification`).
`.kiro/steering/briefing.md` is the authority. The brief is the worker's whole world: it sees no conversation, no attachments and no other worker's report.

## Procedure

1. `GOAL` — the outcome in one sentence, as a result, not a list of keystrokes.
2. `MODE` — one of `WRITE | VERIFY | REVIEW | FIX | DIAGNOSE`; omit it for a plain builder.
3. `CONTEXT` — why the work exists plus every known fact, pasted verbatim from explorer or architect.
4. `FILES YOU OWN` — the exact paths it may edit or create, never invented; everything else is read-only.
5. `READ FOR PATTERNS` — existing files to imitate for style, naming and structure.
6. `CONTRACT` — interfaces to provide or use, identical in every brief that shares it.
7. `OUT OF SCOPE` — what not to touch, named explicitly.
8. `ACCEPTANCE CRITERIA` — numbered, each checkable by someone who did not write the code.
9. `VERIFY` — the exact commands that prove the task, not a weaker smoke check.
10. `PARALLEL` — `alone`, or `parallel with N agents; they own: <paths>`.
11. `SKILLS` — one to three installed skills, named exactly.

## Contract discipline

- One source per CONTRACT, pasted never paraphrased. Two versions of one interface produce two incompatible halves.
- Paste known facts into CONTEXT. Never make a worker rediscover a path the plan already fixed; it spends its turn searching and may return a different answer. A fact you do not know is stated as unknown, with where it could be established.
- Keep the scope closed: a widening brief is how a worker touches files nobody asked about.
- Readers need less. Explorer: a precise question and the output shape. Reviewer: goal, criteria, changed files and FOCUS. Tester VERIFY: what changed and the gate commands.

## The envelope

Every worker's final message ends with five sections, in this order: `RESULT / CHANGED / VERIFIED / REVIEW / OPEN`, with `RESULT` one of `done | partial | blocked | needs-context`. Say so in the brief; an envelope you did not ask for will not arrive.

## Checklist

- [ ] All eleven sections present; MODE omitted only for a plain builder
- [ ] CONTRACT matches every brief in the same wave
- [ ] FILES YOU OWN disjoint from every parallel brief
- [ ] Criteria numbered and checkable without the code
- [ ] VERIFY commands exact and runnable
- [ ] PARALLEL and SKILLS filled

## Anti-patterns

**Pointing at a file instead of pasting the fact.** The worker spends its turn searching and may build on a different answer than the plan assumed.

**A brief without acceptance criteria.** The worker cannot self-check and the reviewer has nothing to review against.
