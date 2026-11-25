# kirocode-orchestrator

A Kiro-native multi-agent orchestration setup. A lead agent plans the job, delegates to specialists in parallel waves, checks their evidence and reports back. Declarative workflow recipes cover the common jobs as background runs. Everything is configuration and documentation: no server, no dashboard, no application code.

## Why multi-agent?

- **Context.** A subagent receives a written brief, not the conversation. It reads the files its task needs and nothing else, so its window holds the task instead of the whole project.
- **Blast radius.** Planners and reviewers cannot edit code, writers may touch only the files their brief names, and a reviewer never saw the reasoning that produced the change. A bad wave costs one wave.
- **Cost.** Search and routine edits can run on a cheaper model, planning and review on a stronger one. `implementer-alt` exists to sit on a second tier.
- **Parallelism.** Independent tasks are dispatched in one message, up to four writers per wave, and finish in the time of the slowest one rather than the sum.
- **Evolvability.** Each agent is a single Markdown file. Tune one prompt without destabilizing the others, or add a specialist without touching the existing team.

## The team

Eight agents: the orchestrator and the seven it delegates to. Each row quotes the `description:` field from `.kiro/agents/*.md` verbatim.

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

## How it works

### Tracks

The orchestrator picks the lightest track that fits and names it in its first line.

- `QUESTION`: nothing to change. Explorers answer with paths, commands and citations.
- `TRIVIAL`: one obvious edit in one or two files. A single implementer, no plan and no review, unless the change touches auth, security, payments or user data.
- `SMALL`: a few files with an obvious approach. Explorer, the orchestrator's own plan, then writers, checks and fix rounds.
- `MEDIUM/LARGE`: a new feature or several modules. Architect, plan, waves, one serial integration task, checks and fix rounds.
- `BUG`: a report, crash or failing check. The debugger reproduces and proves the cause, then tester VERIFY and reviewer.

### Waves

One message is one wave. Independent calls sent together run in parallel; calls in separate messages run one after another.

- At most four writer tasks per wave, each with an explicit `FILES YOU OWN` list. No file appears in two lists of the same wave.
- Reads fan out freely: split a broad question across two to four explorers.
- Shared files go to one serial integration task after the wave, never to two parallel writers: package manifests and lockfiles, migrations and schema, route or DI registries, barrel files, global config, design tokens, i18n catalogs, generated code.
- Test files may share a wave with code when tester and implementer receive the same `CONTRACT`; the implementer is told that test files belong to tester.

### Checks and fixes

Checks run after the writers return, together in one message: **tester VERIFY** (typecheck, lint, tests, build) and **reviewer** (findings by severity, ending in `VERDICT: PASS` or `VERDICT: FAIL`). Never put checks in the same message as writers. For a large or risky diff, two or three reviewers run with distinct FOCUS.

Fix rounds are capped at two. Every HIGH or MEDIUM finding and every failed check becomes a brief to the owner of the affected files; LOW findings are reported, not chased. A task that comes back `blocked`, or whose checks keep failing, climbs the failure ladder and is never retried on the same agent:

```
implementer → debugger → implementer-alt → report
```

### The brief and the report envelope

Every dispatched worker starts from zero, so its brief is its whole world. A full brief has eleven sections, in this order:

`GOAL`, `MODE`, `CONTEXT`, `FILES YOU OWN`, `READ FOR PATTERNS`, `CONTRACT`, `OUT OF SCOPE`, `ACCEPTANCE CRITERIA`, `VERIFY`, `PARALLEL`, `SKILLS`.

Every worker's final message ends with a five-section envelope, in this order:

`RESULT` / `CHANGED` / `VERIFIED` / `REVIEW` / `OPEN`, with `RESULT` one of `done | partial | blocked | needs-context`. `VERIFIED` quotes the commands and their result lines; a claim without evidence counts as unverified. The orchestrator reads the envelope, not the prose above it.

## Install

Three ways in. The repository is private for now, so the two download paths start working once it is public. Until then, use the clone path.

### One-liner (Linux, macOS, Git Bash)

```bash
curl -fsSL https://raw.githubusercontent.com/janK1337/kirocode-orchestrator/main/install.sh | bash -s -- /path/to/your-project
```

`--force` replaces an existing `.kiro/` after backing it up; `--dry-run` prints the plan and writes nothing. `--repo <owner>/<name>` and `--ref <branch-or-tag>` choose what the download fetches, and `--source <checkout>` forces local mode against that checkout.

### Windows (PowerShell)

Download the installer and run it with Windows PowerShell 5.1 (built into Windows 10 and 11) or `pwsh` 7:

```powershell
Invoke-WebRequest https://raw.githubusercontent.com/janK1337/kirocode-orchestrator/main/scripts/install.ps1 -OutFile install.ps1
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Target C:\path\to\your-project
```

`-Force` and `-DryRun` mirror the shell installer; `-Repo`, `-Ref` and `-Source` are accepted too.

### From a local clone

```bash
git clone https://github.com/janK1337/kirocode-orchestrator.git
cd kirocode-orchestrator
./install.sh /path/to/your-project
```

This is the path that works while the repository is private. It accepts `--force`, `--dry-run`, `--repo`, `--ref` and `--source` as well.

### What the installers do

- Refuse to replace an existing `<target>/.kiro` unless forced. `--force` renames the old tree to `.kiro.bak.<UTC timestamp>` in the target project first (with `-2`, `-3`… on collision).
- `--dry-run` lists the planned backup and every file to copy, and changes nothing.
- Download into a temporary directory first and verify `.kiro/agents/orchestrator.md` is present before writing to the target, so a failed download leaves no partial state.
- Mark `.kiro/hooks/scripts/*.sh` executable on Linux/macOS. Windows has no executable bit; if the project is later used from Git Bash or WSL, run `chmod +x .kiro/hooks/scripts/*.sh` there.

### Platform support

| Platform | Support |
|---|---|
| Linux | Tested: installers, remote failure path and gate exercised locally |
| macOS | Best-effort, untested: no Mac was available for verification; please report issues |
| Windows (PowerShell, Git Bash, WSL) | Best-effort, untested: no Windows was available for verification; please report issues |

Requirements: **Kiro IDE 1.4+ or Kiro CLI 3.x** (configuration format verified against kiro-cli 3.6.0). This setup uses v3 features: Markdown agent profiles, standalone hook manifests, and capability-based `permissions.yaml`. Start Kiro from the project root, because agents, hooks and resources are referenced relative to `.kiro/`.

One `.kiro/` serves every surface: Kiro IDE (Windows, macOS, Linux), Kiro CLI, the VS Code extension and Kiro Web. On Windows, install with `scripts/install.ps1` or run `install.sh` under Git Bash.

Kiro reads permission rules from your user file (`~/.kiro/settings/permissions.yaml`) and a per-workspace file (`~/.kiro/workspace-roots/<hash>/permissions.yaml`). Both live outside this repository. Copy the rules from `.kiro/settings/permissions.yaml` into your user file, or approve them once interactively.

## How to run

Interactive session with the lead:

```bash
kiro-cli chat --agent orchestrator
```

In the IDE, open the project and pick `orchestrator` in the agent picker. Then describe what to build, fix or investigate; the orchestrator chooses a track and starts delegating.

Workflow recipes run without an interactive lead. Enable workflows first: in the IDE, Workspace Configuration → Workflows, which sets `kiroAgent.workflows.enabled`; in the CLI, `/settings features`. Then run a recipe:

```
/workflow run deliver-feature --slug invoice-api --task "Add an invoices API with tests"
/workflow run troubleshoot-until-verified --slug flaky-login --issue "The login test fails intermittently"
/workflow run investigate --slug payments --question "How does the payments module work?"
```

The recipes are fixed-size skeletons with one build wave or fan-out and at most two fix rounds. They cover the three shapes that come up most often. For larger jobs, use the interactive orchestrator, which sizes waves dynamically.

Every run writes its artifacts under `.kiro/orchestration/<slug>/`: the plan, one brief per task, reviews, the reproduction record and the final report. That directory is gitignored, because it records how a job ran, not what it delivered.

## First-run smoke test

Everything structural was verified offline on Linux: `./scripts/validate.sh`, the install paths, and the hook scripts run standalone. Session behaviour needs a Kiro account, because every command that touches `.kiro/` content is behind login. Kiro has no offline validation of `.kiro/`, so `./scripts/validate.sh` is the gate. A free tier exists (`kiro-cli login --license free`, Builder ID); headless `KIRO_API_KEY` auth is a Pro+ feature.

Signed in, from the repository root:

1. `kiro-cli chat --agent orchestrator` starts a session with the lead. The `/agent` picker, or `kiro-cli agent list` in another terminal, shows all eight profiles.
2. Ask the orchestrator: "List the files in .kiro/agents and .kiro/workflows with one-line descriptions, citing paths." An answer that names eight agents and three recipes proves the frontmatter parsed and the steering loaded.
3. Ask it: "Run validate_workflow on .kiro/workflows/deliver-feature.workflow.json and report the result, then run the investigate recipe with slug=probe and question='what does scripts/validate.sh check?'" Expect a clean validation and a completed background run writing `.kiro/orchestration/probe/`.

## Repository structure

```
kirocode-orchestrator/
├── README.md                          # this file
├── AGENTS.md                          # short entry point for agents: commands, authorities
├── LICENSE                            # MIT
├── install.sh                         # universal installer: curl one-liner or local clone; backup and dry run
├── .gitignore                         # ignores runtime artifacts and local junk
├── .github/
│   └── workflows/
│       └── validate.yml               # CI: the gate on every push and pull request
├── docs/
│   ├── how-kiro-works.md              # each .kiro mechanism: profiles, hooks, skills, recipes
│   └── orchestration-guide.md         # operator manual: tracks, briefs, reports, failures
├── scripts/
│   ├── install.ps1                    # Windows PowerShell installer (best-effort, untested)
│   └── validate.sh                    # the nine-check repository gate
└── .kiro/
    ├── agents/
    │   ├── orchestrator.md            # lead: tracks, waves, checks, final report
    │   ├── explorer.md                # read-only search: files, conventions, commands
    │   ├── architect.md               # read-only planner: tasks, contracts, waves, risks
    │   ├── implementer.md             # one scoped task, only in the files it owns
    │   ├── implementer-alt.md         # fallback on a different model; private/client code
    │   ├── tester.md                  # WRITE tests, or VERIFY the full gate
    │   ├── debugger.md                # reproduce, prove the cause, minimal fix + regression test
    │   └── reviewer.md                # findings by severity, then VERDICT: PASS or FAIL
    ├── steering/
    │   ├── orchestration.md           # tracks, wave rules, fix budget, failure ladder
    │   ├── briefing.md                # eleven brief sections, MODE, report envelope
    │   ├── verification.md            # gate order, severities, verdict, artifacts
    │   └── boundaries.md              # who may write what: git, dependencies, secrets
    ├── skills/
    │   ├── orchestrate/SKILL.md       # procedure: choose a track, build the wave plan
    │   ├── briefing/SKILL.md          # procedure: write one worker's brief
    │   └── verification/SKILL.md      # procedure: judge evidence, run the gate
    ├── workflows/
    │   ├── deliver-feature.workflow.json             # plan, parallel build, tester gate, review, fix rounds
    │   ├── troubleshoot-until-verified.workflow.json # reproduce, fix, verify until PASS
    │   └── investigate.workflow.json                 # three explorers, one cited report
    ├── hooks/
    │   ├── 00-guard-destructive-commands.json        # refuses destructive shell commands
    │   ├── 01-check-secrets.json                     # refuses credential-shaped payloads
    │   └── scripts/
    │       ├── guard-destructive-commands.sh          # regex guard for destructive shell commands
    │       └── check-secrets.sh                       # credential-pattern scan on writes and shell
    ├── settings/
    │   └── permissions.yaml           # capability rules; deny outranks ask, ask outranks allow
    └── specs/
        └── _template/
            ├── requirements.md        # what must be true
            ├── design.md              # how the work splits for parallel writers
            └── tasks.md               # task list with ownership and waves
```

The tree above lists all 36 tracked files. `.kiro/orchestration/` appears only after a run and is not tracked.

## Extending it

- **Add an agent.** Create `.kiro/agents/<name>.md` with frontmatter whose `name` matches the filename, plus `description`, `tools` and `resources`; add the name to the subagent allowlist in `.kiro/settings/permissions.yaml`.
- **Add a steering rule.** Create `.kiro/steering/<topic>.md`. Every agent loads `.kiro/steering/**/*.md` by glob, so the rule takes effect without further wiring.
- **Add a skill.** Create `.kiro/skills/<name>/SKILL.md` with frontmatter holding only `name` and `description`; the directory name must equal the skill name.
- **Add a hook.** Create `.kiro/hooks/<NN>-<name>.json` with a `PreToolUse` trigger, and put its script in `.kiro/hooks/scripts/`.
- **Add a workflow recipe.** Create `.kiro/workflows/<name>.workflow.json` with declared `inputs`, unique node ids, and `agent` values that resolve to files in `.kiro/agents/`.

## Models

Each agent pins its tier in `model:` frontmatter. Three tiers, all Active in Kiro as of November 2026:

| Agents | Model | Chosen for |
|---|---|---|
| `orchestrator`, `architect`, `reviewer` | `claude-opus-5.5` | Planning and independent review, where a weak answer costs a whole wave. |
| `explorer`, `implementer`, `tester`, `debugger` | `claude-sonnet-5.5` | Balanced work: search, implementation, the gate, diagnosis. |
| `implementer-alt` | `claude-haiku-5.5` | The cheapest tier, and deliberately not the model the primary implementer uses. A fallback rung that repeats the same model tends to get the same answer. |

If your account lacks one of these models, run `kiro-cli chat --list-models` and edit the `model:` lines in `.kiro/agents/*.md`. Delete a line to inherit the session default.

## Credit

The project is inspired by [aws-samples/sample-kiro-cli-multiagent-development](https://github.com/aws-samples/sample-kiro-cli-multiagent-development) (MIT-0); the guard-hook and permission patterns follow that project's conventions. The hook scripts, `install.sh` and `scripts/validate.sh` here are fresh implementations.

## Documentation

- [docs/how-kiro-works.md](docs/how-kiro-works.md): how each Kiro mechanism used here works, from profiles to recipes.
- [docs/orchestration-guide.md](docs/orchestration-guide.md): the operator manual for tracks, briefs, reports and fix rounds.

## Validating

```bash
./scripts/validate.sh
```

The gate runs nine checks: JSON parses, `permissions.yaml` parses, agent and skill frontmatter is consistent, workflow agent references resolve, recipes are structurally sound, hooks pass smoke tests, local Markdown links resolve, no secret-shaped strings are present, and `.gitignore` covers runtime artifacts. It exits 0 only when all nine pass. CI runs the same script on every push and pull request. The gate needs `bash`, `python3` and PyYAML (`python3 -m pip install --user pyyaml`).

## License

MIT. See [LICENSE](LICENSE).
