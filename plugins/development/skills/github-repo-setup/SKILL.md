---
name: github-repo-setup
description: Use when you inspect or set up a GitHub repository's merge settings, auto-merge, default-branch ruleset, or PR title check. Audits with a gh script and applies the changes only after the user agrees.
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
     name of a job that runs on pull requests and pushes.
   - **Admin bypass?** (`--admin-bypass` or `--no-admin-bypass`). Explain the
     trade-off: with required checks and no PR rule, the admin needs the
     bypass to push to `main`. Then the checks do not block the admin's
     pushes. CI still runs after each push.
     Without a flag, the current value stays.
4. Run the audit again with the chosen flags. Show the planned changes.
5. Only after the user agrees, run the same command with `--apply`. The script
   applies the changes and audits again. Expect no `diff` lines.
6. If the audit shows `diff pr-title workflow missing -> present`, the
   repository uses release-please without a PR title check. Offer to copy
   `assets/pr-title.yml` to `.github/workflows/pr-title.yml`. The
   `conventional-title` job runs only on pull requests. Make it a required
   check only when the repository requires pull requests. Then pass all the
   current checks and the new one, because `--check` replaces the list:
   `--require-pr --check <current>... --check conventional-title`.

## What the script sets

- Squash merge only, with the PR title and the commit details as the squash
  commit message.
- Auto-merge on.
- One ruleset for the default branch: restrict deletions, block force pushes,
  require linear history, and the chosen status checks and PR rule. Other
  rules in an existing ruleset stay.
- With release-please: GitHub Actions can create pull requests, so
  release-please can open its release PR.
