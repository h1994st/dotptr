#!/usr/bin/env bash
# Check a commit message, a branch name, or a PR title against the conventions.
#
# Usage:
#   check-conventions.sh commit <message-file>
#   check-conventions.sh branch [name]     (default: the current branch)
#   check-conventions.sh pr-title <title>
#   check-conventions.sh commits <rev-range>   (for CI: each commit in the range)
#   check-conventions.sh subjects <rev-range>  (for CI: subjects only, for squash merges)
#
# Exit 0 when the text is valid. Exit 1 with one reason on stderr when it is not.
set -euo pipefail

TYPES='feat|fix|perf|refactor|docs|test|build|ci|chore|style|revert'
BRANCH_PREFIXES='feat|feature|fix|bugfix|hotfix|release|chore|docs'
MAX_SUBJECT=59
MAX_BODY_SENTENCES=2

die() {
  printf '%s\n' "$1" >&2
  exit 1
}

check_subject() {
  local subject="$1"
  # GitHub adds " (#N)" to a squash-merge subject. It does not count.
  [[ "$subject" =~ ^(.*)\ \(#[0-9]+\)$ ]] && subject="${BASH_REMATCH[1]}"
  [[ -n "$subject" ]] || die "The subject is empty."
  [[ "$subject" =~ ^($TYPES)(\([a-z0-9._/-]+\))?!?:\ [^[:space:]] ]] ||
    die "The subject must start with '<type>[(scope)][!]: ' where type is one of: ${TYPES//|/ }."
  ((${#subject} <= MAX_SUBJECT)) ||
    die "The subject has ${#subject} characters. The limit is $MAX_SUBJECT."
  [[ "$subject" != *. ]] || die "The subject must not end with a period."
}

# count_sentences <text>: print the number of sentences in text. A sentence
# ends with ".", "!" or "?" before a space or the end of the text.
count_sentences() {
  local text="$1" ends
  [[ -n "${text//[[:space:]]/}" ]] || {
    printf '0'
    return
  }
  ends="$(grep -oE '[.!?]+([[:space:]]|$)' <<<"$text" | wc -l | tr -d ' ')"
  ((ends > 0)) || ends=1
  printf '%s' "$ends"
}

# is_trailer <line>: return 0 for a Git trailer, such as "Closes #13",
# "Reviewed-by: A <a@b.c>", or "BREAKING CHANGE: text".
is_trailer() {
  [[ "$1" =~ ^(BREAKING\ CHANGE|[A-Za-z][A-Za-z0-9-]*):\  || "$1" =~ ^[A-Za-z][A-Za-z0-9-]*\ \#[0-9]+$ ]]
}

check_commit() {
  local file="$1" line subject="" index=0 sentences
  local -a paragraphs=() last=()
  local current=""
  [[ -f "$file" ]] || die "The file '$file' does not exist."
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" == \#* ]] && continue
    index=$((index + 1))
    if ((index == 1)); then
      subject="$line"
      continue
    fi
    if ((index == 2)) && [[ -n "$line" ]]; then
      die "Put a blank line between the subject and the body."
    fi
    if [[ -z "${line//[[:space:]]/}" ]]; then
      [[ -n "$current" ]] && paragraphs+=("$current")
      current=""
    else
      current+="${current:+$'\n'}$line"
    fi
  done <"$file"
  [[ -n "$current" ]] && paragraphs+=("$current")
  check_subject "$subject"

  # A last paragraph of trailers only is not part of the body.
  if ((${#paragraphs[@]} > 0)); then
    local all_trailers=true
    while IFS= read -r line; do
      is_trailer "$line" || all_trailers=false
    done <<<"${paragraphs[${#paragraphs[@]} - 1]}"
    if $all_trailers; then
      last=("${paragraphs[@]:0:${#paragraphs[@]}-1}")
      paragraphs=("${last[@]+"${last[@]}"}")
    fi
  fi
  sentences="$(count_sentences "$(printf '%s ' "${paragraphs[@]+"${paragraphs[@]}"}" | tr '\n' ' ')")"
  ((sentences <= MAX_BODY_SENTENCES)) ||
    die "The body has $sentences sentences. Keep it empty, or write one or two short sentences."
}

check_branch() {
  local name="$1"
  if [[ -z "$name" ]]; then
    # No name: check the current branch. A detached HEAD has none.
    name="$(git branch --show-current 2>/dev/null)" || die "Cannot read the current branch."
    [[ -n "$name" ]] || return 0
  fi
  [[ "$name" =~ ^(main|master|develop)$ ]] && return 0
  # Branches that bots make.
  [[ "$name" =~ ^(release-please--|dependabot/) ]] && return 0
  [[ "$name" =~ ^($BRANCH_PREFIXES)/[a-z0-9][a-z0-9._-]*$ ]] ||
    die "The branch must be '<prefix>/<lowercase-description>' where prefix is one of: ${BRANCH_PREFIXES//|/ }."
}

# check_range <commit|subject> <rev-range>: check each commit in the range.
# "subject" checks only the subject line, for squash merges on the default
# branch, whose body GitHub builds from the PR commits.
check_range() {
  local what="$1" range="$2" commits commit file reason status=0
  [[ -n "$range" ]] || die "Give a revision range, for example origin/main..HEAD."
  commits="$(git rev-list --reverse --no-merges "$range")" || die "Bad revision range: $range"
  file="$(mktemp)"
  for commit in $commits; do
    if [[ "$what" == subject ]]; then
      git log -1 --format=%s "$commit" >"$file"
    else
      git log -1 --format=%B "$commit" >"$file"
    fi
    if ! reason="$("$0" commit "$file" 2>&1)"; then
      printf '%s %s: %s\n' "$(git rev-parse --short "$commit")" "$(head -n 1 "$file")" "$reason" >&2
      status=1
    fi
  done
  rm -f "$file"
  return "$status"
}

mode="${1:-}"
arg="${2:-}"
case "$mode" in
  commit) check_commit "$arg" ;;
  branch) check_branch "$arg" ;;
  pr-title) check_subject "$arg" ;;
  commits) check_range commit "$arg" ;;
  subjects) check_range subject "$arg" ;;
  *) die "Usage: check-conventions.sh commit <message-file> | branch [name] | pr-title <title> | commits <rev-range> | subjects <rev-range>" ;;
esac
