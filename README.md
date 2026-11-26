# kirocode-orchestrator

![License: MIT](https://img.shields.io/badge/license-MIT-informational.svg) ![Kiro IDE & CLI](https://img.shields.io/badge/Kiro-IDE%20%26%20CLI-2dd4bf.svg)

A Kiro-native multi-agent orchestration setup: a lead agent plans the job, delegates to seven specialists in parallel waves, checks their evidence and reports back. Everything is configuration and documentation — no server, no dashboard, no application code.

## The team

| Agent | Description |
|---|---|
| `orchestrator` | Sizes the job, plans, runs subagents in parallel waves, checks their evidence, reports back. Never edits code or runs commands. |
| `explorer` | Fast read-only codebase search: files, conventions and the exact test/lint/build commands. Several run in parallel. |
| `architect` | Read-only planner for MEDIUM/LARGE work: approach, contracts between tasks, tasks with file ownership, parallel waves, risks. |
| `implementer` | Implements ONE scoped task from a written brief in exactly the files it owns, verifies, reports. Several run in parallel on disjoint files. |
| `implementer-alt` | Fallback implementer on a different model: last rung of the failure ladder, and private/client code. |
| `tester` | WRITE: tests from acceptance criteria, test files only, in parallel with implementers. VERIFY: runs the full gate, edits nothing. |
| `debugger` | Reproduces a bug, proves the root cause with evidence, applies the minimal fix plus a regression test. |
| `reviewer` | Reviews a change for bugs, security, edge cases and unmet acceptance criteria; accepts a FOCUS. Read-only. |

## Quick start

### 1. Copy `.kiro/` into your project

That is the whole install.

```bash
cp -R .kiro /path/to/your-project/
```

No git? Download the repository archive (**Code → Download ZIP** on GitHub) and drag the `.kiro` folder into your project.

### 2. Open the project in Kiro and trust the workspace

Choose **Trust** when Kiro prompts. Until you do, Kiro deliberately loads nothing from `.kiro/` — a cloned repository must not be able to inject configuration — so the agent picker stays empty.

### 3. Enable Workflows, then start a new chat

**Workspace Configuration → Workflows → Enable.** The change applies to new sessions only, so start a new chat and pick `orchestrator` from the agent picker in the chat input.

### 4. On the Free plan, drop the pinned models

Delete the `model:` lines in `.kiro/agents/*.md`. The pinned Claude 5.5 tiers need Pro or higher; without the lines every agent inherits your default (Auto). See [Models](#models).

Prefer a script? `./install.sh <project> [--force] [--dry-run]` (Linux/macOS/Git Bash) or `scripts/install.ps1 -Target <project>` (Windows) make the same copy with a timestamped backup; `--dry-run` previews it.

Sanity check: `kiro-cli agent list` in the project folder shows all eight profiles.

## How it works

The orchestrator picks the lightest track that fits and names it in its first line: `QUESTION` (nothing to change; explorers answer with paths and commands), `TRIVIAL` (one obvious edit, no plan and no review unless it touches auth, security, payments or user data), `SMALL` (a few files with an obvious approach: explorer, plan, writers, checks), `MEDIUM/LARGE` (architect, plan, waves, one serial integration task), `BUG` (debugger proves the cause, then tester VERIFY and reviewer).

- **Waves.** One message is one wave, at most four writer tasks, each with a disjoint `FILES YOU OWN` list. Shared files — manifests, lockfiles, migrations, route or DI registries, global config, design tokens — go to one serial integration task after the wave.
- **Checks after writers.** After the last wave, tester VERIFY (typecheck, lint, tests, build) and reviewer(s) run together in one message; never in the same message as writers.
- **Fix rounds.** Max 2, each a brief to the owner of the affected files. Every HIGH or MEDIUM finding and every failed check enters a round; LOW findings are reported, not chased. A task that comes back `blocked`, or whose checks keep failing, climbs the ladder and is never retried on the same agent:

```
implementer → debugger → implementer-alt → report
```

Every worker gets an eleven-section brief (its whole world, since it sees neither the conversation nor a sibling's result), and ends with a five-section envelope:

```
GOAL, MODE, CONTEXT, FILES YOU OWN, READ FOR PATTERNS, CONTRACT, OUT OF SCOPE, ACCEPTANCE CRITERIA, VERIFY, PARALLEL, SKILLS
RESULT: done | partial | blocked | needs-context / CHANGED / VERIFIED / REVIEW / OPEN
```

## Platform support

| Platform | Support |
|---|---|
| Linux | Tested: installers, remote failure path and gate exercised locally |
| macOS | Best-effort, untested: no Mac was available for verification; please report issues |
| Windows (PowerShell, Git Bash, WSL) | Best-effort, untested: no Windows was available for verification; please report issues |

The guard hook scripts are bash; native Windows PowerShell does not run them, so use Git Bash or WSL there.

Requirements: **Kiro IDE 1.4+ or Kiro CLI 3.x** (configuration verified against kiro-cli 3.6.0). Start Kiro from the project root, because agents, hooks and resources are referenced relative to `.kiro/`. One `.kiro/` serves every surface: Kiro IDE (Windows, macOS, Linux), Kiro CLI, the VS Code extension and Kiro Web.

Kiro loads permission rules from your user file (`~/.kiro/settings/permissions.yaml`) and the per-workspace store (`~/.kiro/workspace-roots/<hash>/permissions.yaml`), both outside the repository. Copy the rules from this repository's `.kiro/settings/permissions.yaml` into one of them, or approve them once interactively; [Permissions](docs/guide.md#permissions) explains the two-level model.

## Verify it works

Everything structural was verified offline on Linux: `./scripts/validate.sh`, the install paths and the hook scripts run standalone. Session behaviour needs a Kiro account, because every command that touches `.kiro/` content is behind login; a free tier exists (`kiro-cli login --license free`, Builder ID), and headless `KIRO_API_KEY` auth is a Pro+ feature. Signed in, from the repository root:

1. `kiro-cli chat --agent orchestrator` starts a session with the lead; `/agent`, or `kiro-cli agent list` in another terminal, shows all eight profiles.
2. Ask it: "List the files in .kiro/agents and .kiro/workflows with one-line descriptions, citing paths." An answer that names eight agents and three recipes proves the frontmatter parsed and the steering loaded.
3. Ask it to run `validate_workflow` on `.kiro/workflows/deliver-feature.workflow.json`, then the investigate recipe with slug=probe and question='what does scripts/validate.sh check?'; expect a clean validation and `.kiro/orchestration/probe/` written.

## Models

Each agent pins its tier in `model:` frontmatter; all three are Active in Kiro as of November 2026:

| Agents | Model | Chosen for |
|---|---|---|
| `orchestrator`, `architect`, `reviewer`, `debugger` | `claude-opus-5.5` | Planning, independent review and root-cause diagnosis, where a weak answer costs a whole wave. |
| `explorer`, `tester`, `implementer-alt` | `claude-sonnet-5.5` | Balanced work: search, the gate, and the stronger retry on a different model. |
| `implementer` | `claude-haiku-5.5` | The volume role: scoped briefs, cheap and fast, with every change verified independently. |

The failure ladder is a capability gradient: when the implementer (Haiku) fails, the debugger takes the root-cause diagnosis to Opus, then `implementer-alt` retries on a stronger, different Sonnet — every rung's work still verified by the gate and the reviewer.
The implementer is the highest-volume role: Haiku keeps the waves cheap at 0.06x, and its work is always gate- and reviewer-verified; swap that one `model:` line for a stronger tier if a project needs it.

The three 5.5 tiers require a paid plan (Pro and higher). On the Free plan, delete the `model:` lines and use Auto, which routes to Sonnet-class quality or better.

All three serve both US and EU profiles; on an EU profile, requests are processed in EU regions.

If your account lacks one of these models, run `kiro-cli chat --list-models` and edit the `model:` lines in `.kiro/agents/*.md`. Delete a line to inherit the session default.

## Repository layout

```
.kiro/agents/       8 agent profiles: the lead and the seven specialists
.kiro/steering/     two always-on rule files: orchestration and briefing
.kiro/workflows/    three declarative recipes for background runs
.kiro/hooks/        PreToolUse guards: destructive commands and secrets
.kiro/settings/     permissions.yaml, the policy source of record
.github/workflows/  validate.yml, the CI gate on every push and pull request
docs/               guide.md: how Kiro works here, and how to run the team
scripts/            validate.sh (the gate) and install.ps1 (Windows)
install.sh          optional installer (same copy, with backup and dry-run)
AGENTS.md, CHANGELOG.md, CONTRIBUTING.md, LICENSE, README.md  project rules, release notes, contribution guide, licence, readme
.gitignore, .kiro/hooks/scripts/  ignores, guard scripts
```

[docs/guide.md](docs/guide.md) — the complete guide: how Kiro's mechanisms work here, and how to run the team (tracks, briefs, examples). Extension points: add your own agent, steering rule, hook, workflow recipe, skill or spec.

## Validating

```bash
./scripts/validate.sh
```

Nine checks: JSON parses, `permissions.yaml` parses, agent frontmatter is consistent, workflow agent references resolve, recipes are structurally sound, hooks pass smoke tests, local Markdown links resolve, no secret-shaped strings are present, and `.gitignore` covers runtime artifacts. It exits 0 only when all nine pass, and CI runs the same script on every push and pull request. The gate needs `bash`, `python3` and PyYAML (`python3 -m pip install --user pyyaml`).

## Credit

Inspired by [aws-samples/sample-kiro-cli-multiagent-development](https://github.com/aws-samples/sample-kiro-cli-multiagent-development) (MIT-0); the guard-hook and permission patterns follow that project's conventions, while the hook scripts, `install.sh` and `scripts/validate.sh` here are fresh implementations.

## License

MIT. See [LICENSE](LICENSE).
