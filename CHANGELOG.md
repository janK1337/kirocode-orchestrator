# Changelog

## 1.0.2 - 2026-11-26

One guide instead of two: `docs/how-kiro-works.md` and `docs/orchestration-guide.md` merged into `docs/guide.md` (how Kiro's mechanisms work + how to run the team), README links simplified.

## 1.0.1 - 2026-11-26

Simplified the install story: copying `.kiro/` into a project is the whole install (quick start: copy, trust the workspace, enable Workflows, pick orchestrator; Free plan: remove the `model:` lines). The installers are now optional convenience, documented in one line.

## 1.0.0 - 2026-11-25

First release.

- Eight-agent team (orchestrator plus explorer, architect, implementer, implementer-alt, tester, debugger, reviewer) on a three-tier Claude 5.5 model layout (Opus lead/diagnosis/review, Sonnet scouting/tests/retry, Haiku implementation).
- Steering methodology: five tracks, parallel waves, eleven-section briefs, five-section reports, two fix rounds, failure ladder.
- Three declarative workflow recipes: deliver-feature (with tester gate), troubleshoot-until-verified, investigate.
- PreToolUse guard hooks (destructive commands, secrets) and a capability-based permissions policy.
- Universal installer (curl one-liner, local mode, PowerShell) and a nine-check offline validation gate with CI.
