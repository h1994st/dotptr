#!/usr/bin/env bash
# Tests for scripts/format.sh (PostToolUse) and scripts/lint.sh (Stop).
# Stub tools record their calls, so no real formatter runs.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FORMAT="$ROOT/scripts/format.sh"
LINT="$ROOT/scripts/lint.sh"
MARKER='<!-- dotptr:conventions -->'
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
failures=0
case_no=0

check() {
  if eval "$2"; then printf 'ok   %s\n' "$1"; else
    printf 'FAIL %s: %s\n' "$1" "$2"
    failures=$((failures + 1))
  fi
}

# Stub tools: each appends "<cwd>|<name> <args>" to $LOG.
make_stubs() {
  local dir="$1"
  shift
  mkdir -p "$dir"
  for tool in "$@"; do
    cat >"$dir/$tool" <<'STUB'
#!/usr/bin/env bash
printf '%s|%s %s\n' "$PWD" "$(basename "$0")" "$*" >>"$LOG"
if [[ "$(basename "$0")" == just ]]; then
  if [[ "${1:-}" == --summary ]]; then printf '%s\n' "${JUST_SUMMARY:-fmt lint test}"; exit 0; fi
  if [[ "${JUST_FAIL:-0}" == 1 ]]; then printf 'lint error: bad code\n'; exit 1; fi
fi
STUB
    chmod +x "$dir/$tool"
  done
}
make_stubs "$TMP/stubs" prettier cargo uv just
make_stubs "$TMP/stubs-no-prettier" cargo uv just

# Each case gets a fresh log, plugin data directory, and PATH.
reset() {
  case_no=$((case_no + 1))
  export LOG="$TMP/log-$case_no" CLAUDE_PLUGIN_DATA="$TMP/data-$case_no"
  export PATH="$TMP/stubs:/usr/bin:/bin"
  : >"$LOG"
  unset JUST_FAIL JUST_SUMMARY
}

new_repo() {
  local dir="$TMP/$1"
  mkdir -p "$dir"
  git -C "$dir" init -q
  if [[ "${2:-}" == opted ]]; then printf '# Repo\n\n%s\n\nrules\n' "$MARKER" >"$dir/AGENTS.md"; fi
  printf '%s' "$dir"
}

post_tool_use() { # <file> [session]
  jq -n --arg f "$1" --arg s "${2:-s1}" \
    '{session_id: $s, hook_event_name: "PostToolUse", tool_name: "Edit", tool_input: {file_path: $f}}' |
    "$FORMAT"
}

stop() { # [stop_hook_active] [session]
  jq -n --argjson a "${1:-false}" --arg s "${2:-s1}" \
    '{session_id: $s, hook_event_name: "Stop", stop_hook_active: $a}' |
    "$LINT" 2>"$TMP/stderr"
}

# skips_outside_repo
reset
mkdir -p "$TMP/plain"
printf 'x\n' >"$TMP/plain/a.md"
post_tool_use "$TMP/plain/a.md"
check skips_outside_repo_exit0 true
check skips_outside_repo_no_calls "[[ ! -s '$LOG' ]]"
check skips_outside_repo_no_state "[[ ! -e '$CLAUDE_PLUGIN_DATA/edited-s1' ]]"

# skips_without_marker
reset
r="$(new_repo plain-repo)"
printf 'x\n' >"$r/a.md"
post_tool_use "$r/a.md"
check skips_without_marker "[[ ! -s '$LOG' ]]"

# formats_markdown_with_prettier (path with a space)
reset
r="$(new_repo md opted)"
mkdir -p "$r/docs"
printf 'x\n' >"$r/docs/a b.md"
post_tool_use "$r/docs/a b.md"
check formats_markdown "grep -qxF '$r|prettier --write $r/docs/a b.md' '$LOG'"
check records_edit "grep -qxF '$r' '$CLAUDE_PLUGIN_DATA/edited-s1'"

# formats_rust_in_cargo_root
reset
r="$(new_repo rs opted)"
mkdir -p "$r/crate/src"
: >"$r/crate/Cargo.toml"
printf 'fn main() {}\n' >"$r/crate/src/lib.rs"
post_tool_use "$r/crate/src/lib.rs"
check formats_rust "grep -qxF '$r/crate|cargo fmt' '$LOG'"

# skips_rust_without_cargo_toml
reset
r="$(new_repo rs-loose opted)"
printf 'fn main() {}\n' >"$r/x.rs"
post_tool_use "$r/x.rs"
check skips_rust_without_cargo "[[ ! -s '$LOG' ]]"

# formats_python_with_ruff
reset
r="$(new_repo py opted)"
: >"$r/pyproject.toml"
: >"$r/uv.lock"
printf 'x = 1\n' >"$r/x.py"
post_tool_use "$r/x.py"
check formats_python_format "grep -qxF '$r|uv run --no-sync ruff format $r/x.py' '$LOG'"
check formats_python_check "grep -qxF '$r|uv run --no-sync ruff check --fix $r/x.py' '$LOG'"

# skips_python_without_uv_lock: uv must not create a lockfile or a venv.
reset
r="$(new_repo py-nolock opted)"
: >"$r/pyproject.toml"
printf 'x = 1\n' >"$r/x.py"
post_tool_use "$r/x.py"
check skips_python_without_uv_lock "[[ ! -s '$LOG' ]]"

# missing_tool_is_skipped
reset
export PATH="$TMP/stubs-no-prettier:/usr/bin:/bin"
r="$(new_repo missing opted)"
printf 'x\n' >"$r/a.md"
check missing_tool_exit0 "post_tool_use '$r/a.md'"
check missing_tool_no_calls "[[ ! -s '$LOG' ]]"

# lint_runs_just_lint_once
reset
r="$(new_repo lint opted)"
: >"$r/justfile"
printf 'x\n' >"$r/a.md"
post_tool_use "$r/a.md"
post_tool_use "$r/a.md"
: >"$LOG"
check lint_exit0 "stop"
check lint_ran_once "[[ \$(grep -cxF '$r|just lint' '$LOG') -eq 1 ]]"
check lint_clears_state "[[ ! -e '$CLAUDE_PLUGIN_DATA/edited-s1' ]]"

# lint_failure_blocks
reset
r="$(new_repo lint-fail opted)"
: >"$r/justfile"
printf 'x\n' >"$r/a.md"
post_tool_use "$r/a.md"
export JUST_FAIL=1
set +e
stop
code=$?
set -e
check lint_failure_exit2 "[[ $code -eq 2 ]]"
check lint_failure_stderr "grep -q 'lint error: bad code' '$TMP/stderr'"

# lint_skips_when_stop_hook_active
reset
r="$(new_repo lint-active opted)"
: >"$r/justfile"
printf 'x\n' >"$r/a.md"
post_tool_use "$r/a.md"
: >"$LOG"
check lint_active_exit0 "stop true"
check lint_active_no_run "[[ ! -s '$LOG' ]]"

# lint_skips_without_edits
reset
check lint_no_edits_exit0 "stop"
check lint_no_edits_no_run "[[ ! -s '$LOG' ]]"

# lint_skips_without_recipe
reset
r="$(new_repo lint-norecipe opted)"
: >"$r/justfile"
printf 'x\n' >"$r/a.md"
post_tool_use "$r/a.md"
export JUST_SUMMARY='fmt test'
check lint_norecipe_exit0 "stop"
check lint_norecipe_no_run "! grep -qxF '$r|just lint' '$LOG'"

# lint_skips_without_justfile
reset
r="$(new_repo lint-nojustfile opted)"
printf 'x\n' >"$r/a.md"
post_tool_use "$r/a.md"
check lint_nojustfile_exit0 "stop"
check lint_nojustfile_no_run "! grep -q '|just ' '$LOG'"

# sessions_are_separate
reset
r="$(new_repo sessions opted)"
: >"$r/justfile"
printf 'x\n' >"$r/a.md"
post_tool_use "$r/a.md" other
: >"$LOG"
stop false s1
check sessions_separate "! grep -qxF '$r|just lint' '$LOG'"

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
