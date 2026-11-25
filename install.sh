#!/usr/bin/env bash
# Install this repository's Kiro configuration into a target project.
#
# Universal installer. Two modes, auto-detected:
#   LOCAL  - run as a file from a checkout (or with --source); copies .kiro/
#            from that checkout.
#   REMOTE - piped into bash, e.g. `curl -fsSL <url> | bash -s -- <target>`;
#            downloads the repository tarball into a temporary directory,
#            copies .kiro/ from it and removes the temporary directory.
#
# Copies .kiro/ as a whole. An existing .kiro/ is never replaced silently: the
# run stops unless --force is given, and --force renames the old tree to a
# timestamped backup before the copy. --dry-run prints the plan and writes
# nothing.
#
# Tested on Linux. macOS is best-effort and untested.
set -euo pipefail

DEFAULT_REPO="janK1337/kirocode-orchestrator"
DEFAULT_REF="main"
MARKER=".kiro/agents/orchestrator.md"

TARGET=""
FORCE=0
DRY_RUN=0
REPO="$DEFAULT_REPO"
REF="$DEFAULT_REF"
SOURCE_ARG=""
SOURCE_ROOT=""
MODE=""
TMP_DIR=""

cleanup() {
  if [ -n "$TMP_DIR" ] && [ -d "$TMP_DIR" ]; then
    rm -rf "$TMP_DIR"
  fi
}
trap cleanup EXIT INT TERM

usage() {
  cat <<'EOF'
usage: ./install.sh <target-project-dir> [--force] [--dry-run]
                    [--repo <owner>/<name>] [--ref <branch-or-tag>]
                    [--source <path>]

Copies .kiro/ from this checkout (local mode) or from the repository tarball
(remote mode) into <target-project-dir>/.kiro/.

  --force          replace an existing .kiro/; it is backed up to
                   .kiro.bak.<UTC timestamp> in the target project first
  --dry-run        print the planned operations and change nothing
  --repo <r>       repository to download in remote mode
                   (default: janK1337/kirocode-orchestrator)
  --ref <ref>      branch or tag to download in remote mode (default: main)
  --source <path>  force local mode and copy from this checkout

Local mode is used when this script is a file that sits next to a .kiro/ with
agents/orchestrator.md, or when --source is given. Otherwise the repository is
downloaded; that requires a public repository and curl or wget plus tar.
EOF
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --force)
      FORCE=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --repo)
      [ "$#" -ge 2 ] || die "--repo requires a value"
      REPO="$2"
      shift 2
      ;;
    --repo=*)
      REPO="${1#*=}"
      shift
      ;;
    --ref)
      [ "$#" -ge 2 ] || die "--ref requires a value"
      REF="$2"
      shift 2
      ;;
    --ref=*)
      REF="${1#*=}"
      shift
      ;;
    --source)
      [ "$#" -ge 2 ] || die "--source requires a value"
      SOURCE_ARG="$2"
      shift 2
      ;;
    --source=*)
      SOURCE_ARG="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      printf 'unknown option: %s\n\n' "$1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [ -n "$TARGET" ]; then
        printf 'unexpected extra argument: %s\n\n' "$1" >&2
        usage >&2
        exit 2
      fi
      TARGET="$1"
      shift
      ;;
  esac
done

if [ -z "$TARGET" ]; then
  usage >&2
  exit 2
fi

case "$REPO" in
  */*/*|/*|*/|"")
    die "invalid --repo '$REPO'; expected <owner>/<name>"
    ;;
  */*)
    ;;
  *)
    die "invalid --repo '$REPO'; expected <owner>/<name>"
    ;;
esac
[ -n "$REF" ] || die "--ref must not be empty"

# A script piped into bash has $0 = bash (or -bash), so it cannot end with
# install.sh; that alone decides whether a local checkout is even possible.
SCRIPT_ARG="$0"
SCRIPT_DIR=""
case "$SCRIPT_ARG" in
  *install.sh)
    if [ -f "$SCRIPT_ARG" ]; then
      SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_ARG")" && pwd -P)"
    fi
    ;;
esac

if [ -n "$SOURCE_ARG" ]; then
  [ -d "$SOURCE_ARG" ] || die "source directory not found: $SOURCE_ARG"
  SOURCE_ROOT="$(cd "$SOURCE_ARG" && pwd -P)"
  MODE="local"
elif [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/$MARKER" ]; then
  SOURCE_ROOT="$SCRIPT_DIR"
  MODE="local"
else
  MODE="remote"
fi

if [ "$MODE" = "local" ]; then
  SRC="$SOURCE_ROOT/.kiro"
  [ -f "$SRC/agents/orchestrator.md" ] \
    || die "source is not a kirocode-orchestrator checkout (missing $MARKER): $SOURCE_ROOT"
else
  command -v tar >/dev/null 2>&1 || die "tar is required to extract the download"

  if command -v curl >/dev/null 2>&1; then
    fetch_url() { curl -fsSL "$1"; }
  elif command -v wget >/dev/null 2>&1; then
    fetch_url() { wget -qO- "$1"; }
  else
    die "remote mode needs curl or wget; install one, or use a local clone"
  fi

  TMP_DIR="$(mktemp -d)" || die "could not create a temporary directory"
  ARCHIVE="$TMP_DIR/source.tar.gz"
  EXTRACT_DIR="$TMP_DIR/extracted"
  mkdir -p "$EXTRACT_DIR"

  BASE_URL="https://codeload.github.com/$REPO/tar.gz"
  PRIMARY_URL="$BASE_URL/refs/heads/$REF"

  downloaded=0
  for url in "$PRIMARY_URL" "$BASE_URL/refs/tags/$REF" "$BASE_URL/$REF"; do
    if fetch_url "$url" > "$ARCHIVE" 2>/dev/null && [ -s "$ARCHIVE" ]; then
      downloaded=1
      break
    fi
  done

  if [ "$downloaded" -ne 1 ]; then
    printf 'ERROR: could not download %s\n' "$PRIMARY_URL" >&2
    cat >&2 <<EOF

The repository '$REPO' could not be downloaded at ref '$REF'. It is probably
private, which answers HTTP 404 to anyone without access, or the owner, name
or ref is wrong.

While it stays private, install from a local clone instead:
  git clone https://github.com/$REPO.git
  cd ${REPO##*/}
  ./install.sh <target-project>

Or wait until the repository is public and re-run this command.
No files were written to the target.
EOF
    exit 1
  fi

  tar -xzf "$ARCHIVE" -C "$EXTRACT_DIR" \
    || die "downloaded archive could not be extracted: $PRIMARY_URL"

  orchestrator_md="$(find "$EXTRACT_DIR" -type f -path "*/$MARKER" | sed -n '1p')"
  if [ -z "$orchestrator_md" ]; then
    printf 'ERROR: the downloaded archive does not contain %s\n' "$MARKER" >&2
    printf 'Check --repo and --ref; no files were written to the target.\n' >&2
    exit 1
  fi
  SOURCE_ROOT="${orchestrator_md%/$MARKER}"
  SRC="$SOURCE_ROOT/.kiro"

  printf 'Downloaded %s@%s (remote mode)\n' "$REPO" "$REF"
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

if [ "$TARGET_ABS" = "$SOURCE_ROOT" ]; then
  die "target is the source repository; choose a different project directory"
fi
case "$TARGET_ABS/" in
  "$SOURCE_ROOT/.kiro/"*)
    die "target must not be inside the source repository's .kiro/: $TARGET_ABS"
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
  printf '  source (%s):       %s\n' "$MODE" "$SRC"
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

if [ "$MODE" = "remote" ]; then
  cleanup
  TMP_DIR=""
fi

printf '\nStart a session with the lead: kiro-cli chat --agent orchestrator (workflows: enable kiroAgent.workflows.enabled / /settings features)\n'
printf 'Permissions: Kiro reads rules from ~/.kiro/settings/permissions.yaml and ~/.kiro/workspace-roots/<hash>/permissions.yaml (outside this repo). Copy the rules from .kiro/settings/permissions.yaml into ~/.kiro/settings/permissions.yaml, or approve them once interactively.\n'
