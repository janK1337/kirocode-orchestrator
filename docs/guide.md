# kirocode-orchestrator — the guide
Kiro reads a project-root `.kiro/` directory, and this repository is that directory: one lead agent plus seven specialists, expressed as plain configuration files, with no server and no application code. Part 1 explains each Kiro mechanism the configuration relies on, enough to build a new hook, recipe or agent without guessing at a schema. Part 2 is the operator manual: which track to pick, what a good brief and a good report look like, how findings and failures move between agents, and what lands on disk.
## Contents
- [Part 1 — How everything works](#part-1--how-everything-works): [Custom agents](#custom-agents) · [Delegation](#delegation-with-the-subagent-tool) · [Steering](#steering) · [Hooks](#hooks) · [Skills](#skills) · [Specs](#specs) · [Permissions](#permissions) · [Workflow recipes](#workflow-recipes)
- [Part 2 — Running the team](#part-2--running-the-team): [Tracks](#tracks) · [Writing a brief](#writing-a-brief) · [Reading a report](#reading-a-report) · [Fix rounds and the ladder](#fix-rounds-and-the-ladder) · [A BUG walkthrough](#a-bug-walkthrough) · [Workflows instead of chat](#workflows-instead-of-chat) · [Escalation](#escalation) · [Artifacts](#artifacts)
# Part 1 — How everything works
Every mechanism this repository relies on lives in `.kiro/` as plain files: agent profiles, steering rules, hook manifests, permission rules and workflow recipes. Skills and specs are Kiro mechanisms too; this repository ships neither, and both are described below as extension points.
## Overview
| Path | Holds | Loaded |
|---|---|---|
| `.kiro/agents/*.md` | One custom agent per file: YAML frontmatter plus the system prompt as the Markdown body. | When a session starts with that agent, for example `kiro-cli chat --agent orchestrator`. |
| `.kiro/steering/*.md` | Always-on rule documents. | By each agent's `resources` glob; no inclusion frontmatter in this repository. |
| `.kiro/hooks/*.json` | Hook manifests, with their scripts in `.kiro/hooks/scripts/`. | Before a matched tool call runs. |
| `.kiro/workflows/*.workflow.json` | Declarative recipes for unattended runs. | When the client runs the named recipe. |
| `.kiro/settings/permissions.yaml` | Workspace-level capability policy, the source of record. | As policy source; Kiro loads rules from your user-scoped file (see Permissions). |
| `.kiro/orchestration/<slug>/` | Runtime artifacts: plan, briefs, reviews, verdicts, reproductions, report. | Written during a job; gitignored. |

The same tree configures every Kiro surface: the IDE (Windows, macOS, Linux), the CLI, the VS Code extension and Kiro Web. Nothing here is surface-specific. The one per-client step is enabling workflow recipes: in the IDE, Workspace Configuration → Workflows, which sets `kiroAgent.workflows.enabled`; in the CLI, `/settings features`.

Because configuration is plain files, the repository gate `./scripts/validate.sh` can check it with `bash` and `python3` alone, without a Kiro process. The gate parses JSON and YAML, checks agent frontmatter, resolves workflow agent references, checks recipe tokens and node ids, smoke-tests the hooks, resolves Markdown links, and scans for secret-shaped strings.
## Custom agents
A custom agent is one Markdown file under `.kiro/agents/`. The YAML frontmatter configures the profile; the Markdown body is the system prompt. The file stem must equal `name`, which is what the picker, the `subagent` tool and a workflow's `agent` field address.

| Field | Purpose |
|---|---|
| `name` | Agent identifier; must equal the file stem. The gate fails on a mismatch. |
| `description` | What the agent does and when to use it; shown in agent pickers and read by the lead. |
| `tools` | Selectors the agent may use: `read`, `write`, `shell`, `subagent`. An agent without `subagent` cannot delegate. |
| `excludedTools` | Subtracts a selector even when a broader tool set or an engine default would include it. |
| `resources` | `file://` and `skill://` globs loaded for this agent. All eight profiles load exactly `.kiro/steering/**/*.md`. |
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
Steering files are persistent rule documents. In vanilla Kiro a steering file may declare an inclusion mode in frontmatter (`always`, `fileMatch`, `manual`). The two files here carry no frontmatter at all; each agent loads the whole directory through `file://.kiro/steering/**/*.md` in its `resources`. The trade-off: the rules are always on for every member of this team, but a rule only reaches the agents whose resources glob loads it.

| File | Defines |
|---|---|
| [orchestration.md](../.kiro/steering/orchestration.md) | The team roster, the five tracks, wave rules, the fix-round budget and the failure ladder; also who may write what, and the git, dependency, private-code, test and secret rules. |
| [briefing.md](../.kiro/steering/briefing.md) | The eleven brief sections, the `MODE` values, the report envelope and the four `RESULT` values; also evidence, gate order, severities, the verdict token and the runtime artifacts. |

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
A skill is a directory under `.kiro/skills/` containing `SKILL.md` whose frontmatter carries exactly two fields, `name` and `description`; the directory name must equal `name`, and the description starts with `Use when`, because the description is the trigger the model reads. Workspace skills under `.kiro/skills/` load for every agent by default: custom agents inherit the default steering files, skills and AGENTS.md unless `chat.disableInheritingDefaultResources` is set, so an explicit `skill://.kiro/skills/**/SKILL.md` entry in `resources` is optional pre-selection, not the delivery path. The metadata then sits in context and the body loads only when the model decides the skill applies, so a skill can hold a full procedure without spending context every turn; this repository ships no skills, and adding your own `.kiro/skills/<name>/SKILL.md` is the extension point.
## Specs
Specs are an optional Kiro mechanism, not part of this configuration: Kiro's spec flow, or a hand-written spec directory, keeps requirements, design and tasks next to each other for feature-sized work. This repository ships no spec templates; adding `.kiro/specs/<feature>/` is the extension point.

Spec-first is worth it when a `MEDIUM/LARGE` job spans more than one wave, crosses several modules, needs sign-off before code exists, or will be handed to another session. The three files are:

1. `requirements.md`: one behaviour per requirement in EARS form — `WHEN <event> THE system SHALL <response>` — plus Given/When/Then acceptance scenarios whose ids become the hand-off contract.
2. `design.md`: `APPROACH`, `CONTRACTS`, `TASKS`, `WAVES`, `INTEGRATION`, `VERIFY ALL`, `RISKS`, `UNKNOWNS`, mirroring the architect's plan so a plan can be pasted in without translation.
3. `tasks.md`: one block per task, tagged `[implementer]`, `[tester]` or `[debugger]`, with `OWNS:`, `READS:`, `DO:`, `ACCEPT:`, `VERIFY:` and `DEPENDS:`.

The spec's task list is the wave plan; it does not get a second translation step. `OWNS:` becomes `FILES YOU OWN`, the `AC` ids become `ACCEPTANCE CRITERIA` and tests, and a checked box means built and verified, not merely attempted. A `SMALL` job does not need a spec.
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

That is why the policy's reasoning is documented in this file as well. If the header disappears after an approval, the rules still describe what is allowed; this guide still describes why.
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
## Not used here
The Kiro surface is larger than this repository needs. Watch nodes, MCP servers and powers are deliberately unused: a watcher would fire while writers are mid-edit; the team works through files, shell and git, so an external tool surface would only widen the permission model; and no skill bundle is needed because every agent already loads the steering directory.

Other variants of the workflow schema are available but absent from the shipped recipes: `sequence` nodes, the `any` join policy, and `completionSignal` stop conditions. They are documented above so a recipe author knows the surface; adding one is a recipe change, not a new mechanism. `captureOutput` stays at its default except where a step's handoff is its file artifact: `plan` and the troubleshoot `repro` step set `"captureOutput": false`, and so do the `verify` and `re-verify` gate steps, whose record is `gate.json`.
# Part 2 — Running the team
This is the operator manual for the eight-agent team. It assumes the methodology in [orchestration.md](../.kiro/steering/orchestration.md) and shows how a human drives it: which track to pick, what a good brief and a good report look like, how findings and failures move between agents, and what lands on disk.
The vocabulary is fixed. Tracks are `QUESTION | TRIVIAL | SMALL | MEDIUM/LARGE | BUG`; a brief has eleven sections; every worker report uses the five-section envelope; a review ends in a verdict token. Use these words unchanged in chat, in briefs and in artifacts.
## Tracks
Pick the lightest track that fits and name it in your first line. Ties go to the lighter track; anything touching auth, security, payments or user data takes the heavier one.

| Symptom | Track | Who runs | What changes |
|---|---|---|---|
| A question about how the code works, or which command to run; no edit wanted. | `QUESTION` | Explorers, several in parallel when the question is broad; an architect only to synthesize a long investigation. | Nothing. The answer names file paths and commands. |
| One obvious edit in one or two files, no design choice. | `TRIVIAL` | Implementer alone. | The edit and its VERIFY command. No plan, no review, unless the edit touches auth, security, payments or user data. |
| A few files with an approach obvious from the code. | `SMALL` | Explorer → the orchestrator's own plan → implementer and tester wave(s) → tester VERIFY and reviewer → fix rounds. | The planned files, tests when the criteria are clear, and the report. |
| A new feature, several modules or layers, or an approach that is not yet clear. | `MEDIUM/LARGE` | Architect → plan → waves → one serial integration task → checks → fix rounds. | A plan with task ownership, then the written change and tests. |
| A bug report, a crash or a failing check. | `BUG` | Debugger with the exact symptom, error text and repro steps → tester VERIFY and reviewer. | A minimal fix, a regression test and `repro.json`. |

**QUESTION: "Where are HTTP routes registered?"**
Two explorers in one message: one maps the router files, one returns the test, lint and build commands. No architect is needed for a question this small. The answer cites `src/http/app.ts:24` and `src/http/routes.ts:7`, and nothing in the tree changes.

**TRIVIAL: rename `fetchUser` to `getUser`.**
One implementer owns `src/users/api.ts` and `src/users/page.tsx`. The brief carries GOAL, FILES YOU OWN, ACCEPTANCE CRITERIA and VERIFY; no plan and no review, because the rename touches no auth, payment or user data. `npm run typecheck && npm test -- users` passes and its output is the evidence.

**SMALL: add a `limit` parameter to the existing search endpoint.**
Two explorers (handler and test conventions) → a one-wave plan in `plan.md` → implementer on `src/search/handler.ts` beside tester WRITE on `tests/search/handler.test.ts`, both given the same CONTRACT → tester VERIFY and reviewer in one message → one fix round for a MEDIUM finding → report.

**MEDIUM/LARGE: saved searches with storage, API and UI.**
Architect writes approach, contracts, task ownership and waves to `plan.md` → W1 API and tests, W2 UI, then the serial integration task for the route registry → tester VERIFY plus two reviewers with a FOCUS each (correctness; security) → fix rounds → report. A job this size may start from a spec; see [Specs](#specs).

**BUG: CI fails on "monthly report includes the last day of the month".**
Debugger gets MODE DIAGNOSE, the failing command, the assertion text verbatim and the fixture path. It writes `repro.json`, proves the boundary error, fixes it and adds a regression test → tester VERIFY runs the gate and writes `verdict.json` → reviewer writes `review.md` → report. The full walkthrough is below.
## Writing a brief
A worker starts from zero: it sees neither the conversation nor another worker's report. The brief is its whole world. Every brief has the same eleven sections, in this order: `GOAL, MODE, CONTEXT, FILES YOU OWN, READ FOR PATTERNS, CONTRACT, OUT OF SCOPE, ACCEPTANCE CRITERIA, VERIFY, PARALLEL, SKILLS`. The full rules are in [briefing.md](../.kiro/steering/briefing.md); the table below is the quality bar for each section.

| Section | Quality rule | Defect it prevents |
|---|---|---|
| `GOAL` | One sentence stated as an outcome ("every request carries an id"), not as keystrokes. | A worker that follows steps without knowing when it is done. |
| `MODE` | One of `WRITE \| VERIFY \| REVIEW \| FIX \| DIAGNOSE`; omitted only for a plain builder. | A verifier that edits, or a writer that stops at analysis. |
| `CONTEXT` | Why the work exists, plus every known fact pasted verbatim: paths, signatures, commands, the exact error. Say "unknown" where it is unknown, and where it could be established. | A worker spending its turn rediscovering a fact, or building on a different answer than the plan assumed. |
| `FILES YOU OWN` | Exact paths, marked `(new)` where it creates, taken from explorer or architect. Disjoint from every brief in the same wave. | Two writers on one file, or a worker widening its own scope. |
| `READ FOR PATTERNS` | Named existing files that show the house style: naming, error handling, logging, test setup. | A correct change that does not look like the codebase. |
| `CONTRACT` | Interfaces verbatim, identical in every brief that shares them: signatures, headers, payloads, error codes. | Two incompatible halves that fail checks for a reason no brief admits. |
| `OUT OF SCOPE` | Named files and topics to leave alone: shared files, generated code, other modules. | A keen worker refactoring beyond its task. |
| `ACCEPTANCE CRITERIA` | Numbered, each one checkable by someone who did not write the code, including the edge cases. | A worker that cannot self-check and a reviewer with nothing to review against. |
| `VERIFY` | The exact commands that prove this task, not a weaker smoke check; the gate stages it must pass. | "Tests pass" with no command behind it. |
| `PARALLEL` | `alone`, or `parallel with N agents; they own: <paths>`, matching the wave. | A worker that waits for, or collides with, a sibling. |
| `SKILLS` | Optional: one to three skills or other session resources you add yourself, named exactly; omit when none apply. | A worker missing the method the job needs. |

Two rules decide whether a brief is usable at all. The `CONTRACT` comes from one source and is pasted, never paraphrased: two versions in one wave produce two incompatible halves. And `CONTEXT` carries the facts instead of pointing at them: a worker sent to search for a path may come back with a different answer than the plan was built on.
### Example brief
The block below is one complete brief for a SMALL task in a made-up Express app. Every path in it belongs to that project. The criteria are numbered, the commands are exact, and the test file is named because no tester shares this wave. The `SKILLS` line names skills you add yourself; this repository ships none, so omit it when none apply.
```
GOAL: Every HTTP request to the API carries a request id that is echoed to the client and included in exactly one access log line.
MODE: WRITE
CONTEXT: Support cannot correlate a client report with a log line. `src/http/app.ts` builds the Express app; `requestLogger` there already emits one JSON line per request and reads `res.locals.requestId`. `src/middleware/logger.ts` shows the middleware shape and the log fields. Node 22, Express 4, TypeScript strict; `crypto.randomUUID` is available.
FILES YOU OWN: `src/middleware/requestId.ts` (new), `src/http/app.ts`, `test/middleware/requestId.test.ts` (new)
READ FOR PATTERNS: `src/middleware/logger.ts` (middleware shape and log call), `test/http/health.test.ts` (supertest setup)
CONTRACT: Header `x-request-id`. An incoming value is kept when it matches /^[A-Za-z0-9._-]{1,128}$/; otherwise generate a UUID v4. Set the header on every response and attach the id to `res.locals.requestId`. The access line is {"level":"info","msg":"request","requestId":"<id>","method":"GET","path":"/health","status":200,"durationMs":3}.
OUT OF SCOPE: Route handlers, logger formatting, auth, CORS, `package.json` and the lockfile.
ACCEPTANCE CRITERIA:
1. A request with `x-request-id: abc-123` receives `x-request-id: abc-123`.
2. A request without the header receives an RFC 4122 v4 UUID in `x-request-id`.
3. A value with invalid characters or more than 128 characters is replaced by a generated UUID.
4. Exactly one access log line per request carries the same id plus method, path, status and durationMs.
5. `GET /health` still returns 200 with {"status":"ok"}.
6. Tests cover criteria 1-3 and fail when the response header is absent.
VERIFY: npm run typecheck && npm test -- request-id && npm run lint -- src/middleware/requestId.ts src/http/app.ts
PARALLEL: alone; no other writer owns these paths.
SKILLS: input-validation, structured-logging (skills you add yourself; omit when none apply)
```
### Example report
Every worker's final message ends with the envelope `RESULT / CHANGED / VERIFIED / REVIEW / OPEN`. This is a complete report for the brief above.
```
RESULT: done
CHANGED:
- src/middleware/requestId.ts (new): validates or generates the id, sets res.locals and the response header.
- src/http/app.ts: mounts requestId before requestLogger.
- test/middleware/requestId.test.ts (new): 6 cases, including invalid-character and 129-character headers.
VERIFIED:
- `npm run typecheck` -> `tsc --noEmit` exited 0.
- `npm test -- request-id` -> `Tests  6 passed (6)`.
- `npm run lint -- src/middleware/requestId.ts src/http/app.ts` -> `0 problems`.
REVIEW: All six criteria met; no fixes were needed after the first green run. The logger already read res.locals.requestId, so criterion 4 is covered by the app-level test.
OPEN: The regex accepts dots and underscores. Values from an upstream gateway that uses other characters are replaced rather than rejected. No shared file was touched.
```
## Reading a report
The orchestrator reads the envelope, not the prose above it. Each section has one job.

| Section | Read it as | What makes it unacceptable |
|---|---|---|
| `RESULT` | One of `done \| partial \| blocked \| needs-context`, with the exact meaning below. | `done` with nothing under `VERIFIED`. |
| `CHANGED` | Files and areas actually touched. Compare them with `FILES YOU OWN`. | A path outside the owned list, which is a boundary violation rather than a change to merge. |
| `VERIFIED` | Commands run and their result lines, quoted. | A summary such as "tests pass", or a broader suite offered in place of the brief's VERIFY commands. |
| `REVIEW` | For a reviewer: the verdict token and findings with severity and `path:line`. For a worker: checks run, fixes applied, what remains. | No `VERDICT:` token; a finding with no location; a PASS beside a HIGH or MEDIUM finding. |
| `OPEN` | Assumptions, risks, follow-ups, `NEEDS FROM OTHERS`, and decisions the orchestrator must make. | Silence about a known risk or an unowned shared-file edit. |

The four `RESULT` values mean exactly this:

- `done`: every acceptance criterion is met and the `VERIFY` commands passed.
- `partial`: some criteria are met, and the rest are listed in `OPEN`.
- `blocked`: the task cannot proceed. The blocker and its exact error are in `OPEN`.
- `needs-context`: the brief lacks a fact the worker cannot establish itself. It names that fact rather than guessing.

Evidence is a command name plus output, quoted. "Tests pass" is not evidence; `Tests  6 passed (6)` is. Unverified work is worse than missing work, because it looks finished. A report that claims success without command results is treated as unverified, and the task is re-briefed with the gate commands spelled out.

`needs-context` is neither a failure nor a rung on the ladder. The orchestrator supplies the missing fact, from its own context or from an explorer, and re-dispatches the same agent with a new brief that repeats the whole task and pastes the fact into `CONTEXT`. A missing product decision is the one case that goes to the user. The worker is never told to guess.

`CHANGED` outside `FILES YOU OWN` is a boundary violation. Do not merge around it: re-brief the owner with the correct list, or, if the path is shared, route the edit to the integration task. A task that touched a file it did not own is redone, not patched.
## Fix rounds and the ladder
There are max 2 fix rounds, then the run reports what remains. Rounds are counted in `plan.md` under `## Rounds`, one line per round with its number, the findings it closed and what is still open. A third round is a workflow violation: stop and report the remaining findings with severity instead.

Every failed check and every `HIGH` or `MEDIUM` finding enters a fix round. `LOW` findings are reported and not chased unless the user asks. Each round is a brief to the agent that owns the affected files, never a reference to earlier context.
### A finding becomes a FIX brief
A reviewer finding is turned into a `MODE: FIX` brief to the owner of the file it names. The brief repeats the task's acceptance criteria and adds the finding verbatim: `path:line`, what is wrong, the smallest fix, and the failing command with its output. It names only the files the finding concerns in `FILES YOU OWN`, and it lists the check that failed plus the task's original `VERIFY`. Fix briefs for disjoint files can run in parallel; two findings on one file go to one agent.
### When the debugger takes over
The debugger takes over when the cause is unclear: a check fails with no finding that explains it, the error moves when a fix lands, or a fix round closes without moving the failure. The brief is `MODE: DIAGNOSE` and carries the failing report and the exact error output, verbatim, plus the reproduction steps. The debugger proves a cause before it edits.
### When implementer-alt takes over
`implementer-alt` is the last rung before a report. It takes over when the implementer has failed twice on the same failure, when the debugger's turn did not close it, or immediately when the code is private, client or secret. It receives everything learned: the original brief, the findings, the error text, what was tried and why it did not work. Never a fresh, identical brief.

The ladder is fixed:
```
implementer → debugger → implementer-alt → report
```

Never retry the same agent on the same failure. A `blocked` result on a technical failure enters the ladder; one blocked on a missing secret or a product decision escalates instead. A `needs-context` result does not enter the ladder.
### What the final report says when something remains
When rounds or the ladder run out, the report says so plainly. `RESULT` is `partial` or `blocked`, never `done`. `REVIEW` carries `VERDICT: FAIL` when a review failed, and every remaining finding with its severity and `path:line`. The report names the rounds used ("2 of 2"), quotes what actually passed, states what was not run and why, and gives the next action. It is written to `report.md` and repeated in chat in at most 12 lines.
## A BUG walkthrough
A failing CI job on a made-up service, end to end. The repository is `catalog-service`, the failing job is `test`, and the failure is reproducible on a laptop.

**1. Pick the track and open the job.** The symptom is a bug, so the track is `BUG`. The plan at `.kiro/orchestration/monthly-boundary/plan.md` names T1 (debugger, `DIAGNOSE`) and the check stage that follows it.

**2. Brief the debugger.** `.kiro/orchestration/monthly-boundary/briefs/T1.md` carries:

- `GOAL`: January's monthly report includes orders placed on 31 January, with a regression test.
- `MODE: DIAGNOSE`.
- `CONTEXT`: CI job `test` is red on `main`; the same failure appears locally. Exact error, quoted:
```
FAIL  tests/reports/monthly.test.ts > monthly report > includes the last day of the month
AssertionError: expected [ '2026-01-02' ] to deeply equal [ '2026-01-02', '2026-01-31' ]
```

- `FILES YOU OWN`: `src/reports/monthly.ts`, `tests/reports/monthly.test.ts`, `tests/fixtures/orders-january.json`.
- `ACCEPTANCE CRITERIA`: 1. `repro.json` records the command, input, observed and expected output. 2. The January report returns both fixtures. 3. The regression test fails on the old code and passes on the fix. 4. No other month boundary changes.
- `VERIFY`: `npm test -- reports/monthly && npm run typecheck`.
- `PARALLEL`: alone.

**3. Reproduce and record.** The debugger reproduces with `npm test -- reports/monthly`, then writes `.kiro/orchestration/monthly-boundary/repro.json`:
```json
{
  "command": "npm test -- reports/monthly",
  "input": "tests/fixtures/orders-january.json (orders on 2026-01-02 and 2026-01-31)",
  "observed": "1 row: 2026-01-02",
  "expected": "2 rows: 2026-01-02 and 2026-01-31"
}
```

The cause is a boundary: `src/reports/monthly.ts:41` computes the end as midnight of the last day and filters with `< end`, so an order placed later on 31 January falls outside the window. The fix is the smallest one: make the end exclusive at the first day of the next month and keep the comparison. The debugger adds a regression test that asserts both boundary rows and reports `done` with the before-and-after command output quoted under `VERIFIED`.

**4. Gate the fix.** `briefs/T2.md` briefs the tester with `MODE: VERIFY`, the changed files and the gate commands. The tester runs typecheck, lint, the full test suite and the build, in that order, and writes `.kiro/orchestration/monthly-boundary/verdict.json`:
```json
{"verdict": "PASS", "findings": [], "evidence": "typecheck 0; lint 0; tests 214 passed; build 0"}
```

**5. Review.** `briefs/T3.md` gives the reviewer `MODE: REVIEW`, the acceptance criteria, the changed files and `FOCUS: boundary arithmetic and regression coverage`. The reviewer writes `.kiro/orchestration/monthly-boundary/review.md` with one LOW finding (the range helper has no comment explaining the exclusive end), and ends its message with `VERDICT: PASS`. A LOW alone leaves the verdict at PASS.

**6. Report.** The orchestrator writes `.kiro/orchestration/monthly-boundary/report.md`: `RESULT: done`, the changed files, the tester's quoted gate output, `VERDICT: PASS` with the LOW noted as open, and the root cause in `OPEN` as a follow-up for the report module's empty-month handling. If the reviewer had returned a HIGH or MEDIUM finding, step 5 would have produced a FIX brief to the debugger and a fresh gate, within the max 2 fix rounds.

Every artifact written along the way: `plan.md`, `briefs/T1.md`, `repro.json`, `briefs/T2.md`, `verdict.json`, `briefs/T3.md`, `review.md`, `report.md`.
## Workflows instead of chat
Three recipes package the common jobs as fixed background runs. They are for work whose shape is already known; for dynamic waves, extra reviewers or mid-run decisions, use the interactive orchestrator agent.
### deliver-feature
```
/workflow run deliver-feature --slug catalog-search --task "Add saved searches to the catalog page"
```

The architect writes `plan.md` and three briefs, `T1` and `T2` for implementers on disjoint files and `T3` for the tester in WRITE mode. The build step runs all three in parallel. The tester then runs the full gate and writes `gate.json`; the reviewer reads that gate record before writing `review.md` and its own `verdict.json`. A repeat node runs a fix step by the implementer, a tester re-verify, and a re-review, at most twice, stopping on `VERDICT: PASS`. The skeleton is one fixed wave of three tasks; a larger job belongs to the interactive orchestrator.
### troubleshoot-until-verified
```
/workflow run troubleshoot-until-verified --slug monthly-boundary --issue "CI fails: monthly report omits orders placed on the last day of the month"
```

The debugger reproduces the issue and writes `repro.json`. A repeat node then alternates a debugger fix with a tester VERIFY step that runs the full gate and writes `verdict.json`; the loop stops when `verdict.json` holds `"verdict": "PASS"` and pauses for a human after two iterations. This is the `BUG` track's skeleton.
### investigate
```
/workflow run investigate --slug route-map --question "How are HTTP routes registered and tested?"
```

Three explorers run in parallel, each writing a cited file: `findings-structure.md`, `findings-conventions.md`, `findings-risks.md`. The architect then synthesizes them into one `report.md` that leads with the answer. The run is read-only and is the `QUESTION` track's skeleton.

A workflow run parks in the background and writes its state under `.kiro/orchestration/<slug>/`; the artifacts, not the chat, tell you what happened. Use a fresh slug for each run, because artifacts of the same name are overwritten. Read the latest verdict, not the first; when a loop exhausts its iterations without a pass, it pauses rather than escalating on its own.
## Escalation
The orchestrator stops and asks the human in four situations. The hard rules behind them are in [orchestration.md](../.kiro/steering/orchestration.md) under "Who may write what".

| Trigger | What the orchestrator does |
|---|---|
| A destructive or irreversible action: force push, hard reset, `clean -f`, branch deletion, history rewrite, dropping or rewriting data, deleting files or data. | Stop before dispatching anything. These are out of bounds in every brief, even when a fix would need one; report why instead. |
| A public-facing change: a public API contract, the auth or permission model, payments or pricing, user-visible behavior, published URLs or documentation. | Present the plan and wait for approval before the wave that changes it. |
| A missing credential or secret. | A worker reports `blocked` with the variable's name. The orchestrator asks the user; the value never enters a brief, a report or a log line. |
| An ambiguous product decision: two defensible behaviors with different user outcomes, a scope cut, a UX tradeoff. | Ask one short question. If the choice is reversible, state the assumption in one line and continue instead of spending the turn. |

Three more cases stop the run rather than ask a design question. A third fix round is a workflow violation: stop and report what remains with severity. A ladder that ends without a fix is reported with the evidence gathered. A task that needs a dependency change, a git state change or an agent outside the roster goes back to the user; the orchestrator does not improvise the role.

Git is read-only for the team: no commits, pushes, stashes, resets, rebases or cleans unless the user asked for that exact operation. A commit the user asks for is not an escalation; a force push is refused even when asked.
## Artifacts
Runtime artifacts live under `.kiro/orchestration/<slug>/`, where `<slug>` is a short kebab-case name for the job. The directory is gitignored: it records how a job ran, not what it delivered. Write an artifact only when the work reaches the stage that owns it; an empty `verdict.json` or a template `review.md` is worse than no file, because a later reader cannot tell an unfinished job from a finished one.

| Path | Written by | Purpose |
|---|---|---|
| `plan.md` | architect; the orchestrator itself in the light tracks | Track, tasks with file ownership, waves `W1..Wn`, and the `## Rounds` heading with one line per fix round. |
| `briefs/T1.md`, `briefs/T2.md`, … | architect; the orchestrator itself in the light tracks | One file per task, the full eleven-section brief. The same text is passed in the subagent prompt. |
| `review.md` | reviewer | Findings by severity with `path:line`, and the latest verdict. |
| `verdict.json` | reviewer after a review; tester at the troubleshoot gate | The machine-readable verdict: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `gate.json` | tester at the deliver-feature verify steps | The full-gate record, same three-key shape: `{"verdict": "PASS" | "FAIL", "findings": [...], "evidence": "..."}`. |
| `repro.json` | debugger | The exact reproduction: command, input, observed output, expected output. |
| `report.md` | orchestrator; architect in the investigate workflow | The final user-facing report, condensed from the workers' envelopes. |

`verdict.json` is not the orchestrator's file. In `deliver-feature` the tester's gate record is `gate.json` and the reviewer's verdict is `verdict.json`; in `troubleshoot-until-verified` the tester's `verdict.json` is the loop's gate file. The orchestrator reads the latest verdict and reports it.

The workflow recipes add their own step outputs under the same slug:

| Path | Written by | Purpose |
|---|---|---|
| `code-summary-a.md`, `code-summary-b.md` | implementer, `deliver-feature` build steps | Short summary of each task's changes and the checks it ran. |
| `test-summary.md` | tester, `deliver-feature` test step | The tests added and their results. |
| `findings-structure.md`, `findings-conventions.md`, `findings-risks.md` | explorer, `investigate` scout steps | Cited findings that the architect synthesizes into `report.md`. |

Only the latest verdict is read. An earlier `VERDICT: PASS` never survives a later `VERDICT: FAIL`, and a `verdict.json` without a green gate is not a pass.
