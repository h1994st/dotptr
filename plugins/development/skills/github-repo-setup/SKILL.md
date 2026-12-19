---
name: github-repo-setup
description: Use when you inspect or set up a GitHub repository's merge settings, auto-merge, branch deletion, default-branch ruleset, PR template, or PR title and body checks. Asks which options to turn on, audits with a gh script, and applies the changes only after the user agrees.
---

# GitHub repository setup

The script `scripts/gh-repo-setup.sh` does all reads and writes. Do not call
`gh api` by hand to change these settings.

## Private repositories on GitHub Free

GitHub Free has no rulesets and no auto-merge in a private repository. Paid
plans (Pro, Team, and Enterprise) have both. For a private repository, the
script finds the plan and shows it in the audit: `ok   plan free` or
`ok   plan paid`.

On the Free plan, the script does not change the ruleset or auto-merge, and
the audit shows `skip` lines for them. Do not ask the ruleset questions. The
PR checks still run, but they cannot be required. Tell the user that a paid
plan or a public repository gets the full setup.

## Steps

1. Find the repository and its visibility:
   `gh repo view --json nameWithOwner,visibility`.
2. Run the audit: `scripts/gh-repo-setup.sh <owner/repo>`. Show the result to
   the user. Each `diff` line is a setting that does not agree with the
   conventions.
3. Ask the user which options to turn on. Use the question tool of the agent
   (`AskUserQuestion` in Claude Code, `request_user_input` in Codex), with
   multi-select questions in one call. Without a question tool, ask in a
   short list. Use the audit result to show which options are on now.
   - **Ruleset** (not for `plan free`):
     - **Require a pull request** (`--require-pr`, else `--no-require-pr`).
       For a personal repository with direct work on `main`, the answer can be
       no.
     - **Require status checks** (`--check NAME` for each check, else
       `--no-checks`).
     - **Admin bypass** (`--admin-bypass`, else `--no-admin-bypass`). With
       required checks and no PR rule, the admin needs the bypass to push to
       `main`. Then the checks do not block the admin's pushes. CI still runs
       after each push.
   - **PR checks:**
     - **PR template** (`--pr-template`).
     - **PR title check** (`--pr-title-check`): the PR title must be a
       Conventional Commit. The squash commit uses the PR title, so this
       check is useful with or without release-please.
     - **PR body check** (`--pr-body-check`): each section of the PR template
       must have text. This option also adds the PR template.
4. If the user selects **Require status checks**, read the job names in
   `.github/workflows/*.yml`. A check name must be the name of a job that runs
   on pull requests and pushes. Ask the user to confirm the list. When you add
   a CI job later, add it here too: a new job is not required until you do.
5. Run the audit again with the chosen flags. Show the planned changes.
6. Only after the user agrees, run the same command with `--apply`. The script
   applies the changes and audits again.
7. The script does not write files in the repository. For each of these
   `diff` lines, copy the asset, commit it, and run the audit again:
   - `pr template missing`: copy `assets/pull_request_template.md` to
     `.github/pull_request_template.md`.
   - `pr-body workflow missing`: copy `assets/pr-body.yml` to
     `.github/workflows/pr-body.yml`.
   - `pr-title workflow missing`: copy `assets/pr-title.yml` to
     `.github/workflows/pr-title.yml`.
8. After you commit a new workflow, run step 6 again. The `pr-body` and
   `conventional-title` jobs run only on pull requests. When their workflows
   exist and the ruleset has a PR rule or the admin bypass, the script adds
   them to the required checks. Without either, they would block each direct
   push, so the script does not add them.

## What the script sets

- Squash merge only, with the PR title and the commit details as the squash
  commit message.
- Delete the head branch after a merge.
- Not on `plan free`: auto-merge on.
- Not on `plan free`: one ruleset for the default branch. It restricts
  deletions, blocks force pushes, requires linear history, and has the chosen
  status checks and PR rule. Each required check must come from GitHub
  Actions, not from any source. Other rules in an existing ruleset stay.
- The requested PR template and PR workflows are present (audit only).
- With release-please: GitHub Actions can create pull requests, so
  release-please can open its release PR.
