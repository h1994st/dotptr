#!/usr/bin/env bash
# Tests for skills/repo-init/scripts/setup-pre-commit.sh.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/skills/repo-init/scripts/setup-pre-commit.sh"
PRETTIER="$(command -v prettier || true)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
failures=0
REV=0123456789abcdef0123456789abcdef01234567

check() {
  if eval "$2"; then printf 'ok   %s\n' "$1"; else
    printf 'FAIL %s: %s\n' "$1" "$2"
    failures=$((failures + 1))
  fi
}

mkdir -p "$TMP/bin" "$TMP/nobin"
cat >"$TMP/bin/pre-commit" <<'STUB'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >>"$LOG"
STUB
chmod +x "$TMP/bin/pre-commit"
export DOTPTR_REV="$REV" LOG="$TMP/log"

new_repo() {
  local dir="$TMP/$1"
  mkdir -p "$dir"
  git -C "$dir" init -q
  printf '%s' "$dir"
}
run() { PATH="$1:/usr/bin:/bin" "$SCRIPT" "$2" >"$TMP/out" 2>&1; }

# writes_config
r="$(new_repo write)"
: >"$LOG"
run "$TMP/bin" "$r"
cfg="$r/.pre-commit-config.yaml"
check writes_repo "grep -qF 'repo: https://github.com/h1994st/dotptr' '$cfg'"
check writes_rev "grep -qF 'rev: $REV' '$cfg'"
check writes_hooks "[[ \$(grep -cE 'id: (conventional-commit-msg|conventional-branch|just-lint)\$' '$cfg') -eq 3 ]]"
check writes_install_types "grep -qF 'default_install_hook_types: [pre-commit, commit-msg, pre-push]' '$cfg'"
check runs_install "grep -qxF '$r|install' '$LOG'"
check reports_updated "grep -qxF 'updated .pre-commit-config.yaml' '$TMP/out'"

# stable_under_prettier
if [[ -n "$PRETTIER" ]]; then
  cp "$cfg" "$TMP/before"
  "$PRETTIER" --write "$cfg" >/dev/null
  check stable_under_prettier "cmp -s '$TMP/before' '$cfg'"
fi

# existing_with_dotptr_unchanged
r="$(new_repo with)"
printf 'repos:\n  - repo: https://github.com/h1994st/dotptr\n    rev: abc\n    hooks:\n      - id: just-lint\n' >"$r/.pre-commit-config.yaml"
cp "$r/.pre-commit-config.yaml" "$TMP/with.bak"
run "$TMP/bin" "$r"
check with_dotptr_unchanged "cmp -s '$TMP/with.bak' '$r/.pre-commit-config.yaml'"
check with_dotptr_reports "grep -qxF 'unchanged .pre-commit-config.yaml' '$TMP/out'"

# existing_without_dotptr_unchanged
r="$(new_repo without)"
printf 'repos:\n  - repo: https://github.com/astral-sh/ruff-pre-commit\n    rev: v0.9.0\n    hooks:\n      - id: ruff\n' >"$r/.pre-commit-config.yaml"
cp "$r/.pre-commit-config.yaml" "$TMP/without.bak"
run "$TMP/bin" "$r"
check without_dotptr_unchanged "cmp -s '$TMP/without.bak' '$r/.pre-commit-config.yaml'"
check without_dotptr_snippet "grep -qF 'repo: https://github.com/h1994st/dotptr' '$TMP/out'"

# no_pre_commit_installed
r="$(new_repo nopc)"
check no_pre_commit_exit0 "run '$TMP/nobin' '$r'"
check no_pre_commit_config "[[ -f '$r/.pre-commit-config.yaml' ]]"
check no_pre_commit_hint "grep -qF 'brew install pre-commit' '$TMP/out'"

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
