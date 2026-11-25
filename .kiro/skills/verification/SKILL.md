---
name: verification
description: Use when deciding what counts as evidence and how to run the gate.
---

# Verification

**Use when:** a worker claims work is done, a gate run must be judged, or a verdict must be recorded.
**Do not use when:** planning the job (`orchestrate`) or writing the brief that asks for the evidence (`briefing`).

`.kiro/steering/verification.md` is the authority for the gate, severities and artifacts.

## Procedure

1. Apply "evidence or it did not happen": a claim counts only with the command named and its result line quoted. "Tests pass" with nothing under it is unverified, and unverified work is worse than missing work.
2. Run the gate in this order: typecheck → lint → tests → build.
3. Report every stage, passed or not. An absent stage, such as a project with no build step, is stated explicitly; it is never a pass.
4. Stop at the first failing stage only when a later stage would produce noise rather than information. Otherwise run all four, because two failures reported together save a round.
5. Record "not run" honestly: name the command that was not run and why. Only the commands in the brief's VERIFY section count for the task; broader runs add confidence but never replace the written check.
6. Grade each finding `HIGH | MEDIUM | LOW` with `path:line`, what is wrong and the smallest fix. A finding with no location is noise.
7. Set the verdict: `VERDICT: FAIL` for any HIGH or MEDIUM finding; `VERDICT: PASS` only when the gate is green and no HIGH/MEDIUM remains. A LOW finding alone stays at PASS. Only the latest verdict is read.
8. When a brief asks for a machine-readable gate, write the same object to `.kiro/orchestration/<slug>/verdict.json`:

```json
{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}
```

`PASS` only when the whole gate is green.

## Checklist

- [ ] Every claimed pass has its command and result line
- [ ] All four stages reported; absent ones named as absent
- [ ] Every finding has `path:line` and a severity
- [ ] The verdict matches the severities
- [ ] verdict.json mirrors the token when both are asked for

## Anti-patterns

**Green from a smoke test.** One passing smoke command does not stand in for the brief's VERIFY.

**A silent absent stage.** Saying nothing about a missing build step reads as a pass. Write "no build step" instead.

**An earlier PASS.** A later FAIL overrides it; only the latest verdict counts.
