#!/usr/bin/env bash
# Tests for .pre-commit-hooks.yaml, through `pre-commit try-repo` on this tree.
set -euo pipefail

DOTPTR="$(cd "$(dirname "$0")/../../.." && pwd)"
if ! command -v pre-commit >/dev/null; then
  printf 'skip pre-commit tests: pre-commit is not installed\n'
  exit 0
fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export PRE_COMMIT_HOME="$TMP/cache"
failures=0

check() {
  if eval "$2"; then printf 'ok   %s\n' "$1"; else
    printf 'FAIL %s: %s\n' "$1" "$2"
    failures=$((failures + 1))
  fi
}

repo="$TMP/repo"
git init -q -b feat/x "$repo"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'chore: init'

try() { # <hook-id> <args...>
  local id="$1"
  shift
  (cd "$repo" && pre-commit try-repo "$DOTPTR" "$id" "$@" >"$TMP/out" 2>&1)
}

printf 'feat: add x\n' >"$TMP/good"
printf 'bad message\n' >"$TMP/bad"
check commit_msg_good "try conventional-commit-msg --hook-stage commit-msg --commit-msg-filename '$TMP/good'"
check commit_msg_bad "! try conventional-commit-msg --hook-stage commit-msg --commit-msg-filename '$TMP/bad'"

check branch_good "try conventional-branch --hook-stage pre-push"
git -C "$repo" checkout -q -b wip
check branch_bad "! try conventional-branch --hook-stage pre-push"

check just_lint_no_justfile "try just-lint --hook-stage pre-commit"

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
