#!/usr/bin/env bash
#
# Repository gate for kirocode-orchestrator.
#
# Validates the .kiro configuration tree and repository hygiene. Every check
# prints PASS or FAIL; details are indented under the failing check. The script
# exits 0 only when every check passes.
#
# Checks:
#   a. every .kiro/**/*.json parses
#   b. .kiro/settings/permissions.yaml parses as YAML
#   c. agent and skill frontmatter is present and consistent
#   d. workflow agent references exist and are not Kiro-reserved names
#   e. workflow recipes: tokens, unique node ids, node budget, parallel rules
#   f. hook manifests, hook scripts, and guard smoke tests
#   g. relative links in README.md, AGENTS.md and docs/*.md resolve
#   h. no secret-shaped strings in the repository
#   i. .gitignore ignores runtime artifacts

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CHECKS=0
FAILED=0

pass() {
  CHECKS=$((CHECKS + 1))
  printf 'PASS  %s\n' "$*"
}

fail() {
  CHECKS=$((CHECKS + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL  %s\n' "$*"
}

detail() {
  printf '      %s\n' "$*"
}

show_output() {
  if [ -n "$1" ]; then
    printf '%s\n' "$1" | sed 's/^/      /'
  fi
}

# ---------------------------------------------------------------------------
# a. JSON parses
# ---------------------------------------------------------------------------
json_total=0
json_bad=0
while IFS= read -r file; do
  json_total=$((json_total + 1))
  if ! python3 -m json.tool "$file" >/dev/null 2>&1; then
    detail "invalid JSON: $file"
    json_bad=$((json_bad + 1))
  fi
done < <(find .kiro -type f -name '*.json' 2>/dev/null | sort)

if [ "$json_bad" -eq 0 ]; then
  pass "a. .kiro JSON parses ($json_total file(s))"
else
  fail "a. .kiro JSON parses ($json_bad of $json_total invalid)"
fi

# ---------------------------------------------------------------------------
# b. permissions.yaml parses as YAML
# ---------------------------------------------------------------------------
yaml_out=""
if [ -f .kiro/settings/permissions.yaml ]; then
  if yaml_out=$(python3 - 2>&1 <<'PY'
import sys

try:
    import yaml
except ImportError:
    sys.stderr.write(
        "PyYAML is not installed. Install it with:\n"
        "  python3 -m pip install --user pyyaml\n"
    )
    sys.exit(2)

with open(".kiro/settings/permissions.yaml", encoding="utf-8") as handle:
    try:
        yaml.safe_load(handle)
    except yaml.YAMLError as exc:
        sys.stderr.write(str(exc) + "\n")
        sys.exit(1)
PY
  ); then
    pass "b. .kiro/settings/permissions.yaml parses as YAML"
  else
    show_output "$yaml_out"
    fail "b. .kiro/settings/permissions.yaml does not parse as YAML"
  fi
else
  fail "b. .kiro/settings/permissions.yaml is missing"
fi

# ---------------------------------------------------------------------------
# c. agent and skill frontmatter
# ---------------------------------------------------------------------------
c_out=""
if c_out=$(python3 - 2>&1 <<'PY'
import glob
import os
import sys

problems = []
AGENT_REQUIRED = ("name", "description", "tools", "resources")


def read_frontmatter(path):
    with open(path, encoding="utf-8") as handle:
        lines = handle.read().splitlines()
    if not lines or lines[0].strip() != "---":
        return None
    for index in range(1, len(lines)):
        if lines[index].strip() == "---":
            return lines[1:index]
    return None


def top_level_fields(block):
    fields = {}
    for line in block:
        if not line.strip() or line[0] in " \t#":
            continue
        if ":" not in line:
            continue
        key, value = line.split(":", 1)
        key = key.strip()
        if not key or not (key[0].isalnum() or key[0] in "_-"):
            continue
        fields[key] = value.strip()
    return fields


def unquote(value):
    value = value.strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
        return value[1:-1]
    return value


def check_agent(path):
    stem = os.path.splitext(os.path.basename(path))[0]
    block = read_frontmatter(path)
    if block is None:
        problems.append(f"{path}: missing or unclosed YAML frontmatter")
        return
    fields = top_level_fields(block)
    for key in AGENT_REQUIRED:
        if key not in fields:
            problems.append(f"{path}: frontmatter is missing '{key}'")
    name = unquote(fields.get("name", ""))
    if not name:
        problems.append(f"{path}: frontmatter has no name")
    elif name != stem:
        problems.append(
            f"{path}: name '{name}' does not match file stem '{stem}'"
        )
    if not unquote(fields.get("description", "")):
        problems.append(f"{path}: description is empty")


def check_skill(path):
    stem = os.path.basename(os.path.dirname(path))
    block = read_frontmatter(path)
    if block is None:
        problems.append(f"{path}: missing or unclosed YAML frontmatter")
        return
    fields = top_level_fields(block)
    missing = sorted({"name", "description"} - set(fields))
    extra = sorted(set(fields) - {"name", "description"})
    if missing:
        problems.append(f"{path}: skill frontmatter is missing: {', '.join(missing)}")
    if extra:
        problems.append(
            f"{path}: skill frontmatter must contain only name and description; "
            f"unexpected: {', '.join(extra)}"
        )
    name = unquote(fields.get("name", ""))
    if name and name != stem:
        problems.append(f"{path}: name '{name}' does not match directory '{stem}'")


for agent_path in sorted(glob.glob(".kiro/agents/*.md")):
    check_agent(agent_path)
for skill_path in sorted(glob.glob(".kiro/skills/*/SKILL.md")):
    check_skill(skill_path)

for problem in problems:
    print(problem)
sys.exit(1 if problems else 0)
PY
); then
  pass "c. agent and skill frontmatter is valid"
else
  show_output "$c_out"
  fail "c. agent or skill frontmatter is invalid"
fi

# ---------------------------------------------------------------------------
# d. workflow agent references
# ---------------------------------------------------------------------------
d_out=""
if d_out=$(python3 - 2>&1 <<'PY'
import glob
import json
import os
import sys

RESERVED = {
    "plan",
    "planner",
    "quick_plan",
    "kiro_planner",
    "spec",
    "kiro_spec",
    "default",
}
problems = []


def collect_agents(node, found):
    if isinstance(node, dict):
        agent = node.get("agent")
        if isinstance(agent, str):
            found.append(agent)
        for value in node.values():
            collect_agents(value, found)
    elif isinstance(node, list):
        for item in node:
            collect_agents(item, found)


for path in sorted(glob.glob(".kiro/workflows/*.workflow.json")):
    try:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, json.JSONDecodeError) as exc:
        problems.append(f"{path}: cannot parse ({exc})")
        continue
    found = []
    collect_agents(data, found)
    seen = set()
    for agent in found:
        if agent in seen:
            continue
        seen.add(agent)
        if agent in RESERVED:
            problems.append(
                f"{path}: agent '{agent}' is a Kiro-reserved name"
            )
        elif not os.path.isfile(os.path.join(".kiro", "agents", agent + ".md")):
            problems.append(
                f"{path}: agent '{agent}' has no .kiro/agents/{agent}.md"
            )

for problem in problems:
    print(problem)
sys.exit(1 if problems else 0)
PY
); then
  pass "d. workflow agent references resolve"
else
  show_output "$d_out"
  fail "d. workflow agent references do not resolve"
fi

# ---------------------------------------------------------------------------
# e. workflow recipe sanity
# ---------------------------------------------------------------------------
e_out=""
if e_out=$(python3 - 2>&1 <<'PY'
import glob
import json
import re
import sys

TOKEN = re.compile(r"\{\{\s*([^{}]+?)\s*\}\}")
problems = []


def walk(node, ids, parallel_hits, artifact_keys):
    if isinstance(node, dict):
        node_id = node.get("id")
        if isinstance(node_id, str):
            ids.append(node_id)
        artifacts = node.get("artifacts")
        if isinstance(artifacts, dict):
            for key in artifacts:
                if isinstance(key, str):
                    artifact_keys.append(key)
        if node.get("type") == "parallel" and "previous.output" in json.dumps(node):
            parallel_hits.append(node.get("id", "(no id)"))
        for value in node.values():
            walk(value, ids, parallel_hits, artifact_keys)
    elif isinstance(node, list):
        for item in node:
            walk(item, ids, parallel_hits, artifact_keys)


for path in sorted(glob.glob(".kiro/workflows/*.workflow.json")):
    try:
        with open(path, encoding="utf-8") as handle:
            raw = handle.read()
        data = json.loads(raw)
    except (OSError, json.JSONDecodeError) as exc:
        problems.append(f"{path}: cannot parse ({exc})")
        continue
    if not isinstance(data, dict):
        problems.append(f"{path}: top level is not an object")
        continue

    inputs = data.get("inputs", {})
    input_names = set(inputs) if isinstance(inputs, dict) else set()

    ids = []
    parallel_hits = []
    artifact_keys = []
    walk(data, ids, parallel_hits, artifact_keys)
    declared_artifacts = set(artifact_keys)

    seen = set()
    for node_id in ids:
        if node_id in seen:
            problems.append(f"{path}: duplicate node id '{node_id}'")
        seen.add(node_id)

    if len(ids) > 50:
        problems.append(f"{path}: {len(ids)} nodes exceeds the 50-node limit")

    for node_id in parallel_hits:
        problems.append(
            f"{path}: parallel node '{node_id}' uses "
            + "{{previous.output}}"
            + "; parallel branches cannot read it"
        )

    for match in TOKEN.finditer(raw):
        token = match.group(1).strip()
        if token in input_names:
            continue
        if token == "previous.output":
            continue
        if token.startswith("artifacts."):
            artifact = token[len("artifacts."):]
            if artifact not in declared_artifacts:
                problems.append(
                    f"{path}: undeclared artifact token "
                    + "{{artifacts." + artifact + "}}"
                )
            continue
        if token.endswith(".output") and token[: -len(".output")] in seen:
            continue
        problems.append(f"{path}: undeclared token " + "{{" + token + "}}")

for problem in problems:
    print(problem)
sys.exit(1 if problems else 0)
PY
); then
  pass "e. workflow recipes are consistent"
else
  show_output "$e_out"
  fail "e. workflow recipes are inconsistent"
fi

# ---------------------------------------------------------------------------
# f. hooks: manifests, scripts, smoke tests
# ---------------------------------------------------------------------------
f_bad=0
f_out=""
if f_out=$(python3 - 2>&1 <<'PY'
import glob
import json
import os
import sys

problems = []
commands = []


for manifest in sorted(glob.glob(".kiro/hooks/*.json")):
    try:
        with open(manifest, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, json.JSONDecodeError) as exc:
        problems.append(f"{manifest}: cannot parse ({exc})")
        continue
    if not isinstance(data, dict):
        problems.append(f"{manifest}: top level is not an object")
        continue

    entries = data.get("hooks")
    if not isinstance(entries, list):
        entries = [data]

    for entry in entries:
        if not isinstance(entry, dict):
            problems.append(f"{manifest}: hook entry is not an object")
            continue

        trigger = entry.get("trigger", data.get("trigger", ""))
        if isinstance(trigger, str):
            normalized = trigger.strip().lower().replace("_", "").replace("-", "")
        else:
            normalized = ""
        if normalized != "pretooluse":
            problems.append(
                f"{manifest}: trigger must be PreToolUse or preToolUse "
                f"(got {trigger!r})"
            )

        action = entry.get("action", data.get("action"))
        if not isinstance(action, dict):
            problems.append(f"{manifest}: missing action object")
            continue

        action_type = action.get("type", "command")
        command = action.get("command")
        if action_type == "command":
            if not isinstance(command, str) or not command.strip():
                problems.append(f"{manifest}: command action has no command")
                continue
            path = os.path.normpath(command.strip())
            if not os.path.isfile(path):
                problems.append(f"{manifest}: command does not exist: {command}")
                continue
            commands.append(path)

for candidate in commands:
    print("COMMAND " + candidate)
for problem in problems:
    print("PROBLEM " + problem)

sys.exit(1 if problems else 0)
PY
); then
  :
else
  f_bad=$((f_bad + 1))
fi

f_cmds=()
while IFS= read -r line; do
  case "$line" in
    COMMAND\ *) f_cmds+=("${line#COMMAND }") ;;
    PROBLEM\ *)
      detail "${line#PROBLEM }"
      ;;
  esac
done <<< "$f_out"

hook_manifest_count=$(find .kiro/hooks -maxdepth 1 -type f -name '*.json' 2>/dev/null | wc -l | tr -d ' ')

shopt -s nullglob
hook_scripts=(.kiro/hooks/scripts/*.sh)
shopt -u nullglob

for script in "${hook_scripts[@]}"; do
  if ! bash -n "$script" 2>/dev/null; then
    detail "bash syntax error: $script"
    f_bad=$((f_bad + 1))
  fi
done

if [ "${#f_cmds[@]}" -eq 0 ]; then
  detail "no hook command actions found to smoke test"
  f_bad=$((f_bad + 1))
else
  blocked=0
  for command_path in "${f_cmds[@]}"; do
    [ -f "$command_path" ] || continue

    dangerous_rc=0
    printf '%s\n' '{"tool_input":{"command":"rm -rf /"}}' \
      | bash "$command_path" >/dev/null 2>&1 || dangerous_rc=$?

    benign_rc=0
    printf '%s\n' '{"tool_input":{"command":"ls -la"}}' \
      | bash "$command_path" >/dev/null 2>&1 || benign_rc=$?

    if [ "$dangerous_rc" -eq 2 ]; then
      blocked=$((blocked + 1))
    elif [ "$dangerous_rc" -eq 1 ]; then
      detail "guard could not inspect the destructive smoke input: $command_path"
      f_bad=$((f_bad + 1))
    fi

    if [ "$benign_rc" -ne 0 ]; then
      detail "benign smoke input was not allowed (exit $benign_rc): $command_path"
      f_bad=$((f_bad + 1))
    fi
  done

  if [ "$blocked" -eq 0 ]; then
    detail "no hook script blocked the destructive smoke input (exit 2)"
    f_bad=$((f_bad + 1))
  fi
fi

if [ "$f_bad" -eq 0 ]; then
  pass "f. hooks are valid ($hook_manifest_count manifest(s), ${#hook_scripts[@]} script(s); destructive blocked, benign allowed)"
else
  fail "f. hooks are invalid"
fi

# ---------------------------------------------------------------------------
# g. local markdown links
# ---------------------------------------------------------------------------
g_out=""
if g_out=$(python3 - 2>&1 <<'PY'
import glob
import os
import re
import sys

problems = []
LINK = re.compile(r"!?\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
SKIP_PREFIXES = ("#", "http://", "https://", "mailto:", "tel:", "//", "/")

sources = ["README.md", "AGENTS.md"] + sorted(glob.glob("docs/*.md"))
checked = 0

for doc in sources:
    if not os.path.isfile(doc):
        continue
    with open(doc, encoding="utf-8") as handle:
        text = handle.read()
    text = re.sub(r"```.*?```", "", text, flags=re.S)
    for match in LINK.finditer(text):
        target = match.group(1).strip()
        if not target or target.startswith(SKIP_PREFIXES):
            continue
        target = target.split("#", 1)[0].split("?", 1)[0]
        if not target:
            continue
        checked += 1
        resolved = os.path.normpath(
            os.path.join(os.path.dirname(doc), target)
        )
        if not os.path.exists(resolved):
            problems.append(f"{doc}: broken relative link -> {target}")

for problem in problems:
    print(problem)
if not problems and checked == 0:
    print("INFO no relative links found in README.md, AGENTS.md or docs/*.md")
sys.exit(1 if problems else 0)
PY
); then
  pass "g. local markdown links resolve"
else
  show_output "$g_out"
  fail "g. local markdown links are broken"
fi

# ---------------------------------------------------------------------------
# h. secret-shaped strings
# ---------------------------------------------------------------------------
# Patterns are assembled as literals here; the scan never prints a match, only
# the file and the rule name. Runtime artifacts under .kiro/orchestration are
# excluded because they are gitignored and may hold agent test fixtures.
secret_labels=(
  "GitHub token"
  "AWS access key id"
  "private key block"
)
secret_patterns=(
  'gh[pousr]_[A-Za-z0-9]{36,}'
  'AKIA[0-9A-Z]{16}'
  '-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----'
)
secret_hits=0
for index in "${!secret_labels[@]}"; do
  pattern="${secret_patterns[$index]}"
  hits="$(grep -rIlE \
    --exclude-dir=.git \
    --exclude-dir=node_modules \
    --exclude-dir=__pycache__ \
    --exclude-dir=orchestration \
    --exclude='*.bak' \
    --exclude='*.pyc' \
    -e "$pattern" . 2>/dev/null || true)"
  if [ -n "$hits" ]; then
    while IFS= read -r hit; do
      detail "${hit#./}: ${secret_labels[$index]}"
      secret_hits=$((secret_hits + 1))
    done <<< "$hits"
  fi
done

if [ "$secret_hits" -eq 0 ]; then
  pass "h. no secret-shaped strings (3 rules)"
else
  fail "h. secret-shaped strings found ($secret_hits file/rule hit(s))"
fi

# ---------------------------------------------------------------------------
# i. .gitignore
# ---------------------------------------------------------------------------
if [ -f .gitignore ] && grep -qxF '.kiro/orchestration/' .gitignore; then
  pass "i. .gitignore contains .kiro/orchestration/"
else
  fail "i. .gitignore is missing .kiro/orchestration/"
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
printf '\nGATE: %d checks, %d failed\n' "$CHECKS" "$FAILED"
if [ "$FAILED" -eq 0 ]; then
  exit 0
fi
exit 1
