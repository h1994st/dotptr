---
name: github-repo-setup
description: Use when you inspect or set up a GitHub repository's merge settings, auto-merge, branch deletion, default-branch ruleset, PR template, or PR title and body checks. Audits with a gh script and applies the changes only after the user agrees.
---

# GitHub repository setup

The script `scripts/gh-repo-setup.sh` does all reads and writes. Do not call
`gh api` by hand to change these settings.

## Steps

1. Find the repository: `gh repo view --json nameWithOwner -q .nameWithOwner`.
2. Run the audit: `scripts/gh-repo-setup.sh <owner/repo>`. Show the result to
   the user. Each `diff` line is a setting that does not agree with the
   conventions.
3. Ask the user about the choices that only the user can make:
   - **Require a pull request?** (`--require-pr` or `--no-require-pr`). For a
     personal repository with direct work on `main`, the answer can be no.
   - **Required status checks?** (`--check NAME`, one flag for each check).
     Read the job names in `.github/workflows/*.yml`. A check name must be the
     name of a job that runs on pull requests and pushes. When you add a CI
     job, add it here too: a new job is not required until you do. The
     script adds `pr-body` and `conventional-title` itself (see below).
   - **Admin bypass?** (`--admin-bypass` or `--no-admin-bypass`). Explain the
     trade-off: with required checks and no PR rule, the admin needs the
     bypass to push to `main`. Then the checks do not block the admin's
     pushes. CI still runs after each push.
     Without a flag, the current value stays.
4. Run the audit again with the chosen flags. Show the planned changes.
5. Only after the user agrees, run the same command with `--apply`. The script
   applies the changes and audits again. Expect no `diff` lines.
6. The script does not write files in the repository. For each of these
   `diff` lines, offer to copy the asset, commit it, and run the audit again:
   - `pr template missing`: copy `assets/pull_request_template.md` to
     `.github/pull_request_template.md`.
   - `pr-body workflow missing`: copy `assets/pr-body.yml` to
     `.github/workflows/pr-body.yml`. Its `pr-body` job checks that each
     template section has text.
   - `pr-title workflow missing` (only with release-please): copy
     `assets/pr-title.yml` to `.github/workflows/pr-title.yml`.
7. The `pr-body` and `conventional-title` jobs run only on pull requests. When
   their workflows exist and the ruleset has a PR rule or the admin bypass,
   the script adds them to the required checks. Without either, they would
   block each direct push, so the script does not add them.

## What the script sets

- Squash merge only, with the PR title and the commit details as the squash
  commit message.
- Auto-merge on.
- Delete the head branch after a merge.
- One ruleset for the default branch: restrict deletions, block force pushes,
  require linear history, and the chosen status checks and PR rule. Each
  required check must come from GitHub Actions, not from any source. Other
  rules in an existing ruleset stay.
- The PR template and the `pr-body` workflow are present (audit only).
- With release-please: GitHub Actions can create pull requests, so
  release-please can open its release PR.
