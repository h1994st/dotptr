---
name: git-workflow
description: Use when you write a commit message, name a branch, open or title a pull request, or merge. Checks the text with a script against Conventional Commits, Conventional Branch, and the squash-merge workflow.
---

# Git workflow

## Check before you act

In a repository with the dotptr pre-commit hooks, Git runs these checks on each
commit and push. Do not skip the hooks with `--no-verify`. When a hook fails,
fix the text and try again.

Without the hooks, run the check script before each action. When it fails, fix
the text and run it again. Do not continue until it passes.

| Action            | Command                                                                        |
| ----------------- | ------------------------------------------------------------------------------ |
| Commit            | Write the message to a file, then `scripts/check-conventions.sh commit <file>` |
| Create a branch   | `scripts/check-conventions.sh branch <name>`                                   |
| Open or edit a PR | `scripts/check-conventions.sh pr-title "<title>"`                              |

Run the script from this skill directory, or use its full path.

## Commits

- Use Conventional Commits: `<type>[(scope)][!]: <description>`.
- Types: `feat`, `fix`, `perf`, `refactor`, `docs`, `test`, `build`, `ci`,
  `chore`, `style`, `revert`.
- The subject has 59 characters or fewer and no period at the end.
- One subject is one change. Two changes joined with a comma are two commits.
- Keep the body empty. Write one or two short sentences only when the subject
  cannot explain the reason. The squash merge builds its body from the commit
  subjects, so a long body repeats them.
- A `BREAKING CHANGE:` footer is allowed. It is not part of the body.

## Branches

- Use Conventional Branch: `<prefix>/<description>`, in lowercase, with `-`
  between words.
- Prefixes: `feat/`, `fix/`, `chore/`, `docs/`, `hotfix/`, `release/`
  (`feature/` and `bugfix/` are also valid).
- Example: `feat/add-parser`, `fix/null-config`, `release/v1.2.0`.

## Pull requests

- The PR title is a Conventional Commit subject. The squash commit uses it.
- The body follows the PR template: `## Problem`, `## Changes`, and `## Test`,
  each with one or two short sentences. Remove the template comments. Do not
  repeat the technical detail of the diff. The `pr-body` check fails when a
  section is missing or empty.
- Do not hard-wrap the PR body.

## Merge and release

- Merge only with squash merge.
- When the repository uses release-please, the versions come from the commit
  types. Do not change a version by hand.
