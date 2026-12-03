#!/usr/bin/env bash
# Tests for scripts/just-lint.sh (the just-lint pre-commit hook).
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/scripts/just-lint.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failures=0

check() {
  if eval "$2"; then printf 'ok   %s\n' "$1"; else
    printf 'FAIL %s: %s\n' "$1" "$2"
    failures=$((failures + 1))
  fi
}

mkdir -p "$TMP/bin"
cat >"$TMP/bin/just" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$LOG"
if [[ "${1:-}" == --summary ]]; then printf '%s\n' "${JUST_SUMMARY:-fmt lint test}"; exit 0; fi
[[ "${JUST_FAIL:-0}" == 1 ]] && exit 1
exit 0
STUB
chmod +x "$TMP/bin/just"
export PATH="$TMP/bin:$PATH" LOG="$TMP/log"

run_in() { (cd "$1" && "$SCRIPT"); }

mkdir -p "$TMP/none" "$TMP/norecipe" "$TMP/ok" "$TMP/fail"
: >"$LOG"
check no_justfile_passes "run_in '$TMP/none'"
check no_justfile_no_run "[[ ! -s '$LOG' ]]"

: >"$TMP/norecipe/justfile"
: >"$LOG"
check no_recipe_passes "JUST_SUMMARY='fmt test' run_in '$TMP/norecipe'"
check no_recipe_no_lint "! grep -qx lint '$LOG'"

: >"$TMP/ok/justfile"
: >"$LOG"
check lint_ok_passes "run_in '$TMP/ok'"
check lint_ok_ran "grep -qx lint '$LOG'"

: >"$TMP/fail/justfile"
check lint_fail_fails "! JUST_FAIL=1 run_in '$TMP/fail'"

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
