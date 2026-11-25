# kirocode-orchestrator

Kiro-native multi-agent orchestration: a lead agent plans, delegates to seven specialists in parallel waves, checks their evidence, and reports; workflow recipes cover background runs.

- Gate: `./scripts/validate.sh`
- Install: `./install.sh <target-project> [--force] [--dry-run]`; Windows: `scripts/install.ps1`

`.kiro/steering/` is the methodology authority: tracks, wave rules, the eleven brief sections, the report envelope, verification and boundaries. Read it before changing behaviour or writing a brief.

`.kiro/agents/orchestrator.md` is the lead. Start a session with `kiro-cli chat --agent orchestrator`.

Runtime artifacts land in `.kiro/orchestration/<slug>/`, which is gitignored; never commit it.
