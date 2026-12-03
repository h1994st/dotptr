#!/usr/bin/env bash
# Tests for skills/git-workflow/scripts/check-conventions.sh.
set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/skills/git-workflow/scripts/check-conventions.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failures=0

pass() { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; failures=$((failures + 1)); }

# expect <ok|err> <name> <args...>
expect() {
  local want="$1" name="$2"
  shift 2
  if "$SCRIPT" "$@" 2>"$TMP/err"; then got=ok; else got=err; fi
  if [[ "$got" == "$want" ]]; then
    if [[ "$got" == err && ! -s "$TMP/err" ]]; then
      fail "$name (no reason on stderr)"
    else
      pass "$name"
    fi
  else
    fail "$name (want $want, got $got: $(cat "$TMP/err"))"
  fi
}

msg() { printf '%b' "$2" >"$TMP/$1"; printf '%s' "$TMP/$1"; }

expect ok commit_simple commit "$(msg m1 'feat: add x\n')"
expect ok commit_scope_breaking commit "$(msg m2 'feat(dev)!: drop y\n')"
expect err commit_no_type commit "$(msg m3 'Add x\n')"
expect err commit_unknown_type commit "$(msg m4 'feature: add x\n')"
expect err commit_long_subject commit "$(msg m5 "feat: $(printf 'a%.0s' {1..54})\n")"
expect ok commit_subject_59 commit "$(msg m6 "feat: $(printf 'a%.0s' {1..53})\n")"
expect err commit_trailing_period commit "$(msg m7 'fix: x.\n')"
expect ok commit_body_two_lines commit "$(msg m8 'fix: x\n\nOne sentence.\nTwo sentence.\n')"
expect err commit_body_three_lines commit "$(msg m9 'fix: x\n\nOne.\nTwo.\nThree.\n')"
expect ok commit_breaking_footer commit "$(msg m10 'feat!: x\n\nBREAKING CHANGE: y is gone.\n')"
expect ok commit_ignores_comments commit "$(msg m11 'fix: x\n# Please enter the commit message\n# more\n# more\n')"
expect ok commit_two_sentences_wrapped commit "$(msg m13 'fix: x\n\nThe hook ran twice when two edits\nhappened at once, so the lint step\nran twice. Now it runs once.\n')"
expect err commit_three_sentences_one_line commit "$(msg m14 'fix: x\n\nOne. Two. Three.\n')"
expect ok commit_trailers commit "$(msg m15 'fix: x\n\nOne sentence.\n\nCloses #13\nReviewed-by: A B <a@b.c>\n')"
expect ok commit_version_not_sentence commit "$(msg m16 'build: x\n\nPin the tool to v1.2.0 for CI and release.\n')"
expect err commit_empty commit "$(msg m12 '\n')"

expect ok branch_feat branch feat/add-x
expect ok branch_main branch main
expect ok branch_release branch release/v1.2.0
expect err branch_no_prefix branch my-branch
expect err branch_upper branch feat/Add-X

# branch with no name: the current branch of the working directory.
repo="$TMP/repo"
git init -q -b feat/x "$repo"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m 'chore: init'
in_repo() { (cd "$repo" && "$SCRIPT" "$@"); }
if in_repo branch 2>"$TMP/err"; then pass branch_current_ok; else fail "branch_current_ok ($(cat "$TMP/err"))"; fi
git -C "$repo" checkout -q -b wip
if in_repo branch 2>/dev/null; then fail branch_current_bad; else pass branch_current_bad; fi
git -C "$repo" checkout -q --detach
if in_repo branch 2>"$TMP/err"; then pass branch_detached_ok; else fail "branch_detached_ok ($(cat "$TMP/err"))"; fi

expect ok branch_release_please branch release-please--branches--main--components--development
expect ok branch_dependabot branch dependabot/github_actions/actions/checkout-7

# commits <range>: each commit message in the range.
g() { git -C "$repo" -c user.name=t -c user.email=t@t "$@"; }
g checkout -q -b feat/range
base="$(g rev-parse HEAD)"
g commit -q --allow-empty -m 'feat: add one'
g commit -q --allow-empty -m 'fix: fix two'
if in_repo commits "$base..HEAD" 2>"$TMP/err"; then pass commits_good; else fail "commits_good ($(cat "$TMP/err"))"; fi
g commit -q --allow-empty -m 'bad three'
if in_repo commits "$base..HEAD" 2>"$TMP/err"; then fail commits_bad; else
  if grep -q 'bad three' "$TMP/err"; then pass commits_bad_names_commit; else fail "commits_bad_names_commit ($(cat "$TMP/err"))"; fi
fi

if in_repo commits 'deadbeef..HEAD' 2>/dev/null; then fail commits_bad_range; else pass commits_bad_range; fi

# A squash merge on GitHub adds " (#N)" to the subject and joins the commit
# details into the body. The subjects mode checks only subjects.
expect ok commit_pr_suffix_not_counted commit "$(msg m17 "feat: $(printf 'a%.0s' {1..53}) (#123)\n")"
g commit -q --allow-empty -F - <<'MSG'
feat: squash with details (#7)

* feat: one

One sentence.

* fix: two

Two sentence. Three sentence.
MSG
if in_repo subjects HEAD^! 2>"$TMP/err"; then pass subjects_ignore_body; else fail "subjects_ignore_body ($(cat "$TMP/err"))"; fi
g commit -q --allow-empty -m 'bad four'
if in_repo subjects HEAD^! 2>/dev/null; then fail subjects_bad; else pass subjects_bad; fi

expect ok pr_title pr-title 'docs: add readme'
expect err pr_title_no_type pr-title 'Add readme'

expect err usage_unknown_mode nope x

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
