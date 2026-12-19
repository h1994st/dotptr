#!/usr/bin/env bash
# Tests for skills/github-repo-setup/scripts/gh-repo-setup.sh.
# Offline: a stub `gh` serves fixtures and records each call.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/skills/github-repo-setup/scripts/gh-repo-setup.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failures=0

check() {
  if eval "$2"; then printf 'ok   %s\n' "$1"; else
    printf 'FAIL %s: %s\n' "$1" "$2"
    failures=$((failures + 1))
  fi
}

payload() { "$SCRIPT" o/r --print-ruleset "$@"; }
types() { jq -c '[.rules[].type] | sort'; }

# Ruleset payload.
p="$(payload)"
check payload_name "jq -e '.name == \"default-branch\" and .target == \"branch\" and .enforcement == \"active\"' <<<'$p' >/dev/null"
check payload_ref "jq -e '.conditions.ref_name.include == [\"~DEFAULT_BRANCH\"] and .conditions.ref_name.exclude == []' <<<'$p' >/dev/null"
check payload_rules "[[ \$(types <<<'$p') == '[\"deletion\",\"non_fast_forward\",\"required_linear_history\"]' ]]"
check payload_no_bypass "jq -e '.bypass_actors == []' <<<'$p' >/dev/null"

p="$(payload --check check --check smoke)"
check payload_checks "jq -e '.rules[] | select(.type == \"required_status_checks\") | .parameters.required_status_checks == [{\"context\": \"check\", \"integration_id\": 15368}, {\"context\": \"smoke\", \"integration_id\": 15368}]' <<<'$p' >/dev/null"

p="$(payload --require-pr)"
check payload_pr "jq -e '.rules[] | select(.type == \"pull_request\") | .parameters.allowed_merge_methods == [\"squash\"]' <<<'$p' >/dev/null"

p="$(payload --admin-bypass)"
check payload_bypass "jq -e '.bypass_actors == [{\"actor_id\": 5, \"actor_type\": \"RepositoryRole\", \"bypass_mode\": \"always\"}]' <<<'$p' >/dev/null"

check usage_without_repo "! '$SCRIPT' --print-ruleset >/dev/null 2>&1"
check usage_unknown_flag "! '$SCRIPT' o/r --nope >/dev/null 2>&1"

# Stub gh: "gh api [-X METHOD] <path> ..." prints $FIX/<path with / as _>.json.
# A file <name>.err.json is an error response: the stub prints it and fails.
mkdir -p "$TMP/bin"
cat >"$TMP/bin/gh" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
[[ "$1" == api ]] || exit 1
shift
method=GET
args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -X) method="$2"; shift 2 ;;
    --input) [[ "$2" == - ]] && cat >"$GH_LOG.$method"; shift 2 ;;
    -F | -f | -H) shift 2 ;;
    *) args+=("$1"); shift ;;
  esac
done
path="${args[0]}"
[[ "$method" == GET ]] || { printf '{}\n'; exit 0; }
file="$FIX/$(tr '/' '_' <<<"$path").json"
[[ -f "${file%.json}.err.json" ]] && { cat "${file%.json}.err.json"; exit 1; }
[[ -f "$file" ]] || { printf '{"message":"Not Found"}\n'; exit 1; }
cat "$file"
STUB
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH" GH_LOG="$TMP/gh.log"

good_repo='{"default_branch": "main", "allow_squash_merge": true, "allow_merge_commit": false, "allow_rebase_merge": false, "squash_merge_commit_title": "PR_TITLE", "squash_merge_commit_message": "COMMIT_MESSAGES", "allow_auto_merge": true, "delete_branch_on_merge": true}'

fixture() { # <dir>
  export FIX="$TMP/$1"
  mkdir -p "$FIX"
  rm -f "$GH_LOG".*
  : >"$GH_LOG"
}

# workflows <file>=<content>...: serve these workflow files.
workflows() {
  local pair list='[]'
  for pair in "$@"; do
    list="$(jq -c --arg p ".github/workflows/${pair%%=*}" '. + [{path: $p}]' <<<"$list")"
    jq -n --arg c "$(printf '%b' "${pair#*=}" | base64)" '{content: $c}' \
      >"$FIX/repos_o_r_contents_.github_workflows_${pair%%=*}.json"
  done
  printf '%s\n' "$list" >"$FIX/repos_o_r_contents_.github_workflows.json"
}
PR_BODY_WF='pr-body.yml=jobs:\n  pr-body:\n    runs-on: ubuntu-24.04\n'
PR_TITLE_WF='pr-title.yml=jobs:\n  conventional-title:\n    steps:\n      - uses: amannn/action-semantic-pull-request@v6\n'
# pr_assets: the PR template and the PR body workflow are present.
pr_assets() {
  printf '[{"name": "pull_request_template.md", "type": "file"}]\n' >"$FIX/repos_o_r_contents_.github.json"
  workflows "$PR_BODY_WF" "$@"
}
checks_of() { jq -c '[.rules[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context]' "$1"; }

# audit_all_ok
fixture ok
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 7, "name": "default-branch", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
payload --check check | jq '. + {id: 7}' >"$FIX/repos_o_r_rulesets_7.json"
pr_assets
check audit_all_ok "'$SCRIPT' o/r --check check >'$TMP/out'"
check audit_all_ok_no_diff "! grep -q '^diff' '$TMP/out'"
check audit_ok_delete_branch "grep -qxF 'ok   delete_branch_on_merge true' '$TMP/out'"
check audit_ok_pr_template "grep -qxF 'ok   pr template present' '$TMP/out'"
check audit_ok_pr_body_workflow "grep -qxF 'ok   pr-body workflow present' '$TMP/out'"
# Without a PR rule or the admin bypass, PR-only checks are not required.
check audit_no_pr_checks_without_bypass "[[ \$(checks_of '$FIX/repos_o_r_rulesets_7.json') == '[\"check\"]' ]]"

# audit_reports_diffs
fixture diffs
jq '.allow_merge_commit = true | .allow_auto_merge = false | .delete_branch_on_merge = false' <<<"$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
check audit_diffs_exit1 "! '$SCRIPT' o/r --pr-template --pr-body-check --pr-title-check >'$TMP/out'"
check audit_diff_merge_commit "grep -qxF 'diff allow_merge_commit true -> false' '$TMP/out'"
check audit_diff_auto_merge "grep -qxF 'diff allow_auto_merge false -> true' '$TMP/out'"
check audit_ok_squash "grep -qxF 'ok   allow_squash_merge true' '$TMP/out'"
check audit_diff_delete_branch "grep -qxF 'diff delete_branch_on_merge false -> true' '$TMP/out'"
check audit_diff_pr_template "grep -qxF 'diff pr template missing -> present' '$TMP/out'"
check audit_diff_pr_body_workflow "grep -qxF 'diff pr-body workflow missing -> present' '$TMP/out'"
check audit_diff_ruleset_missing "grep -qxF 'diff ruleset default-branch missing -> present' '$TMP/out'"
check audit_diff_pr_title_workflow "grep -qxF 'diff pr-title workflow missing -> present' '$TMP/out'"

# assets_not_requested: a missing asset is a skip line, not a diff.
"$SCRIPT" o/r >"$TMP/out" || true
check skip_pr_template "grep -qxF 'skip pr template missing (not requested)' '$TMP/out'"
check skip_pr_body "grep -qxF 'skip pr-body workflow missing (not requested)' '$TMP/out'"
check skip_pr_title "grep -qxF 'skip pr-title workflow missing (not requested)' '$TMP/out'"

# pr_body_needs_template: --pr-body-check also requests the template.
"$SCRIPT" o/r --pr-body-check >"$TMP/out" || true
check pr_body_requests_template "grep -qxF 'diff pr template missing -> present' '$TMP/out'"

# audit_reports_ruleset_rule_diff
fixture rules
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 7, "name": "default-branch", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
payload | jq '. + {id: 7}' >"$FIX/repos_o_r_rulesets_7.json"
check audit_rule_diff_exit1 "! '$SCRIPT' o/r --check check >'$TMP/out'"
check audit_rule_diff_line "grep -q '^diff ruleset default-branch rules' '$TMP/out'"

# audit_release_please_does_not_need_pr_title
fixture rp
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
printf '{}\n' >"$FIX/repos_o_r_contents_release-please-config.json.json"
printf '{"default_workflow_permissions": "read", "can_approve_pull_request_reviews": false}\n' >"$FIX/repos_o_r_actions_permissions_workflow.json"
"$SCRIPT" o/r >"$TMP/out" || true
check rp_no_pr_title_diff "! grep -q '^diff pr-title' '$TMP/out'"

# release_please_needs_actions_pr_permission
check rp_actions_permission_diff "grep -qxF 'diff actions can_approve_pull_request_reviews false -> true' '$TMP/out'"
fixture rp-apply
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
printf '{}\n' >"$FIX/repos_o_r_contents_release-please-config.json.json"
printf '{"default_workflow_permissions": "read", "can_approve_pull_request_reviews": false}\n' >"$FIX/repos_o_r_actions_permissions_workflow.json"
"$SCRIPT" o/r --apply >/dev/null || true
check rp_apply_actions_permission "grep -q -- '-X PUT repos/o/r/actions/permissions/workflow' '$GH_LOG'"

# no_release_please_no_actions_change
fixture norp-apply
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
"$SCRIPT" o/r --apply >/dev/null || true
check norp_no_actions_change "! grep -q 'actions/permissions' '$GH_LOG'"

# audit_pr_title_found_by_content
fixture rp-content
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
printf '[{"path": ".github/workflows/lint-pr.yml"}, {"path": ".github/workflows/ci.yml"}]\n' >"$FIX/repos_o_r_contents_.github_workflows.json"
jq -n --arg c "$(printf 'steps:\n  - uses: amannn/action-semantic-pull-request@v6\n' | base64)" '{content: $c}' >"$FIX/repos_o_r_contents_.github_workflows_lint-pr.yml.json"
jq -n --arg c "$(printf 'steps: []\n' | base64)" '{content: $c}' >"$FIX/repos_o_r_contents_.github_workflows_ci.yml.json"
"$SCRIPT" o/r --pr-title-check >"$TMP/out" || true
check audit_pr_title_by_content "grep -qxF 'ok   pr-title workflow present' '$TMP/out'"

# pr_title_without_release_please
fixture norp
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
"$SCRIPT" o/r --pr-title-check >"$TMP/out" || true
check pr_title_without_rp "grep -qxF 'diff pr-title workflow missing -> present' '$TMP/out'"

# apply_creates_ruleset
fixture apply-new
jq '.allow_merge_commit = true' <<<"$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
"$SCRIPT" o/r --apply --check check >/dev/null || true
check apply_patches_repo "grep -q -- '-X PATCH repos/o/r' '$GH_LOG'"
check apply_posts_ruleset "grep -q -- '-X POST repos/o/r/rulesets' '$GH_LOG'"

# apply_updates_ruleset
fixture apply-old
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 7, "name": "default-branch", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
payload | jq '. + {id: 7}' >"$FIX/repos_o_r_rulesets_7.json"
"$SCRIPT" o/r --apply --check check >/dev/null || true
check apply_puts_ruleset "grep -q -- '-X PUT repos/o/r/rulesets/7' '$GH_LOG'"
check apply_no_post "! grep -q -- '-X POST' '$GH_LOG'"

# finds_ruleset_for_default_branch_by_condition
fixture other-name
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 8, "name": "release", "source_type": "Repository"}, {"id": 9, "name": "protect main", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
payload | jq '. + {id: 8, name: "release", conditions: {ref_name: {include: ["refs/heads/release/*"], exclude: []}}}' >"$FIX/repos_o_r_rulesets_8.json"
jq -n '{id: 9, name: "protect main", enforcement: "active", bypass_actors: [],
  conditions: {ref_name: {include: ["~DEFAULT_BRANCH"], exclude: []}},
  rules: [{type: "deletion"}, {type: "pull_request", parameters: {allowed_merge_methods: ["squash"]}},
    {type: "required_status_checks", parameters: {required_status_checks: [{context: "Build", integration_id: 15368}], strict_required_status_checks_policy: false}}]}' \
  >"$FIX/repos_o_r_rulesets_9.json"
"$SCRIPT" o/r --apply >/dev/null || true
check apply_finds_by_condition "grep -q -- '-X PUT repos/o/r/rulesets/9' '$GH_LOG' && ! grep -q -- '-X POST' '$GH_LOG'"
check apply_keeps_name "jq -e '.name == \"protect main\"' '$GH_LOG.PUT' >/dev/null"
check apply_keeps_checks "jq -e '.rules[] | select(.type == \"required_status_checks\") | .parameters.required_status_checks == [{\"context\": \"Build\", \"integration_id\": 15368}]' '$GH_LOG.PUT' >/dev/null"
check apply_keeps_pr "jq -e '[.rules[].type] | index(\"pull_request\") != null' '$GH_LOG.PUT' >/dev/null"
check apply_adds_missing_rules "jq -e '[.rules[].type] | (index(\"non_fast_forward\") != null and index(\"required_linear_history\") != null)' '$GH_LOG.PUT' >/dev/null"

# explicit_flags_override_existing
rm -f "$GH_LOG".*
: >"$GH_LOG"
"$SCRIPT" o/r --apply --no-require-pr --check ci --admin-bypass >/dev/null || true
check override_drops_pr "jq -e '[.rules[].type] | index(\"pull_request\") == null' '$GH_LOG.PUT' >/dev/null"
check override_replaces_checks "jq -e '.rules[] | select(.type == \"required_status_checks\") | .parameters.required_status_checks == [{\"context\": \"ci\", \"integration_id\": 15368}]' '$GH_LOG.PUT' >/dev/null"
check override_adds_bypass "jq -e '.bypass_actors | length == 1' '$GH_LOG.PUT' >/dev/null"

# require_pr_keeps_stricter_existing_rule (review finding 1)
fixture strict
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 9, "name": "protect main", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
jq -n '{id: 9, name: "protect main", enforcement: "active", bypass_actors: [],
  conditions: {ref_name: {include: ["~DEFAULT_BRANCH"], exclude: []}},
  rules: [{type: "deletion"}, {type: "non_fast_forward"}, {type: "required_linear_history"},
    {type: "pull_request", parameters: {required_approving_review_count: 2, require_code_owner_review: true,
      dismiss_stale_reviews_on_push: true, require_last_push_approval: false,
      required_review_thread_resolution: true, allowed_merge_methods: ["squash"]}},
    {type: "required_status_checks", parameters: {required_status_checks: [{context: "check", integration_id: 15368}], strict_required_status_checks_policy: true}}]}' \
  >"$FIX/repos_o_r_rulesets_9.json"
"$SCRIPT" o/r --require-pr --check check >"$TMP/out" || true
check strict_audit_ok "! grep -q '^diff ruleset' '$TMP/out'"
"$SCRIPT" o/r --apply --require-pr --check check --check smoke >/dev/null || true
check strict_keeps_approvals "jq -e '.rules[] | select(.type == \"pull_request\") | .parameters.required_approving_review_count == 2 and .parameters.require_code_owner_review == true' '$GH_LOG.PUT' >/dev/null"
check strict_keeps_integration_id "jq -e '.rules[] | select(.type == \"required_status_checks\") | .parameters.required_status_checks == [{\"context\": \"check\", \"integration_id\": 15368}, {\"context\": \"smoke\", \"integration_id\": 15368}]' '$GH_LOG.PUT' >/dev/null"
check strict_keeps_strict_policy "jq -e '.rules[] | select(.type == \"required_status_checks\") | .parameters.strict_required_status_checks_policy == true' '$GH_LOG.PUT' >/dev/null"

# audit_shows_pr_parameter_change: a merge method change is a diff, not ok.
fixture pr-params
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 9, "name": "protect main", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
jq '.rules |= map(if .type == "pull_request" then .parameters.allowed_merge_methods = ["merge", "squash"] else . end)' \
  "$TMP/strict/repos_o_r_rulesets_9.json" >"$FIX/repos_o_r_rulesets_9.json"
check pr_params_diff "! '$SCRIPT' o/r --require-pr --check check >'$TMP/out' && grep -q '^diff ruleset protect main rules' '$TMP/out'"

# any_source_check_moves_to_actions: a check without an app gets GitHub Actions.
fixture any-source
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 7, "name": "default-branch", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
payload --check check | jq '. + {id: 7} | (.rules[] | select(.type == "required_status_checks") | .parameters.required_status_checks) = [{context: "check"}, {context: "netlify", integration_id: 999}]' >"$FIX/repos_o_r_rulesets_7.json"
"$SCRIPT" o/r >"$TMP/out" || true
check any_source_audit_diff "grep -q '^diff ruleset default-branch rules' '$TMP/out'"
"$SCRIPT" o/r --apply >/dev/null || true
check any_source_to_actions "jq -e '.rules[] | select(.type == \"required_status_checks\") | .parameters.required_status_checks == [{\"context\": \"check\", \"integration_id\": 15368}, {\"context\": \"netlify\", \"integration_id\": 999}]' '$GH_LOG.PUT' >/dev/null"

# pr_template_any_case_in_root
fixture template-root
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
printf '[{"name": "PULL_REQUEST_TEMPLATE.md", "type": "file"}]\n' >"$FIX/repos_o_r_contents.json"
"$SCRIPT" o/r >"$TMP/out" || true
check pr_template_root_upper "grep -qxF 'ok   pr template present' '$TMP/out'"

# bypass_requires_pr_checks: with the admin bypass, the PR-only checks are required.
fixture pr-checks
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 7, "name": "default-branch", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
payload --check check --admin-bypass | jq '. + {id: 7}' >"$FIX/repos_o_r_rulesets_7.json"
pr_assets "$PR_TITLE_WF"
"$SCRIPT" o/r >"$TMP/out" || true
check pr_checks_audit_diff "grep -q '^diff ruleset default-branch rules' '$TMP/out'"
"$SCRIPT" o/r --apply >/dev/null || true
check pr_checks_kept_and_added "[[ \$(checks_of '$GH_LOG.PUT') == '[\"check\",\"pr-body\",\"conventional-title\"]' ]]"
rm -f "$GH_LOG".*
"$SCRIPT" o/r --apply --check smoke >/dev/null || true
check pr_checks_added_to_explicit "[[ \$(checks_of '$GH_LOG.PUT') == '[\"smoke\",\"pr-body\",\"conventional-title\"]' ]]"
rm -f "$GH_LOG".*
"$SCRIPT" o/r --apply --no-admin-bypass >/dev/null || true
check pr_checks_not_added_without_bypass "[[ \$(checks_of '$GH_LOG.PUT') == '[\"check\"]' ]]"
# A ruleset that already has them is clean.
payload --check check --check pr-body --check conventional-title --admin-bypass | jq '. + {id: 7}' >"$FIX/repos_o_r_rulesets_7.json"
check pr_checks_audit_ok "'$SCRIPT' o/r >'$TMP/out'"

# no_checks_clears_the_list
fixture no-checks
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[{"id": 7, "name": "default-branch", "source_type": "Repository"}]\n' >"$FIX/repos_o_r_rulesets.json"
payload --check check | jq '. + {id: 7}' >"$FIX/repos_o_r_rulesets_7.json"
"$SCRIPT" o/r --apply --no-checks >/dev/null || true
check no_checks_drops_rule "jq -e '[.rules[].type] | index(\"required_status_checks\") == null' '$GH_LOG.PUT' >/dev/null"
check usage_check_and_no_checks "! '$SCRIPT' o/r --check a --no-checks >/dev/null 2>&1"

# private_repo_free_plan: GitHub Free has no rulesets and no auto-merge.
UPGRADE='{"message": "Upgrade to GitHub Pro or make this repository public to enable this feature.", "status": "403"}'
fixture private-free
jq '.private = true | .allow_auto_merge = false' <<<"$good_repo" >"$FIX/repos_o_r.json"
printf '%s\n' "$UPGRADE" >"$FIX/repos_o_r_rulesets.err.json"
check free_audit_ok "'$SCRIPT' o/r --require-pr --check check >'$TMP/out'"
check free_visibility "grep -qxF 'ok   visibility private' '$TMP/out'"
check free_plan "grep -qxF 'ok   plan free' '$TMP/out'"
check free_skip_auto_merge "grep -qxF 'skip allow_auto_merge (private repository on GitHub Free)' '$TMP/out'"
check free_skip_ruleset "grep -qxF 'skip ruleset (private repository on GitHub Free)' '$TMP/out'"
jq '.allow_merge_commit = true' "$FIX/repos_o_r.json" >"$TMP/private.json" && mv "$TMP/private.json" "$FIX/repos_o_r.json"
"$SCRIPT" o/r --apply --require-pr --check check >/dev/null || true
check free_apply_patches "grep -q -- '-X PATCH repos/o/r' '$GH_LOG'"
check free_apply_no_auto_merge "! grep -q 'allow_auto_merge' '$GH_LOG'"
check free_apply_no_ruleset_write "! grep -qE -- '-X (POST|PUT) repos/o/r/rulesets' '$GH_LOG'"

# private_repo_paid_plan: a paid plan gets the ruleset and auto-merge.
fixture private-paid
jq '.private = true | .allow_auto_merge = false' <<<"$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
"$SCRIPT" o/r >"$TMP/out" || true
check paid_plan "grep -qxF 'ok   plan paid' '$TMP/out'"
check paid_auto_merge_diff "grep -qxF 'diff allow_auto_merge false -> true' '$TMP/out'"
check paid_ruleset_diff "grep -qxF 'diff ruleset default-branch missing -> present' '$TMP/out'"
"$SCRIPT" o/r --apply >/dev/null || true
check paid_apply_auto_merge "grep -q 'allow_auto_merge=true' '$GH_LOG'"
check paid_apply_ruleset "grep -q -- '-X POST repos/o/r/rulesets' '$GH_LOG'"

# private_repo_other_error: an error without "Upgrade" is not the Free plan.
fixture private-error
jq '.private = true' <<<"$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
printf '{"message": "Server Error", "status": "500"}\n' >"$FIX/repos_o_r_rulesets.err.json"
"$SCRIPT" o/r >"$TMP/out" 2>&1 || true
check other_error_not_free "! grep -qxF 'ok   plan free' '$TMP/out'"

# public_repo_no_probe: a public repository has no plan line.
fixture public
printf '%s\n' "$good_repo" >"$FIX/repos_o_r.json"
printf '[]\n' >"$FIX/repos_o_r_rulesets.json"
"$SCRIPT" o/r >"$TMP/out" || true
check public_visibility "grep -qxF 'ok   visibility public' '$TMP/out'"
check public_no_plan_line "! grep -q 'plan' '$TMP/out'"

if ((failures > 0)); then
  printf '%d failure(s)\n' "$failures"
  exit 1
fi
