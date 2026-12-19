#!/usr/bin/env bash
# Write the conventions block into AGENTS.md and make CLAUDE.md import it.
#
# Usage: sync-conventions.sh [REPO_DIR]
#   REPO_DIR defaults to the Git root of the current directory.
#
# AGENTS.md holds all project instructions. The script moves the text of
# CLAUDE.md (all lines but "@AGENTS.md") into AGENTS.md, before the block, and
# then CLAUDE.md contains only "@AGENTS.md". When AGENTS.md already contains
# that text, the script does not copy it again. A symlink between the two files
# becomes two files. A symlink from AGENTS.md to another file stays, and the
# script writes through it.
#
# Prints "moved CLAUDE.md text to AGENTS.md" when it moves text, then
# "updated <file>" or "unchanged <file>" for AGENTS.md and CLAUDE.md.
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

# trim: remove the conventions block and the blank lines at the start and the
# end.
trim() {
  awk -v start="$START" -v end="$END" '
    $0 == start { skip = 1; next }
    skip { if ($0 == end) skip = 0; next }
    NF { found = 1 }
    found { buf[++n] = $0; if (NF) last = n }
    END { for (i = 1; i <= last; i++) print buf[i] }
  '
}

agents="$root/AGENTS.md"
claude="$root/CLAUDE.md"
same=false
if [[ -e "$agents" && -e "$claude" && "$agents" -ef "$claude" ]]; then same=true; fi

# The text of CLAUDE.md to move into AGENTS.md.
: >"$tmp/moved"
if ! $same && [[ -f "$claude" ]]; then
  { grep -vxF "$IMPORT" "$claude" || true; } | trim >"$tmp/moved"
fi
if [[ -s "$tmp/moved" && -f "$agents" ]] &&
  [[ "$(cat "$agents")" == *"$(cat "$tmp/moved")"* ]]; then
  : >"$tmp/moved"
fi
# The moved text and the block, with a blank line between them.
if [[ -s "$tmp/moved" ]]; then
  { cat "$tmp/moved" && printf '\n' && cat "$tmp/block"; } >"$tmp/insert"
else
  cp "$tmp/block" "$tmp/insert"
fi

if [[ -f "$agents" ]] && grep -qxF "$START" "$agents"; then
  grep -qxF "$END" "$agents" || die "AGENTS.md has '$START' but no '$END'."
  awk -v start="$START" -v end="$END" -v insert="$tmp/insert" '
    $0 == start { while ((getline line < insert) > 0) print line; skip = 1; next }
    skip && $0 == end { skip = 0; next }
    !skip { print }
  ' "$agents" >"$tmp/agents"
elif [[ -s "$agents" ]]; then
  cp "$agents" "$tmp/agents"
  ensure_newline "$tmp/agents"
  printf '\n' >>"$tmp/agents"
  cat "$tmp/insert" >>"$tmp/agents"
else
  cp "$tmp/insert" "$tmp/agents"
fi
printf '%s\n' "$IMPORT" >"$tmp/claude"

# Split a symlink between the two files: AGENTS.md keeps the text.
if $same; then
  if [[ -L "$agents" && ! -L "$claude" ]]; then rm "$agents"; else rm "$claude"; fi
fi
if [[ -s "$tmp/moved" ]]; then printf 'moved CLAUDE.md text to AGENTS.md\n'; fi
install_file "$tmp/agents" "$agents"
install_file "$tmp/claude" "$claude"
