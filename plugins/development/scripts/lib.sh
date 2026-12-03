#!/usr/bin/env bash
# Shared functions for the development plugin hooks.

DOTPTR_MARKER='<!-- dotptr:conventions -->'

# repo_root <dir>: print the Git root of dir, or return 1.
repo_root() {
  git -C "$1" rev-parse --show-toplevel 2>/dev/null
}

# opted_in <root>: return 0 when <root>/AGENTS.md has the conventions block.
opted_in() {
  [[ -f "$1/AGENTS.md" ]] && grep -qxF "$DOTPTR_MARKER" "$1/AGENTS.md"
}

# find_up <name> <start-dir> <stop-dir>: print the first directory from
# start-dir up to stop-dir that contains name, or return 1.
find_up() {
  local name="$1" dir="$2"
  while :; do
    if [[ -e "$dir/$name" ]]; then
      printf '%s' "$dir"
      return 0
    fi
    [[ "$dir" == "$3" || "$dir" == / ]] && return 1
    dir="$(dirname "$dir")"
  done
}

# state_file <session-id>: print the file that lists the repositories that
# the session edited.
state_file() {
  printf '%s/edited-%s' "${CLAUDE_PLUGIN_DATA:-${TMPDIR:-/tmp}/dotptr-development}" "$1"
}
