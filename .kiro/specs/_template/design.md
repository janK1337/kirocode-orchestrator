# Design: `<feature-name>`

`requirements.md` says what must be true; this file says how the work is split so parallel writers can build it without colliding. The sections mirror the architect's plan format, so a plan can be pasted here without translation. Replace each guidance line; do not delete its heading.

## APPROACH

`<2–4 lines: the chosen approach and why it fits the existing patterns. Alternative considered: one line, or "none".>`

## CONTRACTS

`<Signatures, routes, payloads, props, events, columns — verbatim, and identical in every brief that shares them. Write "none" when tasks share no interface.>`

## TASKS

`<One block per task, tagged [implementer | tester | debugger]; every task carries an exact FILES YOU OWN list (written as OWNS in tasks.md), numbered ACCEPT criteria, and an exact VERIFY command. Test files belong to [tester].>`

## WAVES

`<W1: T1, T2, T3 | W2: T4 | … — at most 4 writers per wave, and no file in two tasks of the same wave. Wave 1 is everything without dependencies.>`

## INTEGRATION

`<Serial edits to shared files after each wave, one integration task per wave: package manifests, lockfiles, migrations and schema, route or DI registries, barrel index files, global config, theme and design tokens, i18n catalogs, generated code. Never a parallel writer; write "none" when the wave touches no shared file.>`

## VERIFY ALL

`<The full gate after the last wave, in this repository's order: typecheck, lint, tests, build — exact commands. State an absent stage as absent; never report it as a pass.>`

## RISKS

`<Bullets: irreversible or destructive steps, public API or behaviour changes, security-sensitive code, performance hot paths, migrations. Mark anything that needs the user's approval with APPROVAL.>`

## UNKNOWNS

`<What could not be confirmed from the code, and the exact command, file or question that would settle it. A guessed fact is not an unknown; it is a defect.>`
