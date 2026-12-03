---
name: repo-init
description: Use when you set up a repository to follow the owner's conventions, or to update the conventions block in AGENTS.md. Writes the block with a script and links CLAUDE.md to AGENTS.md.
---

# Repository init

1. Run `scripts/sync-conventions.sh [REPO_DIR]` from this skill directory, or
   use its full path. Without `REPO_DIR`, it uses the Git root of the current
   directory.
2. Show the user the result (`git diff -- AGENTS.md CLAUDE.md`).
3. Tell the user that the block also turns on the formatter and lint hooks of
   the `development` plugin in this repository.
4. Run `scripts/setup-pre-commit.sh [REPO_DIR]`. It adds the dotptr Git hooks
   (commit message, branch name, and `just lint`) with the pre-commit
   framework, and installs them. If the repository already has a
   `.pre-commit-config.yaml` without dotptr, show the user the entry that the
   script prints, and add it only after the user agrees.
5. If the repository has a `Brewfile`, run `brew bundle add pre-commit`.
6. Offer the `github-repo-setup` skill as the next step.

## Rules

- Do not edit the text between `<!-- dotptr:conventions -->` and
  `<!-- /dotptr:conventions -->` by hand. The script replaces it each time.
  Change `rules.md` in the plugin instead, then run the script again.
- Text outside the block belongs to the repository. The script keeps it.
- Run the script again to update a repository to the latest rules.
