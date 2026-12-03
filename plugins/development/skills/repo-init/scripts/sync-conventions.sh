#!/usr/bin/env bash
# Write the conventions block into AGENTS.md and import AGENTS.md from CLAUDE.md.
#
# Usage: sync-conventions.sh [REPO_DIR]
#   REPO_DIR defaults to the Git root of the current directory.
#
# Prints "updated <file>" or "unchanged <file>" for AGENTS.md and CLAUDE.md.
set -euo pipefail

START='<!-- dotptr:conventions -->'
END='<!-- /dotptr:conventions -->'
IMPORT='@AGENTS.md'
RULES="$(cd "$(dirname "$0")/.." && pwd)/rules.md"

die() {
  printf '%s\n' "$1" >&2
  exit 1
}

[[ -f "$RULES" ]] || die "Cannot find $RULES."
if [[ $# -ge 1 ]]; then
  root="$1"
else
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "The current directory is not in a Git repository."
fi
[[ -d "$root" ]] || die "The directory '$root' does not exist."

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
# Blank lines around the rules keep the block stable under prettier.
{
  printf '%s\n\n' "$START"
  cat "$RULES"
  printf '\n%s\n' "$END"
} >"$tmp/block"

# Ensure that a non-empty file ends with a newline.
ensure_newline() {
  if [[ -s "$1" && "$(tail -c 1 "$1")" != "" ]]; then printf '\n' >>"$1"; fi
}

# install_file <new> <target>: write new into target when it differs, and
# report. It writes through a symlink and keeps the file mode.
install_file() {
  local name
  name="$(basename "$2")"
  if [[ -f "$2" ]] && cmp -s "$1" "$2"; then
    printf 'unchanged %s\n' "$name"
  else
    cat "$1" >"$2"
    printf 'updated %s\n' "$name"
  fi
}

agents="$root/AGENTS.md"
if [[ -f "$agents" ]] && grep -qxF "$START" "$agents"; then
  grep -qxF "$END" "$agents" || die "AGENTS.md has '$START' but no '$END'."
  awk -v start="$START" -v end="$END" -v block="$tmp/block" '
    $0 == start { while ((getline line < block) > 0) print line; skip = 1; next }
    skip && $0 == end { skip = 0; next }
    !skip { print }
  ' "$agents" >"$tmp/agents"
elif [[ -s "$agents" ]]; then
  cp "$agents" "$tmp/agents"
  ensure_newline "$tmp/agents"
  printf '\n' >>"$tmp/agents"
  cat "$tmp/block" >>"$tmp/agents"
else
  cp "$tmp/block" "$tmp/agents"
fi
install_file "$tmp/agents" "$agents"

claude="$root/CLAUDE.md"
if [[ "$claude" -ef "$agents" ]]; then
  # One file is a symlink to the other, so CLAUDE.md already has the rules.
  cp "$claude" "$tmp/claude"
elif [[ -f "$claude" ]] && grep -qxF "$IMPORT" "$claude"; then
  cp "$claude" "$tmp/claude"
elif [[ -s "$claude" ]]; then
  cp "$claude" "$tmp/claude"
  ensure_newline "$tmp/claude"
  printf '\n%s\n' "$IMPORT" >>"$tmp/claude"
else
  printf '%s\n' "$IMPORT" >"$tmp/claude"
fi
install_file "$tmp/claude" "$claude"
