#!/usr/bin/env bash
# Tests for the pr-body job in skills/github-repo-setup/assets/pr-body.yml.
# The test runs the shell between the "pr-body:begin" and "pr-body:end"
# markers of the workflow.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ASSETS="$ROOT/skills/github-repo-setup/assets"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failures=0

sed -n '/# pr-body:begin/,/# pr-body:end/p' "$ASSETS/pr-body.yml" | sed 's/^          //' >"$TMP/check.sh"
[[ -s "$TMP/check.sh" ]] || {
  echo "FAIL markers: no check between the markers"
  exit 1
}

# run <want ok|err> <name> <body> [author] [author-type]
run() {
  local got=ok
  PR_BODY="$3" PR_AUTHOR="${4:-someone}" PR_AUTHOR_TYPE="${5:-User}" bash "$TMP/check.sh" >"$TMP/out" 2>&1 || got=err
  if [[ "$got" == "$1" ]]; then printf 'ok   %s\n' "$2"; else
    printf 'FAIL %s (want %s, got %s: %s)\n' "$2" "$1" "$got" "$(cat "$TMP/out")"
    failures=$((failures + 1))
  fi
}

good=$'## Problem\n\nThe hook skips Markdown.\n\n## Changes\n\nRun prettier on .md files.\n\n## Test\n\n`just test` passes.\n'
run ok good "$good"
run ok good_crlf "${good//$'\n'/$'\r\n'}"
run err empty ""
run err template_untouched "$(cat "$ASSETS/pull_request_template.md")"
run err missing_test "${good%%## Test*}"
run err empty_changes $'## Problem\n\nA.\n\n## Changes\n\n<!-- Tell what changes. -->\n\n## Test\n\nB.\n'
run err multiline_comment_only $'## Problem\n\n<!--\nTell what.\n-->\n\n## Changes\n\nA.\n\n## Test\n\nB.\n'
run ok extra_section "$good"$'\n## Notes\n\nC.\n'
run ok heading_case $'## problem\n\nA.\n\n## changes\n\nB.\n\n## test\n\nC.\n'
run err heading_in_text_only $'Problem: A. Changes: B. Test: C.\n'
run ok bot_login "" "release-please[bot]" "Bot"
run ok bot_type "" "renovate" "Bot"
run err not_a_bot_named_bot "" "botanist" "User"

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
