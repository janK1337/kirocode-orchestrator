#!/usr/bin/env bash
# Install this repository's Kiro configuration into a target project.
#
# Copies .kiro/ as a whole. An existing .kiro/ is never replaced silently: the
# run stops unless --force is given, and --force renames the old tree to a
# timestamped backup before the copy. --dry-run prints the plan and writes
# nothing.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$REPO_DIR/.kiro"
TARGET=""
FORCE=0
DRY_RUN=0

usage() {
  cat <<'EOF'
usage: ./install.sh <target-project-dir> [--force] [--dry-run]

Copies this repository's .kiro/ into <target-project-dir>/.kiro/.

  --force    replace an existing .kiro/; it is backed up to
             .kiro.bak.<UTC timestamp> in the target project first
  --dry-run  print the planned operations and change nothing
EOF
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

for arg in "$@"; do
  case "$arg" in
    --force)
      FORCE=1
      ;;
    --dry-run)
      DRY_RUN=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      printf 'unknown option: %s\n\n' "$arg" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [ -n "$TARGET" ]; then
        printf 'unexpected extra argument: %s\n\n' "$arg" >&2
        usage >&2
        exit 2
      fi
      TARGET="$arg"
      ;;
  esac
done

if [ -z "$TARGET" ]; then
  usage >&2
  exit 2
fi

[ -d "$SRC" ] || die "source configuration not found: $SRC"
if [ -e "$TARGET" ] && [ ! -d "$TARGET" ]; then
  die "target exists and is not a directory: $TARGET"
fi

# Resolve the target without creating it, so --dry-run can name a directory
# that does not exist yet.
if [ -d "$TARGET" ]; then
  TARGET_ABS="$(cd "$TARGET" && pwd -P)"
else
  case "$TARGET" in
    /*) TARGET_ABS="${TARGET%/}" ;;
    *) TARGET_ABS="$(pwd -P)/${TARGET%/}" ;;
  esac
fi

if [ "$TARGET_ABS" = "$REPO_DIR" ]; then
  die "target is this repository; choose a different project directory"
fi
case "$TARGET_ABS/" in
  "$REPO_DIR/.kiro/"*)
    die "target must not be inside this repository's .kiro/: $TARGET_ABS"
    ;;
esac

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP="$TARGET_ABS/.kiro.bak.$STAMP"
suffix=2
while [ -e "$BACKUP" ]; do
  BACKUP="$TARGET_ABS/.kiro.bak.$STAMP-$suffix"
  suffix=$((suffix + 1))
done

HAS_KIRO=0
if [ -e "$TARGET_ABS/.kiro" ]; then
  HAS_KIRO=1
fi

if [ "$HAS_KIRO" -eq 1 ] && [ "$FORCE" -ne 1 ]; then
  printf 'ERROR: %s already exists.\n' "$TARGET_ABS/.kiro" >&2
  printf 'Refusing to overwrite. Re-run with --force to back it up to\n  %s\nand replace it.\n' "$BACKUP" >&2
  exit 1
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo "==> Dry run: no changes will be made"
  if [ -d "$TARGET_ABS" ]; then
    printf '  target exists:    %s\n' "$TARGET_ABS"
  else
    printf '  create directory: %s\n' "$TARGET_ABS"
  fi
  if [ "$HAS_KIRO" -eq 1 ]; then
    printf '  back up existing: %s -> %s\n' "$TARGET_ABS/.kiro" "$BACKUP"
  fi
  printf '  copy:             %s -> %s\n' "$SRC" "$TARGET_ABS/.kiro"
  file_count=0
  while IFS= read -r rel; do
    rel="${rel#./}"
    printf '    .kiro/%s\n' "$rel"
    file_count=$((file_count + 1))
  done < <(cd "$SRC" && find . -type f | sort)
  printf '  planned copies:   %d file(s)\n' "$file_count"
  printf '  mark executable:  %s/.kiro/hooks/scripts/*.sh when present\n' "$TARGET_ABS"
  exit 0
fi

echo "==> Installing $SRC -> $TARGET_ABS/.kiro"
mkdir -p "$TARGET_ABS"
if [ "$HAS_KIRO" -eq 1 ]; then
  mv "$TARGET_ABS/.kiro" "$BACKUP"
  printf '  backup: %s\n' "$BACKUP"
fi
cp -R "$SRC" "$TARGET_ABS/.kiro"

if [ -d "$TARGET_ABS/.kiro/hooks/scripts" ]; then
  shopt -s nullglob
  hook_scripts=("$TARGET_ABS/.kiro/hooks/scripts/"*.sh)
  shopt -u nullglob
  if [ "${#hook_scripts[@]}" -gt 0 ]; then
    chmod +x "${hook_scripts[@]}"
  fi
fi

file_count="$(find "$TARGET_ABS/.kiro" -type f | wc -l | tr -d ' ')"
printf 'Installed %s file(s) into %s\n' "$file_count" "$TARGET_ABS/.kiro"
printf '\nStart a session with the lead: kiro-cli chat --agent orchestrator (workflows: enable kiroAgent.workflows.enabled / /settings features)\n'
printf 'Permissions: Kiro reads rules from ~/.kiro/settings/permissions.yaml and ~/.kiro/workspace-roots/<hash>/permissions.yaml (outside this repo). Copy the rules from .kiro/settings/permissions.yaml into ~/.kiro/settings/permissions.yaml, or approve them once interactively.\n'
