---
name: project-tooling
description: Use when you add, remove, or update a dependency (Homebrew, uv, or cargo), or when you add or run project commands with just. Use tools to change manifests, never manual edits.
---

# Project tooling

## Dependencies

Change dependencies only with the tool of the manifest. Do not edit a manifest
or a lockfile by hand.

| Manifest         | Add                      | Remove                      |
| ---------------- | ------------------------ | --------------------------- |
| `Brewfile`       | `brew bundle add <name>` | `brew bundle remove <name>` |
| `pyproject.toml` | `uv add <name>`          | `uv remove <name>`          |
| `Cargo.toml`     | `cargo add <name>`       | `cargo remove <name>`       |

- Use `brew bundle add --cask <name>` for a cask.
- Use `uv add --dev <name>` for a development tool, for example `ruff` or `ty`.
- Use `cargo add --dev <name>` for a test dependency.
- Install the Homebrew dependencies with `brew bundle install`.
- Run Python with `uv run`, not with `python` or `python3`.

## Commands

- Use a `justfile` as the command runner. Install `just` with
  `brew bundle add just`.
- Use these recipe names when they apply: `fmt` (format), `lint` (linters and
  format checks), `test` (tests).
- Put the commands of the CI in `just` recipes. Then the CI and your machine run
  the same commands.

## Formatters and linters

- The plugin hooks format each file that you edit: `cargo fmt` for Rust,
  `ruff format` and `ruff check --fix` for Python (only in a project with
  `uv.lock`, through `uv run --no-sync`), and `prettier` for JSON,
  YAML, and Markdown.
- At the end of a turn with edits, the hooks run `just lint`. Put the slow
  linters there, for example `cargo clippy --all-targets -- -D warnings` and
  `uv run ty check`.
- The hooks act only in a repository with the conventions block in `AGENTS.md`.
  Use the `repo-init` skill to add the block.
