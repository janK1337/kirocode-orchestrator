#!/usr/bin/env bash
# PreToolUse guard: refuse a tool call whose payload contains credential-shaped
# text. It covers writes (a secret must not reach a file) and shell commands (a
# secret must not reach shell history, a log, or another process's view of the
# command line).
#
# Kiro pipes the tool-call event as JSON to stdin:
#   exit 0  -> allow the call
#   exit 2  -> block it, with a reason on stderr
#   exit 1  -> the guard could not run; non-blocking
#
# The matched value is never printed, truncated into the reason, or written to
# disk. Only the rule name and a short prefix are reported.

set -euo pipefail

if ! command -v python3 >/dev/null 2>&1; then
  echo "check-secrets: python3 is not installed; payload not scanned" >&2
  exit 1
fi

event_file=$(mktemp "${TMPDIR:-/tmp}/kiro-check-secrets.XXXXXX")
trap 'rm -f "$event_file"' EXIT
cat > "$event_file"

status=0
python3 - "$event_file" <<'PY' || status=$?
import json
import re
import sys

# No placeholder allowlist. An exemption keyed on words near a value is how a
# real credential gets waved through. A documented sample should instead be
# written so it cannot match: "ghp_REDACTED" is too short for the token rule, and
# a private key sample should omit the header or use an obviously fake marker.
RULES = (
    ("private key block", re.compile(r"-----BEGIN [A-Z0-9 ]{0,40}PRIVATE KEY-----")),
    ("GitHub token", re.compile(r"\bgh[pousr]_[A-Za-z0-9]{36,}")),
    ("AWS access key id", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    (
        "credential assignment",
        re.compile(
            r"(?i)\b(?:api[_-]?key|secret[_-]?key|access[_-]?token|auth[_-]?token"
            r"|client[_-]?secret|token|password)\b\s*[:=]\s*[\"']?([A-Za-z0-9_\-./+=]{20,})"
        ),
    ),
)


def flatten(node, out):
    """Emit key=value lines, so a JSON-escaped key still sits next to its value."""
    if isinstance(node, dict):
        for key, value in node.items():
            if isinstance(value, str):
                out.append(f"{key}={value}")
            else:
                flatten(value, out)
    elif isinstance(node, list):
        for item in node:
            flatten(item, out)


def read_payload(path):
    with open(path, "rb") as handle:
        raw = handle.read().decode("utf-8", errors="replace")
    lines = [raw]
    try:
        event = json.loads(raw)
    except json.JSONDecodeError:
        return "\n".join(lines)
    flatten(event, lines)
    return "\n".join(lines)


def hint(value):
    if value.startswith("-----BEGIN"):
        return "pem header"
    return value[:4] + "..." if len(value) > 8 else "..."


try:
    text = read_payload(sys.argv[1])
except OSError:
    print("check-secrets: could not read the tool event; payload not scanned", file=sys.stderr)
    sys.exit(1)

findings = []
for label, pattern in RULES:
    match = pattern.search(text)
    if match:
        value = match.group(1) if match.re.groups else match.group(0)
        findings.append(f'{label} (hint "{hint(value)}")')

if findings:
    print(
        "BLOCKED: potential secret in the tool payload - "
        + ", ".join(findings[:3])
        + ". Remove it and read the value from an environment variable or a secret manager.",
        file=sys.stderr,
    )
    sys.exit(2)

sys.exit(0)
PY
exit "$status"
