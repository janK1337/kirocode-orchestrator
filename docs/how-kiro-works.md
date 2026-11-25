# How Kiro works in this repository

Kiro reads a project-root `.kiro/` directory. Every mechanism this repository relies on lives there as plain files: agent profiles, steering rules, hook manifests, skills, spec templates, permission rules and workflow recipes. This document explains each mechanism well enough that you can build a new workflow for Kiro without guessing at a schema.

The team's method (tracks, waves, the eleven brief sections, the failure ladder) is a separate concern, documented in [.kiro/steering/orchestration.md](../.kiro/steering/orchestration.md).

## Overview

| Path | Holds | Loaded |
|---|---|---|
| `.kiro/agents/*.md` | One custom agent per file: YAML frontmatter plus the system prompt as the Markdown body. | When a session starts with that agent, for example `kiro-cli chat --agent orchestrator`. |
| `.kiro/steering/*.md` | Always-on rule documents. | By each agent's `resources` glob; no inclusion frontmatter in this repository. |
| `.kiro/hooks/*.json` | Hook manifests, with their scripts in `.kiro/hooks/scripts/`. | Before a matched tool call runs. |
| `.kiro/skills/*/SKILL.md` | Procedure documents with two-field frontmatter. | Metadata always through a skill glob; the body only on demand. |
| `.kiro/specs/_template/` | Requirements, design and tasks templates for feature-sized work. | When a feature directory is copied from the template. |
| `.kiro/workflows/*.workflow.json` | Declarative recipes for unattended runs. | When the client runs the named recipe. |
| `.kiro/settings/permissions.yaml` | Workspace-level capability policy, the source of record. | As policy source; Kiro loads rules from your user-scoped file (see Permissions). |
| `.kiro/orchestration/<slug>/` | Runtime artifacts: plan, briefs, reviews, verdicts, reproductions, report. | Written during a job; gitignored. |

The same tree configures every Kiro surface: the IDE (Windows, macOS, Linux), the CLI, the VS Code extension and Kiro Web. Nothing here is surface-specific. The one per-client step is enabling workflow recipes: in the IDE, Workspace Configuration → Workflows, which sets `kiroAgent.workflows.enabled`; in the CLI, `/settings features`.

Because configuration is plain files, the repository gate `./scripts/validate.sh` can check it with `bash` and `python3` alone, without a Kiro process. The gate parses JSON and YAML, checks agent and skill frontmatter, resolves workflow agent references, checks recipe tokens and node ids, smoke-tests the hooks, resolves Markdown links, and scans for secret-shaped strings.

## Custom agents

A custom agent is one Markdown file under `.kiro/agents/`. The YAML frontmatter configures the profile; the Markdown body is the system prompt. The file stem must equal `name`, which is what the picker, the `subagent` tool and a workflow's `agent` field address.

| Field | Purpose |
|---|---|
| `name` | Agent identifier; must equal the file stem. The gate fails on a mismatch. |
| `description` | What the agent does and when to use it; shown in agent pickers and read by the lead. |
| `tools` | Selectors the agent may use: `read`, `write`, `shell`, `subagent`. An agent without `subagent` cannot delegate. |
| `excludedTools` | Subtracts a selector even when a broader tool set or an engine default would include it. |
| `resources` | `file://` and `skill://` globs loaded for this agent. All eight profiles load `.kiro/steering/**/*.md` and `.kiro/skills/**/SKILL.md`. |
| `permissions.rules` | Per-agent rules of the form `{ capability, match, effect, exclude }`; `match` is optional and `effect` is `allow`, `ask` or `deny`; `exclude` is optional glob patterns that must NOT match (the "everything except" form). |
| `model` | The model tier for this profile. Every shipped agent sets one; see [Models](../README.md#models). |
| `welcomeMessage` | The line the agent shows when a session opens. |

A complete profile, copied from the shipped file:

```yaml
---
name: explorer
description: "Fast read-only codebase search: files, conventions and the exact test/lint/build commands. Several run in parallel."
model: "claude-sonnet-5.5"
tools: ["read", "write"]
excludedTools: ["shell"]
resources:
  - file://.kiro/steering/**/*.md
  - skill://.kiro/skills/**/SKILL.md
permissions:
  rules:
    - { capability: fs_write, match: [".kiro/orchestration/**"], effect: allow }
    - { capability: fs_write, match: ["**"], exclude: [".kiro/orchestration/**"], effect: deny }
    - { capability: shell, effect: deny }
welcomeMessage: "Explorer ready. What should I find?"
---
```

Source: `.kiro/agents/explorer.md`.

Kiro reserves these agent names, and a profile or workflow node that uses one will not resolve: `plan`, `planner`, `quick_plan`, `kiro_planner`, `spec`, `kiro_spec`, `default`. Kiro already owns the plan and spec modes under those names, which is why this repository's roster uses role names such as `architect` and `tester` instead.

The lead is the only profile with the delegation tool:

```yaml
---
name: orchestrator
description: Sizes the job, plans, runs subagents in parallel waves, checks their evidence, reports back. Never edits code or runs commands.
model: "claude-opus-5.5"
tools: ["read", "write", "subagent"]
excludedTools: ["shell"]
```

Source: `.kiro/agents/orchestrator.md` (excerpt).

The other seven profiles are leaves. They read and write according to their own rules, and the four builder roles (implementer, implementer-alt, tester, debugger) also run commands, but none of them can spawn further agents.

## Delegation with the subagent tool

The `subagent` tool starts a child session on a named agent. The prompt is the child's whole world: it does not see the parent conversation, the user's attachments, or a sibling's result. The repository's eleven-section brief exists because of that boundary, and its five-section report exists so the lead can read results without reading files.

Parallelism is a property of the message, not of a special mode. Several `subagent` calls in one message run concurrently; calls in separate messages run one after another and each costs a turn. The same rule governs a `parallel` node in a recipe.

Every tool call a subagent makes is checked against two policies: the parent session's policy and the agent's own `permissions.rules`. The stricter result wins, in the order `deny > ask > allow`. A subagent's `allow` rule cannot lift a deny in the parent, and a parent `allow` cannot lift a deny in the subagent. That is the trust property that lets the workspace file allow ordinary writes broadly while a reader profile stays read-only: the reader's own rule is the narrower one.

A denied call reaches the child as a refusal it can work around, log, or report as blocked. An `ask` would instead park the run until a person answers; this configuration has none, for the reason given under [Permissions](#permissions).

## Steering

Steering files are persistent rule documents. In vanilla Kiro a steering file may declare an inclusion mode in frontmatter (`always`, `fileMatch`, `manual`). The four files here carry no frontmatter at all; each agent loads the whole directory through `file://.kiro/steering/**/*.md` in its `resources`. The trade-off: the rules are always on for every member of this team, but a rule only reaches the agents whose resources glob loads it.

| File | Defines |
|---|---|
| [orchestration.md](../.kiro/steering/orchestration.md) | The team roster, the five tracks, wave rules, the fix-round budget and the failure ladder. |
| `briefing.md` | The eleven brief sections, the `MODE` values, the report envelope and the four `RESULT` values. |
| `verification.md` | Gate order, severities, the verdict token and the runtime artifacts. |
| `boundaries.md` | Write authority per role, git and dependency rules, private code, tests and secrets. |

The separation is deliberate: an agent profile holds its role and process, while steering holds the rules every role shares. Change a track definition once and all eight agents follow it.

## Hooks

A hook manifest under `.kiro/hooks/` binds a trigger to an action. The two shipped hooks both use `PreToolUse`, which fires before a tool call executes.

```json
{
  "version": "v1",
  "hooks": [
    {
      "name": "guard-destructive-commands",
      "description": "PreToolUse guard that refuses destructive shell commands (force push, hard reset, recursive delete, disk format, cluster delete and similar) before the shell runs. Mirrors the shell deny rules in .kiro/settings/permissions.yaml.",
      "trigger": "PreToolUse",
      "matcher": "shell|execute_bash|execute_cmd|run_command",
      "action": {
        "type": "command",
        "command": ".kiro/hooks/scripts/guard-destructive-commands.sh"
      },
      "timeout": 10,
      "enabled": true
    }
  ]
}
```

Source: `.kiro/hooks/00-guard-destructive-commands.json`.

`trigger` is written `PreToolUse` in this repository; the camelCase `preToolUse` also occurs in the wild, and both are accepted. `matcher` is a pipe-separated list of tool names, `timeout` is in seconds, and `enabled` turns the hook off without deleting it.

Kiro writes the tool-call event as JSON to the script's stdin and reads the exit status back:

```text
#   exit 0  -> allow the call
#   exit 2  -> block it, with a one-line reason on stderr for the model
#   exit 1  -> the guard could not run; non-blocking, but visible in the logs
```

Source: `.kiro/hooks/scripts/guard-destructive-commands.sh`.

Any non-zero status other than 2 is non-blocking: the call proceeds and the guard's failure shows in the logs. The guards exit 1 when `python3` is missing, so a broken guard fails open with a visible log line instead of blocking every call.

Two guards ship:

- `00-guard-destructive-commands.json` refuses force pushes, hard resets, forced cleans, recursive deletes, disk formats, cluster deletes and similar operations. It mirrors the shell deny list in `permissions.yaml`.
- `01-check-secrets.json` refuses a write or a shell command whose payload contains a credential-shaped string. It matches shell tools on purpose: a token can leak through a command line, a log or shell history just as easily as through a file.

The guards are heuristics, not sandboxes, and they deliberately err toward blocking. `guard-destructive-commands.sh` sees the raw command string before the shell parses it, so it catches patterns that quoting or command splitting hides from a glob rule. The cost is over-blocking: a command that merely quotes a destructive pattern, such as `echo 'rm -rf /'`, is refused as well. When that happens the reason names the deny pattern it matched, and the agent is expected to ask the human to run the command manually.

`check-secrets.sh` never prints the matched value, truncates it, or writes it to disk. The refusal names the rule and a short prefix hint, nothing more. It also has no placeholder allowlist: a value that looks like a credential is blocked wherever it appears, so documentation samples must be written so they cannot match.

The permission engine and the hooks are independent layers with different failure modes. The engine matches tool names and capability patterns; the hooks run a subprocess and inspect the payload. Both must pass. A hook block is a refusal the agent can act on, never a prompt.

## Skills

A skill is a directory under `.kiro/skills/` containing `SKILL.md`. The frontmatter carries exactly two fields, `name` and `description`; the gate rejects anything else. The directory name must equal `name`, and the description starts with `Use when`, because the description is the trigger the model reads, not a summary for humans.

```yaml
---
name: verification
description: Use when deciding what counts as evidence and how to run the gate.
---
```

Source: `.kiro/skills/verification/SKILL.md`.

Skills use progressive disclosure. Because every agent's `resources` includes `skill://.kiro/skills/**/SKILL.md`, the metadata sits in context; the body is loaded only when the model decides the skill applies. The body can therefore be a full procedure without spending context on every turn.

The repository ships three first-party skills: `orchestrate` (pick a track and build the wave plan), `briefing` (write one worker's brief) and `verification` (judge evidence and run the gate). Each is a procedure with a checklist and anti-patterns, and each names a steering file as the authority, so a procedure can be revised without changing the rule it implements.

## Specs

Specs live under `.kiro/specs/<feature>/` and come in three files:

- `requirements.md`: what must be true. Functional and non-functional requirements use the EARS form `WHEN <event> THE system SHALL <response>`, one behaviour per id, plus Given/When/Then acceptance scenarios that name the requirement they prove.
- `design.md`: how the work splits so parallel writers can build it. Its sections mirror the architect's plan: `APPROACH`, `CONTRACTS`, `TASKS`, `WAVES`, `INTEGRATION`, `VERIFY ALL`, `RISKS`, `UNKNOWNS`.
- `tasks.md`: the task list with one role tag per task, an `OWNS:` file list, numbered acceptance criteria, an exact `VERIFY` command and wave headings.

The template carries a ceremony dial in `requirements.md`:

```yaml
---
depth: standard
# prototype | standard | production — the ceremony dial for this spec:
#   prototype  = a short spec; no separate design; tasks optional.
#   standard   = this set: requirements + design + tasks (default for feature-sized work).
#   production = this set plus the repository's review, security and readiness gates.
---
```

Source: `.kiro/specs/_template/requirements.md`.

The EARS row format keeps a requirement testable and gives the acceptance criteria and the tests a shared id:

```markdown
| FR-1 | WHEN `<event>` THE system SHALL `<response>`. | `<issue, brief, or user request>` |
```

Source: `.kiro/specs/_template/requirements.md`.

Specs are optional for a small change. They pay off when the job is feature-sized: the `AC` ids become the hand-off contract, each implementer copies the scenarios it covers into its brief's `ACCEPTANCE CRITERIA`, and `tester` in `WRITE` mode turns the same ids into tests.

## Permissions

Permissions exist at two levels. `.kiro/settings/permissions.yaml` in this repository is the policy source of record: its rules are the workspace-level capability policy every session and subagent should inherit. An agent's `permissions.rules` narrows or refuses specific capabilities for that profile. A call is allowed only when both levels allow it.

Kiro does not read that repository file directly as the workspace policy. Current Kiro loads permission rules from the user-scoped `~/.kiro/settings/permissions.yaml` and the workspace-scoped `~/.kiro/workspace-roots/<hash>/permissions.yaml`. The workspace store lives per-user outside the repository, so a cloned repo cannot inject permission rules; trust is something you configure on your own machine. Copy the rules from this repository's `.kiro/settings/permissions.yaml` into your user-scoped file, or approve them once interactively. The guard hooks still read their deny patterns from the repository file, which is why it stays the source of record.

The workspace file states the evaluation rule plainly: every matching rule is considered and the most restrictive effect wins, in the order `deny > ask > allow`. Specificity is not a tie-breaker, so a broad `ask` rule outranks a narrow `allow` rule. That is the property that makes the file safe to widen: adding an allow rule cannot quietly disable a deny.

There are zero `ask` rules. An `ask` parks the run until a human answers, which defeats unattended subagent work. Every judgement is made once, in the file: a call is allowed outright or refused outright. A refusal is actionable; a prompt stops the whole run until someone is awake.

### Contract v3: writes are allowed at workspace level

> Ordinary file writes are allowed for every path, so the builder roles (implementer, implementer-alt, tester, debugger) edit code without stopping on a permission prompt. That broad allow does not weaken the deny list below: key material, credential stores, and the policy and hook directories stay refused, because deny outranks allow no matter which rule comes first or how specific it is. Read-only roles (architect, explorer, reviewer) are restricted by their own agent-level rules, not by this file; a workspace allow is deliberately not a per-role scope, and it must not be used as one.

Source: the header of `.kiro/settings/permissions.yaml`.

The broad write rule and the capability baseline look like this:

```yaml
  - { capability: fs_read, effect: allow }
  # Workspace-wide write access (contract v3): builder roles edit ordinary files
  # without a prompt. The deny list further down is the exception list, and it
  # wins by evaluation order rather than by position.
  - { capability: fs_write, match: ["**"], effect: allow }
```

Source: `.kiro/settings/permissions.yaml` (excerpt).

The exception list wins over that allow:

```yaml
  - capability: fs_write
    effect: deny
    match:
      - "**/*.pem"
      - "**/*.key"
      - "**/id_rsa"
      - "**/.ssh/**"
      - "**/.env"
      - "**/.env.*"
      - "**/secrets/**"
      - "**/.aws/credentials"
```

Source: `.kiro/settings/permissions.yaml` (excerpt).

The `**/.env.*` glob intentionally also blocks `.env.example`. A human writes an env template by hand; an agent does not need one to build code, and carving out an exception for the harmless-looking file would also teach the wrong habit about the dangerous ones.

Read-only roles are not made read-only by the workspace file. Each carries a pair of rules: an `fs_write` allow for `.kiro/orchestration/**`, then an `fs_write` deny over `**` that excludes that directory, so the allow is the only surviving write scope. `architect` and `explorer` also deny `shell` outright. `reviewer` pre-approves the four git read commands it needs to see a change and denies every other shell call the same way:

```yaml
    - { capability: shell, match: ["git diff*", "git status*", "git log*", "git show*"], effect: allow }
    - { capability: shell, match: ["*"], exclude: ["git diff*", "git status*", "git log*", "git show*"], effect: deny }
```

Source: `.kiro/agents/reviewer.md` (excerpt).

Subagents are pre-approved by name. An agent profile that exists under `.kiro/agents/` is not trusted merely for existing; a name missing from this list falls through to the engine default instead of being auto-approved:

```yaml
  - capability: subagent
    effect: allow
    match:
      - orchestrator
      - explorer
      - architect
      - implementer
      - implementer-alt
      - tester
      - debugger
      - reviewer
```

Source: `.kiro/settings/permissions.yaml` (excerpt).

The shell deny list covers destructive git and infrastructure operations: force push, hard reset, forced clean, forced checkout, branch deletion, recursive delete, `docker system prune`, `terraform destroy`, `kubectl delete`, `mkfs` and `sudo rm`. Shell patterns support only `*`, so they match substrings of the command string and cannot distinguish a flag from prose quoted inside it. The guard hook refines the same list with anchored regexes; both layers are deliberately conservative.

The baseline also declares capabilities the team does not currently use, such as `mcp`, `web_fetch` and `web_search`. Declaring them keeps an undeclared capability from falling through to an engine default that might resolve to `ask`.

One operational caveat:

> Kiro CLI's "always allow" approval flow rewrites this file to persist the choice and may strip every comment in it. The rules survive; the rationale may not.

Source: the header of `.kiro/settings/permissions.yaml`.

That is why the policy's reasoning is documented in this file as well. If the header disappears after an approval, the rules still describe what is allowed; this page still describes why.

## Workflow recipes

A recipe is a JSON file at `.kiro/workflows/<name>.workflow.json`. It has four root fields:

- `name`: the recipe name used by `/workflow run`.
- `description`: what the recipe covers, including its fixed shape and when to use the interactive orchestrator instead.
- `inputs`: a map from a bare input name to a type hint: `prompt`, `file` or `string`.
- `steps`: the node tree.

Declared inputs are referenced bare. The name inside the braces must be a declared input; a bare token that is not declared is left literal, and the repository gate flags it as an undeclared token.

```json
  "inputs": {
    "slug": "string",
    "question": "prompt"
  },
```

Source: `.kiro/workflows/investigate.workflow.json` (excerpt).

### Node types

| Type | Fields | Behaviour |
|---|---|---|
| `step` | `id`, `agent`, `prompt`; optional `artifacts` and `captureOutput` | One agent turn. `artifacts` maps a logical name to the path the step writes; `captureOutput` keeps the final message for later templates. |
| `sequence` | `id`, `steps` | Runs its children in order. Available in the schema; none of the shipped recipes needs one, because a flat step list already runs in order. |
| `parallel` | `id`, `branches`; optional `joinPolicy` | Runs branches concurrently. `joinPolicy` is `all`, `allSettled` or `any`; the shipped recipes use `all` for a build and `allSettled` for read-only scouting. |
| `repeat` | `id`, `steps`, `maxIterations`; optional `onMaxIterations` and `stopCondition` | Runs the body until the stop condition holds. `onMaxIterations` is `abort`, `continue` or `pause`. |

A stop condition is one of:

| Condition | Field | Used by |
|---|---|---|
| `containsText` | a literal string the body's output must contain | `deliver-feature`, on `VERDICT: PASS` |
| `completionSignal` | a named completion signal | no shipped recipe |
| `fileCheck` | `{ path, jsonPath, value }` | `troubleshoot-until-verified`, on `verdict.json` |

### Templates

| Template | Resolves to | Rule |
|---|---|---|
| `{{slug}}`, `{{task}}`, `{{question}}`, `{{issue}}` | A declared input | The name must appear under `inputs`. |
| `{{previous.output}}` | The final message of the immediately preceding step | Never in a first node, and never inside a parallel branch, where "previous" is ambiguous. |
| `{{stepId.output}}` | The final message of a named earlier step | The step id must appear earlier in the recipe. |
| `{{artifacts.name}}` | The path declared in an earlier step's `artifacts` | A step after a parallel node may reference its branches' artifacts. |

The last rule is what makes a fan-in work. In `investigate`, three explorer branches declare `f1`, `f2` and `f3`, and the report step after the parallel node reads `{{artifacts.f1}}`, `{{artifacts.f2}}` and `{{artifacts.f3}}` as file paths.

Limits: at most 50 static steps (a repeat body counts once, not once per iteration), at most 8 levels of nesting, and every node id unique within the recipe. `scripts/validate.sh` enforces the 50-step budget, unique ids, declared tokens and the no-`previous.output`-inside-parallel rule; Kiro's own validator checks the rest.

### A repeat body runs at least once

Kiro evaluates a stop condition after the body, not before it. Every `repeat` therefore performs at least one iteration, even when the state the condition tests was already true when the run started.

The shipped loops accept that cost:

- `deliver-feature` runs `fix`, `re-verify`, then `re-review`. If the first review already returned `VERDICT: PASS`, the loop still performs all three; the re-review re-emits the same verdict and the loop stops. The price is one redundant gate and review, not a wrong result.
- `troubleshoot-until-verified` checks `.kiro/orchestration/<slug>/verdict.json` for `"verdict": "PASS"`. That file does not exist before the first `verify` step, so at least one fix-and-verify pass is required anyway.

Do not write a loop that relies on a zero-iteration guard. If a step must not run when the condition is already true, make that decision in the prompt or split the recipe.

A bounded loop uses `maxIterations`. The shipped loops use 2, matching the two-fix-round budget in steering, and `onMaxIterations: "pause"` so an exhausted loop stops for a human rather than discarding the work (`abort`) or starting a third round (`continue`).

```json
    {
      "type": "repeat",
      "id": "fix-rounds",
      "maxIterations": 2,
      "onMaxIterations": "pause",
      "stopCondition": {
        "containsText": "VERDICT: PASS"
      },
      "steps": [
        {
          "type": "step",
          "id": "fix",
          "agent": "implementer",
          "prompt": "Read `.kiro/orchestration/{{slug}}/review.md`. Fix every HIGH and MEDIUM finding and every gate failure recorded in `.kiro/orchestration/{{slug}}/gate.json`. You own only the files the review concerns. Rerun the checks the review cites."
        },
        {
          "type": "step",
          "id": "re-verify",
          "agent": "tester",
          "prompt": "MODE VERIFY: re-run the full gate on the current tree in order: typecheck, lint, tests, build. Edit nothing except rewriting `.kiro/orchestration/{{slug}}/gate.json` with the canonical shape: `verdict` set to PASS or FAIL, a `findings` array, and an `evidence` string. Use PASS only when the whole gate is green. Finish with send_message severity success when the gate ran.",
          "captureOutput": false
        },
        {
          "type": "step",
          "id": "re-review",
          "agent": "reviewer",
          "prompt": "Read `.kiro/orchestration/{{slug}}/verdict.json` and the existing review at `.kiro/orchestration/{{slug}}/review.md`, then re-review the working-tree change after the fixes. Update `.kiro/orchestration/{{slug}}/review.md` and `.kiro/orchestration/{{slug}}/verdict.json`. End your final message with `VERDICT: PASS` or `VERDICT: FAIL` alone on its line."
        }
      ]
    }
```

Source: `.kiro/workflows/deliver-feature.workflow.json` (excerpt).

### Validating and running

Two checks catch different classes of error. Ask Kiro to run the built-in validator on a saved recipe, for example: run `validate_workflow` on `.kiro/workflows/deliver-feature.workflow.json`. That checks the recipe against Kiro's own schema and reference rules. The offline gate is `./scripts/validate.sh`; it checks the parts that can be checked without Kiro.

Run a recipe from a client with workflows enabled, passing its inputs as flags: `/workflow run deliver-feature --slug invoice-api --task "Add an invoices API with tests"`.

Kiro injects a `send_message` tool into workflow steps. A step uses it to signal its outcome, with a severity of `success`, `warning`, `error` or `info`. The shipped prompts end a successful step with `send_message severity success`.

## What this repository does NOT use

The Kiro surface is larger than this repository needs. Three parts are deliberately unused:

- **Watch nodes.** Kiro can watch a file or glob and start work when it changes. Not used: the triggers here are a human request and an explicit run, and a watcher would fire while writers are mid-edit.
- **MCP servers.** Kiro can attach Model Context Protocol servers for external tools. Not used: the team works through files, shell and git, and an external tool surface would widen the permission model without adding a task.
- **Powers.** Kiro powers bundle steering, skills and MCP servers for a domain. Not used: the three first-party skills are small, and every agent already loads the steering directory.

Other variants of the workflow schema are available but absent from the shipped recipes: `sequence` nodes, the `any` join policy, and `completionSignal` stop conditions. They are documented above so a recipe author knows the surface; adding one is a recipe change, not a new mechanism. `captureOutput` stays at its default except where a step's handoff is its file artifact: `plan` and the troubleshoot `repro` step set `"captureOutput": false`, and so do the `verify` and `re-verify` gate steps, whose record is `gate.json`.
