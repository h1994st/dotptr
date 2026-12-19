---
name: repo-init
description: Use when you set up a repository to follow the owner's conventions, or to update the conventions block in AGENTS.md. Asks which parts to configure, writes the block with a script, makes CLAUDE.md import AGENTS.md, and continues with github-repo-setup for a GitHub repository.
---

# Repository init

`AGENTS.md` holds all project instructions. `CLAUDE.md` contains only
`@AGENTS.md`, so Claude Code reads the same text.

## Steps

1. Find the GitHub repository:
   `gh repo view --json nameWithOwner,visibility`. If the command fails, the
   repository has no GitHub remote.
2. Ask the user which parts to configure. Use the question tool of the agent
   (`AskUserQuestion` in Claude Code, `request_user_input` in Codex) with one
   multi-select question. Without a question tool, ask in a short list. The
   options are:
   - **Project rules:** the conventions block in `AGENTS.md`, and `CLAUDE.md`
     that imports it.
   - **Pre-commit hooks:** the dotptr Git hooks for the commit message, the
     branch name, and `just lint`.
   - **GitHub repository:** merge settings, the ruleset, and the PR checks.
     Show this option only when the repository has a GitHub remote.
3. Do only the parts that the user selects, in the sequence that follows.

### Project rules

1. Run `scripts/sync-conventions.sh [REPO_DIR]` from this skill directory, or
   use its full path. Without `REPO_DIR`, it uses the Git root of the current
   directory.
2. The script moves the text of `CLAUDE.md` into `AGENTS.md`, before the
   block. Then `CLAUDE.md` contains only `@AGENTS.md`. When the script prints
   `moved CLAUDE.md text to AGENTS.md`, tell the user.
3. Show the user the result (`git diff -- AGENTS.md CLAUDE.md`).
4. Tell the user that the block also turns on the formatter and lint hooks of
   the `development` plugin in this repository.

### Pre-commit hooks

1. Run `scripts/setup-pre-commit.sh [REPO_DIR]`. It adds the dotptr Git hooks
   with the pre-commit framework, and installs them. If the repository already
   has a `.pre-commit-config.yaml` without dotptr, show the user the entry
   that the script prints. Add the entry only after the user agrees.
2. If the repository has a `Brewfile`, run `brew bundle add pre-commit`.

### GitHub repository

Use the `github-repo-setup` skill now. Do not ask again whether to start it.

## Rules

- Write all project instructions in `AGENTS.md`. Do not add text to
  `CLAUDE.md`.
- Do not edit the text between `<!-- dotptr:conventions -->` and
  `<!-- /dotptr:conventions -->` by hand. The script replaces it each time.
  Change `rules.md` in the plugin instead, then run the script again.
- Text outside the block belongs to the repository. The script keeps it.
- Run the script again to update a repository to the latest rules.
