# development

Personal engineering conventions for coding agents.

## Contents

- **Skills:** `git-workflow`, `technical-writing`, `project-tooling`,
  `repo-init`, and `github-repo-setup`. The skills work in all agents that
  read Agent Skills.
- **Mod (Claude Code only):** adds the short conventions to the system prompt
  of each session.
- **Hooks:** format each edited file, and run `just lint` at the end of a turn.

## Requirements

The hooks need `jq` and `git`. Each formatter runs only when it is installed:
`cargo`, `uv` (in a project with `uv.lock`), and `prettier`.

## Install

```text
/plugin marketplace add h1994st/dotptr
/plugin install development@dotptr
```

## Use the conventions in a repository

Run the `repo-init` skill. It writes the conventions block into `AGENTS.md`,
links `CLAUDE.md` to it, and installs the dotptr Git hooks with pre-commit. The
Claude Code hooks act only in a repository with the block.

## Turn the plugin off in one repository

Add this to `.claude/settings.local.json` in that repository:

```json
{ "enabledPlugins": { "development@dotptr": false } }
```
