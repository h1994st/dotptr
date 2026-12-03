#!/usr/bin/env bash
# Tests for skills/repo-init/scripts/sync-conventions.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/skills/repo-init/scripts/sync-conventions.sh"
RULES="$ROOT/skills/repo-init/rules.md"
START='<!-- dotptr:conventions -->'
END='<!-- /dotptr:conventions -->'
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failures=0

check() {
  if eval "$2"; then printf 'ok   %s\n' "$1"; else
    printf 'FAIL %s: %s\n' "$1" "$2"
    failures=$((failures + 1))
  fi
}

new_repo() {
  local dir="$TMP/$1"
  mkdir -p "$dir"
  git -C "$dir" init -q
  printf '%s' "$dir"
}

sync() { "$SCRIPT" "$1" >"$TMP/out"; }

first_rule_line="$(head -n 1 "$RULES")"

# creates_agents_and_claude
r="$(new_repo create)"
sync "$r"
check creates_agents_start "grep -qxF '$START' '$r/AGENTS.md'"
check creates_agents_end "grep -qxF '$END' '$r/AGENTS.md'"
check creates_agents_rules "grep -qxF '$first_rule_line' '$r/AGENTS.md'"
check creates_claude "[[ \"\$(cat '$r/CLAUDE.md')\" == '@AGENTS.md' ]] && [[ \$(wc -c <'$r/CLAUDE.md') -eq 11 ]]"

# defaults_to_git_root_of_cwd
r="$(new_repo cwd)"
mkdir -p "$r/sub"
(cd "$r/sub" && "$SCRIPT" >/dev/null)
check defaults_to_git_root "[[ -f '$r/AGENTS.md' && ! -f '$r/sub/AGENTS.md' ]]"

# appends_and_keeps_user_text
r="$(new_repo append)"
printf '# Notes\n\nkeep me\n' >"$r/AGENTS.md"
sync "$r"
check appends_keeps_prefix "[[ \"\$(head -c 17 '$r/AGENTS.md')\" == \"\$(printf '# Notes\n\nkeep me')\" ]]"
check appends_block_last "[[ \"\$(tail -n 1 '$r/AGENTS.md')\" == '$END' ]]"

# replaces_only_block
r="$(new_repo replace)"
printf '# Top\n\n%s\nold rules\n%s\n\n## After\n\ntail text\n' "$START" "$END" >"$r/AGENTS.md"
sync "$r"
check replaces_old_gone "! grep -q 'old rules' '$r/AGENTS.md'"
check replaces_keeps_top "[[ \"\$(head -n 1 '$r/AGENTS.md')\" == '# Top' ]]"
check replaces_keeps_after "[[ \"\$(tail -n 3 '$r/AGENTS.md')\" == \"\$(printf '## After\n\ntail text')\" ]]"
check replaces_has_rules "grep -qxF '$first_rule_line' '$r/AGENTS.md'"

# idempotent
r="$(new_repo idem)"
sync "$r"
cp "$r/AGENTS.md" "$TMP/a1"
cp "$r/CLAUDE.md" "$TMP/c1"
sync "$r"
check idempotent_output "[[ \"\$(cat '$TMP/out')\" == \"\$(printf 'unchanged AGENTS.md\nunchanged CLAUDE.md')\" ]]"
check idempotent_agents "cmp -s '$TMP/a1' '$r/AGENTS.md'"
check idempotent_claude "cmp -s '$TMP/c1' '$r/CLAUDE.md'"

# adds_import_to_existing_claude
r="$(new_repo import)"
printf '# Project\n' >"$r/CLAUDE.md"
sync "$r"
check import_added "grep -qxF '@AGENTS.md' '$r/CLAUDE.md'"
check import_keeps_first_line "[[ \"\$(head -n 1 '$r/CLAUDE.md')\" == '# Project' ]]"

# keeps_existing_import
r="$(new_repo keep)"
printf '# Project\n\n@AGENTS.md\n' >"$r/CLAUDE.md"
cp "$r/CLAUDE.md" "$TMP/c2"
sync "$r"
check keeps_import "cmp -s '$TMP/c2' '$r/CLAUDE.md'"

# stable_under_prettier: prettier must not change the block.
if command -v prettier >/dev/null; then
  r="$(new_repo prettier)"
  printf '# Notes\n' >"$r/AGENTS.md"
  sync "$r"
  cp "$r/AGENTS.md" "$TMP/p1"
  prettier --write "$r/AGENTS.md" >/dev/null
  check stable_under_prettier "cmp -s '$TMP/p1' '$r/AGENTS.md'"
fi

# claude_symlink_to_agents (review finding 5)
r="$(new_repo link-claude)"
printf '# Notes\n' >"$r/AGENTS.md"
ln -s AGENTS.md "$r/CLAUDE.md"
sync "$r"
check link_claude_still_symlink "[[ -L '$r/CLAUDE.md' ]]"
check link_claude_no_import "! grep -qxF '@AGENTS.md' '$r/AGENTS.md'"
check link_claude_one_block "[[ \$(grep -cxF '$START' '$r/AGENTS.md') -eq 1 ]]"

# agents_symlink_to_claude
r="$(new_repo link-agents)"
printf '# Notes\n' >"$r/CLAUDE.md"
ln -s CLAUDE.md "$r/AGENTS.md"
sync "$r"
check link_agents_still_symlink "[[ -L '$r/AGENTS.md' ]]"
check link_agents_block_in_target "grep -qxF '$START' '$r/CLAUDE.md'"
check link_agents_no_self_import "! grep -qxF '@AGENTS.md' '$r/CLAUDE.md'"

# fails_outside_git_repo
mkdir -p "$TMP/nogit"
check fails_outside_repo "! (cd '$TMP/nogit' && GIT_CEILING_DIRECTORIES='$TMP' '$SCRIPT' >/dev/null 2>&1)"

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
