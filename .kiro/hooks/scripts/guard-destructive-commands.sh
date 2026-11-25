#!/usr/bin/env bash
# PreToolUse guard: refuse destructive shell commands before the shell runs.
#
# Kiro pipes the tool-call event as JSON to stdin:
#   exit 0  -> allow the call
#   exit 2  -> block it, with a one-line reason on stderr for the model
#   exit 1  -> the guard could not run; non-blocking, but visible in the logs
#
# The command string is never printed. It can carry paths, hostnames, or
# credentials, and the reason only needs to name the rule that matched.
#
# The rules mirror the shell deny list in .kiro/settings/permissions.yaml. They
# are a second layer with different failure modes: this hook sees the raw string
# before the shell parses it, so it also catches commands the glob engine splits
# or quotes past. It is a heuristic, not a sandbox, and it deliberately errs
# toward blocking: a string that only quotes a destructive command
# (echo 'rm -rf /') is refused as well.

set -euo pipefail

if ! command -v python3 >/dev/null 2>&1; then
  echo "guard-destructive-commands: python3 is not installed; command not inspected" >&2
  exit 1
fi

event_file=$(mktemp "${TMPDIR:-/tmp}/kiro-guard-destructive.XXXXXX")
trap 'rm -f "$event_file"' EXIT
cat > "$event_file"

status=0
python3 - "$event_file" <<'PY' || status=$?
import json
import re
import sys

# label, pattern. Each label is the deny-list entry it mirrors, so the reason the
# model receives can be traced back to .kiro/settings/permissions.yaml.
RULES = (
    ("git push *--force*", re.compile(r"\bgit\s+push\b[^;&|\n]*--force\b", re.I)),
    ("git push * -f*", re.compile(r"\bgit\s+push\b[^;&|\n]*\s-f[A-Za-z]*(?=\s|$)", re.I)),
    ("git reset *--hard*", re.compile(r"\bgit\s+reset\b[^;&|\n]*--hard\b", re.I)),
    ("git clean *-f*", re.compile(r"\bgit\s+clean\b[^;&|\n]*\s-[A-Za-z]*f", re.I)),
    ("git checkout * --force*", re.compile(r"\bgit\s+checkout\b[^;&|\n]*--force\b", re.I)),
    # The flag stays case-sensitive: `git branch -d` is a safe delete, `-D` is not.
    ("git branch -D *", re.compile(r"(?i:\bgit\s+branch\b)[^;&|\n]*\s-D(?=\s|$)")),
    ("sudo rm *", re.compile(r"\bsudo\s+rm\b", re.I)),
    ("rm -r* *", re.compile(r"\brm\b[^;&|\n]*\s-[A-Za-z]*[rR][A-Za-z]*(?=\s|$)")),
    ("docker system prune*", re.compile(r"\bdocker\s+system\s+prune\b", re.I)),
    ("terraform destroy*", re.compile(r"\bterraform\s+destroy\b", re.I)),
    ("kubectl delete *", re.compile(r"\bkubectl\s+delete\b", re.I)),
    ("mkfs*", re.compile(r"\bmkfs", re.I)),
)


def read_command(path):
    """Return the command string, or None when the event cannot be parsed."""
    try:
        with open(path, "rb") as handle:
            raw = handle.read().decode("utf-8", errors="replace")
    except OSError:
        return None

    if not raw.strip():
        return ""
    try:
        event = json.loads(raw)
    except json.JSONDecodeError:
        return None
    if not isinstance(event, dict):
        return ""

    # Both layouts occur across Kiro versions: {"tool_input": {"command": ...}}
    # and a flat {"command": ...}.
    payload = event.get("tool_input")
    if not isinstance(payload, dict):
        payload = event
    command = payload.get("command")
    return command if isinstance(command, str) else ""


command = read_command(sys.argv[1])
if command is None:
    print(
        "guard-destructive-commands: could not parse the tool event; command not inspected",
        file=sys.stderr,
    )
    sys.exit(1)

for label, pattern in RULES:
    if pattern.search(command):
        print(
            f'BLOCKED: command matches the "{label}" deny pattern in '
            ".kiro/settings/permissions.yaml. If it is genuinely intended, "
            "ask the user to run it manually.",
            file=sys.stderr,
        )
        sys.exit(2)

sys.exit(0)
PY
exit "$status"
