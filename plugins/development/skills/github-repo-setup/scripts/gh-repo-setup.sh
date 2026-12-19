#!/usr/bin/env bash
# Audit a GitHub repository against the conventions, and apply them on request.
#
# Usage:
#   gh-repo-setup.sh <owner/repo> [--apply] [--check NAME]... [--no-checks]
#                    [--[no-]require-pr] [--[no-]admin-bypass] [--pr-template]
#                    [--pr-title-check] [--pr-body-check] [--print-ruleset]
#
#   (default)        Print "ok   <key> <value>", "diff <key> <current> -> <expected>",
#                    or "skip <key> <reason>" for each setting. Exit 1 when
#                    there is a diff.
#   --apply          Change the settings and the ruleset, then audit again.
#   --check NAME     Require the status check NAME on the default branch. The
#                    names replace the current list; a name that is already
#                    there keeps its app (integration_id). Without --check, the
#                    current checks stay.
#   --no-checks      Require no status checks (other than the PR-only checks
#                    below).
#   --[no-]require-pr    Require (or do not require) a pull request before a
#                    merge. Without the flag, the current choice stays. An
#                    existing PR rule keeps its review settings; only the
#                    merge method becomes squash.
#   --[no-]admin-bypass  Let (or do not let) the repository admin role bypass
#                    the ruleset. Without the flag, the current choice stays.
#   --pr-template    Expect a PR template in the repository.
#   --pr-title-check Expect the pr-title workflow (conventional-title job).
#   --pr-body-check  Expect the pr-body workflow, and also the PR template.
#                    Without these flags, a missing file is a "skip" line.
#   --print-ruleset  Print the ruleset payload for a repository without a
#                    ruleset, and make no API call.
#
# GitHub Free has no rulesets and no auto-merge in private repositories. For a
# private repository, the script reads the rulesets to find the plan: GitHub
# answers "Upgrade to GitHub Pro ..." (HTTP 403) on the Free plan. Then the
# audit shows "skip" lines for the ruleset and auto-merge, and --apply does not
# change them. A paid plan gets the same setup as a public repository.
#
# The ruleset for the default branch is the first repository ruleset whose
# condition includes the default branch. Other rules in it stay unchanged.
#
# The checks that run only on pull requests (the pr-body and
# conventional-title jobs, when their workflows exist) are added to the
# required checks when the ruleset has a PR rule or the admin bypass. Without
# either, they would block each direct push.
#
# A required check must come from GitHub Actions. A check that already names
# another app keeps it.
set -euo pipefail

RULESET_NAME='default-branch'
ADMIN_ROLE_ID=5
# The GitHub Actions app. A required check without an app gets this source.
ACTIONS_APP_ID=15368
SETTINGS='{
  "allow_squash_merge": true,
  "allow_merge_commit": false,
  "allow_rebase_merge": false,
  "squash_merge_commit_title": "PR_TITLE",
  "squash_merge_commit_message": "COMMIT_MESSAGES",
  "allow_auto_merge": true,
  "delete_branch_on_merge": true
}'

die() {
  printf '%s\n' "$1" >&2
  exit 2
}

repo=''
apply=false
print_ruleset=false
require_pr=keep
admin_bypass=keep
checks_given=false
no_checks=false
want_template=false
want_title=false
want_body=false
checks=()
pr_checks=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply) apply=true ;;
    --print-ruleset) print_ruleset=true ;;
    --require-pr) require_pr=true ;;
    --no-require-pr) require_pr=false ;;
    --admin-bypass) admin_bypass=true ;;
    --no-admin-bypass) admin_bypass=false ;;
    --no-checks) no_checks=true checks_given=true ;;
    --pr-template) want_template=true ;;
    --pr-title-check) want_title=true ;;
    --pr-body-check) want_body=true want_template=true ;;
    --check)
      [[ $# -ge 2 ]] || die "--check needs a name."
      checks_given=true
      checks+=("$2")
      shift
      ;;
    -*) die "Unknown option: $1" ;;
    *)
      [[ -z "$repo" ]] || die "Give one repository."
      repo="$1"
      ;;
  esac
  shift
done
[[ "$repo" =~ ^[^/]+/[^/]+$ ]] || die "Usage: gh-repo-setup.sh <owner/repo> [options]"
if $no_checks && ((${#checks[@]} > 0)); then die "Give --check or --no-checks, not both."; fi

# ruleset_payload [existing-ruleset-json]: the ruleset to send. It starts from
# the existing ruleset, adds the convention rules, and applies the flags.
ruleset_payload() {
  jq -n \
    --argjson existing "${1:-null}" \
    --arg name "$RULESET_NAME" \
    --argjson checks "$(printf '%s\n' "${checks[@]+"${checks[@]}"}" | jq -R 'select(. != "")' | jq -s .)" \
    --argjson checks_given "$checks_given" \
    --argjson pr_checks "$(printf '%s\n' "${pr_checks[@]+"${pr_checks[@]}"}" | jq -R 'select(. != "")' | jq -s .)" \
    --arg require_pr "$require_pr" \
    --arg admin_bypass "$admin_bypass" \
    --argjson admin "$ADMIN_ROLE_ID" \
    --argjson actions "$ACTIONS_APP_ID" '
    def managed: ["deletion", "non_fast_forward", "required_linear_history",
                  "required_status_checks", "pull_request"];
    def admin_actor: {actor_id: $admin, actor_type: "RepositoryRole", bypass_mode: "always"};
    def is_admin: .actor_type == "RepositoryRole" and .actor_id == $admin;
    ($existing // {}) as $old
    | ($old.rules // [] | map(if .parameters == null then del(.parameters) else . end)) as $old_rules
    | ($old_rules | map(select(.type == "required_status_checks")) | .[0]) as $old_checks
    | ($old_rules | map(select(.type == "pull_request")) | .[0]) as $old_pr
    | ($old.bypass_actors // [] | map({actor_id, actor_type, bypass_mode})) as $old_bypass
    | ($old_checks.parameters.required_status_checks // []) as $old_list
    | (if $checks_given
       then [$checks[] as $c | ($old_list | map(select(.context == $c)) | .[0]) // {context: $c}]
       else $old_list end) as $new_checks
    | (if $require_pr == "true" and $old_pr != null
       then $old_pr | .parameters.allowed_merge_methods = ["squash"]
       elif $require_pr == "true" then {
          type: "pull_request",
          parameters: {
            required_approving_review_count: 0,
            dismiss_stale_reviews_on_push: false,
            require_code_owner_review: false,
            require_last_push_approval: false,
            required_review_thread_resolution: false,
            allowed_merge_methods: ["squash"]
          }
        }
       elif $require_pr == "false" then null
       else $old_pr end) as $new_pr
    | (if $admin_bypass == "true" then ($old_bypass | map(select(is_admin | not))) + [admin_actor]
       elif $admin_bypass == "false" then $old_bypass | map(select(is_admin | not))
       else $old_bypass end) as $new_bypass
    | (if $new_pr != null or ($new_bypass | any(is_admin))
       then $new_checks + [$pr_checks[] as $c
              | select($new_checks | map(.context) | index($c) | not) | {context: $c}]
       else $new_checks end
       | map(if .integration_id == null then .integration_id = $actions else . end)) as $new_checks
    | {
        name: ($old.name // $name),
        target: "branch",
        enforcement: "active",
        conditions: ($old.conditions // {ref_name: {include: ["~DEFAULT_BRANCH"], exclude: []}}),
        bypass_actors: $new_bypass,
        rules: (
          ($old_rules | map(select(.type as $t | managed | index($t) | not)))
          + [{type: "deletion"}, {type: "non_fast_forward"}, {type: "required_linear_history"}]
          + (if ($new_checks | length) > 0 then [{
              type: "required_status_checks",
              parameters: (($old_checks.parameters // {strict_required_status_checks_policy: false})
                           + {required_status_checks: $new_checks})
            }] else [] end)
          + (if $new_pr != null then [$new_pr] else [] end)
        )
      }'
}

# The parts of a ruleset that the audit compares.
normalize_ruleset() {
  jq -c '{
    enforcement,
    include: .conditions.ref_name.include,
    bypass: [.bypass_actors[]? | {actor_id, actor_type, bypass_mode}] | sort_by(.actor_id),
    rules: [.rules[] | .type] | sort,
    checks: [.rules[] | select(.type == "required_status_checks")
             | .parameters.required_status_checks[] | {context, integration_id}] | sort_by(.context),
    pull_request: ([.rules[] | select(.type == "pull_request") | .parameters
                    | {required_approving_review_count, dismiss_stale_reviews_on_push,
                       require_code_owner_review, require_last_push_approval,
                       required_review_thread_resolution, allowed_merge_methods}] | .[0])
  }'
}

# existing_ruleset: print the repository ruleset for the default branch, or
# nothing.
existing_ruleset() {
  local default_branch id ruleset
  default_branch="$(gh api "repos/$repo" | jq -r '.default_branch // "main"')"
  for id in $(gh api "repos/$repo/rulesets" |
    jq -r '.[] | select((.source_type // "Repository") == "Repository") | .id'); do
    ruleset="$(gh api "repos/$repo/rulesets/$id")"
    if jq -e --arg ref "refs/heads/$default_branch" --arg name "$RULESET_NAME" \
      '.name == $name or (.conditions.ref_name.include // [] | index("~DEFAULT_BRANCH") or index($ref))' \
      <<<"$ruleset" >/dev/null; then
      printf '%s' "$ruleset"
      return 0
    fi
  done
}

# uses_release_please: return 0 when the repository has a release-please config.
uses_release_please() {
  gh api "repos/$repo/contents/release-please-config.json" >/dev/null 2>&1
}

# workflow_matches <ERE>: return 0 when a workflow file has a line that
# matches ERE.
workflow_matches() {
  local path
  for path in $(gh api "repos/$repo/contents/.github/workflows" 2>/dev/null | jq -r 'if type == "array" then .[].path else empty end'); do
    grep -qE "$1" <<<"$(gh api "repos/$repo/contents/$path" 2>/dev/null | jq -r '.content // empty' | base64 --decode 2>/dev/null)" &&
      return 0
  done
  return 1
}

has_pr_title_workflow() { workflow_matches 'amannn/action-semantic-pull-request'; }
has_pr_body_workflow() { workflow_matches '^  pr-body:'; }

# has_pr_template: return 0 when .github/, the root, or docs/ has a pull
# request template (a file or a directory, any case).
has_pr_template() {
  local dir
  for dir in /.github '' /docs; do
    grep -qixE 'pull_request_template(\.md)?' <<<"$(gh api "repos/$repo/contents$dir" 2>/dev/null |
      jq -r 'if type == "array" then .[].name else empty end')" && return 0
  done
  return 1
}

# asset <key> <wanted> <present-command>: report a file in the repository.
asset() {
  if "$3"; then
    report "$1" present present
  elif $2; then
    report "$1" missing present
  else
    printf 'skip %s missing (not requested)\n' "$1"
  fi
}

diffs=0
report() { # <key> <current> <expected>
  if [[ "$2" == "$3" ]]; then
    printf 'ok   %s %s\n' "$1" "$2"
  else
    printf 'diff %s %s -> %s\n' "$1" "$2" "$3"
    diffs=$((diffs + 1))
  fi
}

audit() {
  local current key existing want have
  diffs=0
  current="$(gh api "repos/$repo")"
  if $private; then
    printf 'ok   visibility private\n'
    printf 'ok   plan %s\n' "$(if $free; then echo free; else echo paid; fi)"
  else
    printf 'ok   visibility public\n'
  fi
  for key in $(jq -r 'keys_unsorted[]' <<<"$SETTINGS"); do
    if $free && [[ "$key" == allow_auto_merge ]]; then
      printf 'skip %s (private repository on GitHub Free)\n' "$key"
      continue
    fi
    report "$key" "$(jq -r --arg k "$key" '.[$k] | tostring' <<<"$current")" \
      "$(jq -r --arg k "$key" '.[$k] | tostring' <<<"$SETTINGS")"
  done

  if $free; then
    printf 'skip ruleset (private repository on GitHub Free)\n'
  elif existing="$(existing_ruleset)" && [[ -z "$existing" ]]; then
    report "ruleset $RULESET_NAME" missing present
  else
    want="$(ruleset_payload "$existing" | normalize_ruleset)"
    have="$(normalize_ruleset <<<"$existing")"
    report "ruleset $(jq -r .name <<<"$existing") rules" "$have" "$want"
  fi

  asset "pr template" "$want_template" has_pr_template
  asset "pr-body workflow" "$want_body" has_pr_body_workflow
  asset "pr-title workflow" "$want_title" has_pr_title_workflow

  if uses_release_please; then
    # release-please opens its release PR with the GITHUB_TOKEN.
    report "actions can_approve_pull_request_reviews" \
      "$(gh api "repos/$repo/actions/permissions/workflow" | jq -r '.can_approve_pull_request_reviews | tostring')" true
  fi
  ((diffs == 0))
}

apply_settings() {
  local args=() key value existing id
  for key in $(jq -r 'keys_unsorted[]' <<<"$SETTINGS"); do
    if $free && [[ "$key" == allow_auto_merge ]]; then continue; fi
    value="$(jq -r --arg k "$key" '.[$k]' <<<"$SETTINGS")"
    if [[ "$value" == true || "$value" == false ]]; then
      args+=(-F "$key=$value")
    else
      args+=(-f "$key=$value")
    fi
  done
  gh api -X PATCH "repos/$repo" "${args[@]}" >/dev/null

  if uses_release_please; then
    gh api -X PUT "repos/$repo/actions/permissions/workflow" \
      -F can_approve_pull_request_reviews=true >/dev/null
  fi

  if $free; then return 0; fi
  existing="$(existing_ruleset)"
  if [[ -z "$existing" ]]; then
    ruleset_payload | gh api -X POST "repos/$repo/rulesets" --input - >/dev/null
  else
    id="$(jq -r .id <<<"$existing")"
    ruleset_payload "$existing" | gh api -X PUT "repos/$repo/rulesets/$id" --input - >/dev/null
  fi
}

if $print_ruleset; then
  ruleset_payload
  exit 0
fi
private="$(gh api "repos/$repo" | jq -r '.private // false')"
# free: a private repository on GitHub Free, without rulesets and auto-merge.
free=false
if $private && ! probe="$(gh api "repos/$repo/rulesets" 2>&1)" &&
  grep -q 'Upgrade to GitHub' <<<"$probe"; then
  free=true
fi
has_pr_body_workflow && pr_checks+=(pr-body)
has_pr_title_workflow && pr_checks+=(conventional-title)
if $apply; then
  apply_settings
fi
audit
