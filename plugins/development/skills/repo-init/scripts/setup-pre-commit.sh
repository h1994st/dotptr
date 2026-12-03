#!/usr/bin/env bash
# Add the dotptr pre-commit hooks to a repository and install them.
#
# Usage: setup-pre-commit.sh [REPO_DIR]
#   REPO_DIR defaults to the Git root of the current directory.
#
# - No .pre-commit-config.yaml: write one with the dotptr hooks, pinned to the
#   current dotptr commit, then run `pre-commit install`.
# - A config without dotptr: change nothing, and print the entry to add.
# - A config with dotptr: change nothing, and run `pre-commit install`.
#
# DOTPTR_REV overrides the pinned commit (for tests and offline use).
set -euo pipefail

DOTPTR_URL='https://github.com/h1994st/dotptr'
CONFIG='.pre-commit-config.yaml'

die() {
  printf '%s\n' "$1" >&2
  exit 1
}

if [[ $# -ge 1 ]]; then
  root="$1"
else
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "The current directory is not in a Git repository."
fi
[[ -d "$root" ]] || die "The directory '$root' does not exist."

rev="${DOTPTR_REV:-}"
if [[ -z "$rev" ]]; then
  rev="$(git ls-remote "$DOTPTR_URL" HEAD | cut -f1)" || true
  [[ -n "$rev" ]] || die "Cannot read the current commit of $DOTPTR_URL. Set DOTPTR_REV."
fi

entry() {
  cat <<YAML
  - repo: $DOTPTR_URL
    rev: $rev
    hooks:
      - id: conventional-commit-msg
      - id: conventional-branch
      - id: just-lint
YAML
}

config="$root/$CONFIG"
if [[ ! -e "$config" ]]; then
  {
    printf 'default_install_hook_types: [pre-commit, commit-msg, pre-push]\n'
    printf 'repos:\n'
    entry
  } >"$config"
  printf 'updated %s\n' "$CONFIG"
elif grep -qF "repo: $DOTPTR_URL" "$config"; then
  printf 'unchanged %s\n' "$CONFIG"
else
  printf 'unchanged %s\n' "$CONFIG"
  printf 'The file has no dotptr entry. Add this entry under "repos:":\n\n'
  entry
  printf '\nAlso add commit-msg and pre-push to "default_install_hook_types".\n'
  exit 0
fi

if command -v pre-commit >/dev/null; then
  (cd "$root" && pre-commit install)
else
  printf 'pre-commit is not installed. Install it with "brew install pre-commit"\n'
  printf '(or "brew bundle add pre-commit"), then run "pre-commit install".\n'
fi
