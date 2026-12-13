#!/usr/bin/env bash
# Stop hook: run `just lint` in each opted-in repository that the session
# edited in this turn. On failure, exit 2 with the output on stderr, so that
# Claude fixes the errors.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR source=lib.sh
source "$(dirname "$0")/lib.sh"

MAX_LINES=80

input="$(cat)"
session="$(jq -r '.session_id // "default"' <<<"$input")"
# A Stop hook already made Claude continue: do not run again, to prevent a loop.
[[ "$(jq -r '.stop_hook_active // false' <<<"$input")" == true ]] && exit 0

state="$(state_file "$session")"
[[ -f "$state" ]] || exit 0
roots="$(cat "$state")"
rm -f "$state"
command -v just >/dev/null || exit 0

status=0
while IFS= read -r root; do
  [[ -n "$root" && -d "$root" ]] || continue
  opted_in "$root" || continue
  [[ -f "$root/justfile" || -f "$root/Justfile" || -f "$root/.justfile" ]] || continue
  grep -qxF lint <<<"$( (cd "$root" && just --summary 2>/dev/null) | tr ' ' '\n')" || continue
  if ! output="$(cd "$root" && just lint 2>&1)"; then
    printf "\`just lint\` failed in %s:\n%s\n" "$root" "$(tail -n "$MAX_LINES" <<<"$output")" >&2
    status=2
  fi
done <<<"$roots"
exit "$status"
