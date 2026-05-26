#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GLOBAL_AGENTS=()
DO_LOCAL=false
LOCAL_PATH=""
SOURCE_AGENTS="$SCRIPT_DIR/AGENTS.md"

VALID_GLOBAL_AGENTS="claude codex"

usage() {
  cat >&2 <<EOF
Usage: $(basename "$0") [--global <agent>] [--local <project-path>] [--source <agents-md-path>]

  --global <agent>      Install agent globally (repeatable)
                        Valid: $VALID_GLOBAL_AGENTS
  --local <path>        Install into <path> (all agents)
  --source <file>       Override AGENTS.md source path
                        (default: AGENTS.md next to this script)

Examples:
  $(basename "$0") --global claude
  $(basename "$0") --global claude --global codex
  $(basename "$0") --global codex --local /path/to/project
EOF
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --global)
      [[ -z "${2:-}" ]] && { echo "Error: --global requires an agent name" >&2; usage; }
      GLOBAL_AGENTS+=("$2")
      shift 2
      ;;
    --local)
      [[ -z "${2:-}" ]] && { echo "Error: --local requires a path" >&2; usage; }
      DO_LOCAL=true
      LOCAL_PATH="$2"
      shift 2
      ;;
    --source)
      [[ -z "${2:-}" ]] && { echo "Error: --source requires a path" >&2; usage; }
      SOURCE_AGENTS="$2"
      shift 2
      ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

if [[ ${#GLOBAL_AGENTS[@]} -eq 0 ]] && ! $DO_LOCAL; then
  echo "Error: at least one of --global <agent> or --local <path> is required" >&2
  usage
fi

for agent in "${GLOBAL_AGENTS[@]}"; do
  case "$agent" in
    claude|codex) ;;
    *) echo "Error: unknown agent '$agent'. Valid: $VALID_GLOBAL_AGENTS" >&2; exit 1 ;;
  esac
done

# Resolve SOURCE_AGENTS to absolute path
SOURCE_AGENTS="$(cd "$(dirname "$SOURCE_AGENTS")" && pwd)/$(basename "$SOURCE_AGENTS")"
SOURCE_CLAUDE="$(dirname "$SOURCE_AGENTS")/CLAUDE.md"

[[ -f "$SOURCE_AGENTS" ]] || { echo "Error: not found: $SOURCE_AGENTS" >&2; exit 1; }
[[ -f "$SOURCE_CLAUDE" ]] || { echo "Error: not found: $SOURCE_CLAUDE" >&2; exit 1; }

# Create a symlink at $link pointing to $target.
# Backs up regular files; replaces existing symlinks silently; errors on directories.
make_symlink() {
  local target="$1" link="$2"
  if [[ -L "$link" ]]; then
    rm "$link"
  elif [[ -d "$link" ]]; then
    echo "  ERROR: $link is a directory — skipping" >&2
    return 1
  elif [[ -e "$link" ]]; then
    mv "$link" "${link}.bak"
    echo "  backed up: ${link}.bak"
  fi
  ln -s "$target" "$link"
  echo "  linked: $link"
}

# ── Global ────────────────────────────────────────────────────────────────────

for agent in "${GLOBAL_AGENTS[@]}"; do
  case "$agent" in
    claude)
      echo "==> Claude Code (global)"
      mkdir -p "$HOME/.claude"
      make_symlink "$SOURCE_AGENTS" "$HOME/.claude/AGENTS.md"
      make_symlink "$SOURCE_CLAUDE" "$HOME/.claude/CLAUDE.md"
      ;;
    codex)
      echo "==> Codex (global)"
      mkdir -p "$HOME/.codex"
      make_symlink "$SOURCE_AGENTS" "$HOME/.codex/AGENTS.md"
      ;;
  esac
done

# ── Local ─────────────────────────────────────────────────────────────────────

if $DO_LOCAL; then
  [[ -d "$LOCAL_PATH" ]] || { echo "Error: not a directory: $LOCAL_PATH" >&2; exit 1; }
  LOCAL_PATH="$(cd "$LOCAL_PATH" && pwd)"
  echo "==> Installing locally into $LOCAL_PATH"

  echo "--- Claude Code + Codex: AGENTS.md"
  make_symlink "$SOURCE_AGENTS" "$LOCAL_PATH/AGENTS.md"

  echo "--- Claude Code: CLAUDE.md"
  make_symlink "$SOURCE_CLAUDE" "$LOCAL_PATH/CLAUDE.md"

  echo "--- GitHub Copilot: .github/copilot-instructions.md"
  mkdir -p "$LOCAL_PATH/.github"
  make_symlink "$SOURCE_AGENTS" "$LOCAL_PATH/.github/copilot-instructions.md"

  echo "--- Cursor: .cursorrules"
  make_symlink "$SOURCE_AGENTS" "$LOCAL_PATH/.cursorrules"
fi

echo "Done."
