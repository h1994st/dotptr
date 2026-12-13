<p align="center">
  <img src="assets/dotptr.svg" alt="dotptr icon" width="128" height="128">
</p>

<h1 align="center">dotptr</h1>

<p align="center">
  <strong>Dotfiles for the agent era.</strong><br>
  Agents come and go. Workflows stay.
</p>

<p align="center">
  <a href="https://github.com/h1994st/dotptr/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/h1994st/dotptr/ci.yml?branch=main&label=CI" alt="CI status"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/h1994st/dotptr" alt="MIT license"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Claude%20Code-marketplace-d97757" alt="Claude Code marketplace">
  <img src="https://img.shields.io/badge/Codex-marketplace-000000" alt="Codex marketplace">
  <img src="https://img.shields.io/badge/Pi-package-4b5563" alt="Pi package">
</p>

dotptr is a personal collection of skills, plugins, and agent configuration. It
is also a plugin marketplace for local plugins and for plugins in other
repositories.

## Philosophy

- Agents are runtimes that you can replace. Workflows, knowledge, and tools are
  the assets that you keep.
- Each capability has one source of truth.
- Use existing standards and the native distribution of each agent. Do not add
  a custom installer, DSL, or abstraction layer.
- A capability for one project stays in that project. A general capability
  lives here.
- Distribution is central. Each plugin keeps its own repository, owner,
  versions, tests, and releases.

## Layout

```text
.claude-plugin/marketplace.json   The marketplace (Claude Code, Codex, npx skills)
plugins/<name>/                   Local plugins, by capability
package.json                      Pi package metadata
```

## Plugins

| Plugin        | Version                                                                                                                                                                                                                                                                                                  | Source                                                                    | Contents                                                 |
| ------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- | -------------------------------------------------------- |
| `development` | [![development version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fh1994st%2Fdotptr%2Fmain%2Fplugins%2Fdevelopment%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version)](plugins/development/.claude-plugin/plugin.json)                         | [`plugins/development`](plugins/development)                              | Conventions: skills, a mod, and formatter and lint hooks |
| `rllvm`       | [![rllvm version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fh1994st%2Frllvm%2Fmain%2Fplugins%2Frllvm%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version)](https://github.com/h1994st/rllvm/blob/main/plugins/rllvm/.claude-plugin/plugin.json) | [h1994st/rllvm](https://github.com/h1994st/rllvm/tree/main/plugins/rllvm) | Capture and query LLVM bitcode                           |

## Install

Claude Code:

```text
/plugin marketplace add h1994st/dotptr
/plugin install development@dotptr
/plugin install rllvm@dotptr
```

Codex:

```bash
codex plugin marketplace add h1994st/dotptr
codex plugin add development@dotptr
```

Pi (skills only):

```bash
pi install git:github.com/h1994st/dotptr
```

Other agents, for example DeepSeek Harness (skills only):

```bash
npx skills add h1994st/dotptr
```

## Git hooks

dotptr publishes its checks as [pre-commit](https://pre-commit.com/) hooks:

| Hook id                   | Stage        | Check                                         |
| ------------------------- | ------------ | --------------------------------------------- |
| `conventional-commit-msg` | `commit-msg` | Conventional Commits, and a short body        |
| `conventional-branch`     | `pre-push`   | Conventional Branch name                      |
| `just-lint`               | `pre-commit` | `just lint`, when the justfile has the recipe |

The `repo-init` skill adds them. To add them by hand, put this in
`.pre-commit-config.yaml`, then run `pre-commit install`:

```yaml
default_install_hook_types: [pre-commit, commit-msg, pre-push]
repos:
  - repo: https://github.com/h1994st/dotptr
    rev: <commit or tag>
    hooks:
      - id: conventional-commit-msg
      - id: conventional-branch
      - id: just-lint
```

Run `pre-commit autoupdate` to move to the latest dotptr version.

Git hooks run only in a clone where `pre-commit install` ran, and
`git commit --no-verify` skips them. CI runs the same checks:
`check-conventions.sh commits <range>` for the commit messages, the PR title
workflow for squash merges, and the PR body workflow for the PR template.

## Update

- Claude Code: `/plugin marketplace update dotptr`, then
  `/plugin update <plugin>@dotptr`.
- Codex: `codex plugin marketplace upgrade dotptr`.
- release-please releases each local plugin on its own, with a tag such as
  `development-v0.1.0`. Users get a new plugin version when its release PR is
  merged.
- An external plugin follows the `ref` in its marketplace entry. Add a `sha`
  to pin it.

## Add a local plugin

1. Make `plugins/<name>/.claude-plugin/plugin.json` with `"version": "0.1.0"`.
2. Add skills in `plugins/<name>/skills/<skill>/SKILL.md`. The skill `name`
   must be the same as its directory name.
3. Put deterministic skill steps in a script in the skill directory. Add a
   test in `plugins/<name>/tests/`.
4. Add an entry to `.claude-plugin/marketplace.json`:

   ```json
   { "name": "<name>", "source": "./plugins/<name>", "description": "..." }
   ```

5. Add the plugin to `release-please-config.json`, as `plugins/development`.
6. Run `just lint test smoke`.

## Add an external plugin

Keep the plugin in its own repository. Add an entry with a `git-subdir` source:

```json
{
  "name": "rllvm",
  "source": {
    "source": "git-subdir",
    "url": "https://github.com/h1994st/rllvm.git",
    "path": "plugins/rllvm",
    "ref": "main"
  },
  "description": "..."
}
```

Do not use the `github` source type. Codex does not read it.

## Compatibility

| Agent                 | Marketplace | Skills | Hooks      | Mod | rllvm          |
| --------------------- | ----------- | ------ | ---------- | --- | -------------- |
| Claude Code           | Yes         | Yes    | Yes        | Yes | Yes            |
| Codex                 | Yes         | Yes    | Not tested | No  | Skills and MCP |
| Pi                    | No          | Yes    | No         | No  | No             |
| `npx skills` (others) | No          | Yes    | No         | No  | No             |

Verified on 2026-12-02:

- Claude Code 2.1.334: the marketplace adds from GitHub, and both plugins
  install. `rllvm@rllvm` still installs from its own marketplace. In a live
  session, the mod adds the conventions, and the format hook formats an edited
  file. CI runs the same install test.
- Codex 0.173.0: the marketplace adds from GitHub, and both plugins install,
  also rllvm through `git-subdir`. Skills, hooks, and MCP in a live session
  are not tested. CI runs the same install test.
- Pi 0.73.1: `pi install` clones the package and `pi list` shows it. The skill
  load in a live session is not tested.
- `npx skills`: it lists the five `development` skills. An installed
  `repo-init` has its `rules.md` and script, and the script works.

## Known limits

- The mods and the rllvm hooks work only in Claude Code.
- Codex does not load subagents or mods. It changes commands into skills.
- Pi and `npx skills` get only the skills of local plugins. To get the rllvm
  skills, run `npx skills add h1994st/rllvm`.
- CI tests only the marketplace and the plugin install in Codex. It does not
  test Codex in a live session.
- Codex updates of local plugins are not tested.
- release-please updates an open release PR only when its release notes
  change. After a commit that is not in the notes (for example `chore`, `ci`,
  or `docs`), the PR stays on the older `main`. If the PR needs that commit,
  for example to pass CI, run `gh pr update-branch <number> --rebase`.

## Development

Install the tools with `brew bundle install`, then run `just lint test smoke`.

## License

[MIT](LICENSE)
