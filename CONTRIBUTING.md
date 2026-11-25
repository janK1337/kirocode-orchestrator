# Contributing

Run the gate before every commit:

```bash
./scripts/validate.sh
```

All nine checks must pass; CI runs the same script on every push and pull request.

- Keep the steering vocabulary intact: the five track names, the eleven brief sections, the five-section report envelope and the reviewer's `VERDICT: PASS`/`VERDICT: FAIL` line. Agents, steering and docs use the same words for the same things.
- New agents, steering rules, hooks and recipes follow the existing file patterns: frontmatter as in `.kiro/agents/*.md`, manifests as in `.kiro/hooks/*.json`, recipes as in `.kiro/workflows/*.workflow.json`.
- A pull request states what changed and pastes the command output that proves it: the gate, plus any install or hook run you touched.
- This repository is tested on Linux only. macOS and Windows contributions should say exactly what was tested and on which version.

Behaviour is defined in `.kiro/steering/`; read it before changing how the team works.
