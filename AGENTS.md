# dotptr

Dotfiles for the agent era: personal skills, plugins, and a plugin marketplace.

## Layout

- `.claude-plugin/marketplace.json`: the marketplace. Claude Code, Codex, and
  `npx skills` read it.
- `plugins/<name>/`: local plugins, by capability, not by agent.
- `package.json`: Pi package metadata only.

## Add a local plugin

1. Make `plugins/<name>/` with `.claude-plugin/plugin.json` (`"version":
"0.1.0"`) and `skills/<skill>/SKILL.md`.
2. Add an entry with `"source": "./plugins/<name>"` to the marketplace.
3. Add the plugin to `release-please-config.json` as a package. Copy the
   `plugins/development` entry and change `component`. Do not change versions
   by hand: release-please does it.
4. Put deterministic skill steps in a script in `skills/<skill>/scripts/`, with
   a test in `plugins/<name>/tests/<script>.test.sh`.

## Add an external plugin

Add a marketplace entry with a `git-subdir` source. Do not copy the plugin.
Do not use the `github` source type, because Codex skips it.

## Checks

Run `just lint test smoke` before you push. Run `pre-commit install` once after
you clone. The hooks in `.pre-commit-config.yaml` run the scripts of this tree.

<!-- dotptr:conventions -->

## Conventions

Follow these rules. A rule that names a skill has more detail in that skill.

- Write all project instructions for agents in `AGENTS.md`, for Claude Code
  too. `CLAUDE.md` contains only `@AGENTS.md`. Do not add text to `CLAUDE.md`.
- Commits use Conventional Commits. Keep the body empty, or write one or two
  short sentences when necessary. Git hooks (pre-commit) check each commit
  message and each pushed branch name. Do not skip them with `--no-verify`.
- Branch names use Conventional Branch, for example `feat/add-parser`.
- A PR title uses Conventional Commits. The PR body follows the PR template:
  Problem, Changes, and Test, each short. Do not repeat the technical detail of
  the diff. CI checks the title and the body.
- Merge only with squash merge. The squash commit uses the PR title, so the
  title must be a valid Conventional Commit.
- Releases use release-please. Rust projects also use cargo-dist. Do not
  change versions by hand.
- Write documentation, commit messages, and PR text in ASD-STE100. Use the
  `technical-writing` skill.
- Change dependencies only with tools: `brew bundle add` or `brew bundle remove`
  for the `Brewfile`, `uv add` or `uv remove`, `cargo add` or `cargo remove`. Do
  not edit these manifests or lockfiles by hand. Use the `project-tooling`
  skill.
- Use a `justfile` to run commands. Install `just` with Homebrew.
- Hooks format each file that you edit: `cargo fmt`, `ruff`, and `prettier`
  for JSON, YAML, and Markdown. `just lint` runs the linters, for example
  `cargo clippy` and `ty`.
- For GitHub merge settings and branch rules, use the `github-repo-setup`
  skill.

<!-- /dotptr:conventions -->
