#!/usr/bin/env bash
# PostToolUse hook: format the edited file, and record the edit for lint.sh.
# Acts only in a Git repository that has the conventions block in AGENTS.md.
# A missing tool or a formatter error never fails the hook.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR source=lib.sh
source "$(dirname "$0")/lib.sh"

input="$(cat)"
file="$(jq -r '.tool_input.file_path // empty' <<<"$input")"
session="$(jq -r '.session_id // "default"' <<<"$input")"
[[ -n "$file" && -f "$file" ]] || exit 0

dir="$(cd "$(dirname "$file")" && pwd -P)" || exit 0
file="$dir/$(basename "$file")"
root="$(repo_root "$dir")" || exit 0
opted_in "$root" || exit 0

state="$(state_file "$session")"
mkdir -p "$(dirname "$state")"
grep -qxF "$root" "$state" 2>/dev/null || printf '%s\n' "$root" >>"$state"

# run <dir> <tool> <args...>: run tool in dir when it is installed.
run() {
  local cwd="$1"
  shift
  command -v "$1" >/dev/null || return 0
  (cd "$cwd" && "$@") >/dev/null 2>&1 || true
}

case "$file" in
  *.rs)
    if crate="$(find_up Cargo.toml "$dir" "$root")"; then run "$crate" cargo fmt; fi
    ;;
  *.py)
    # Only in a uv project: without uv.lock, uv would create one.
    if project="$(find_up pyproject.toml "$dir" "$root")" && [[ -f "$project/uv.lock" ]]; then
      run "$project" uv run --no-sync ruff format "$file"
      run "$project" uv run --no-sync ruff check --fix "$file"
    fi
    ;;
  *.json | *.yaml | *.yml | *.md)
    run "$root" prettier --write "$file"
    ;;
esac
exit 0
