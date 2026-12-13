# List the recipes.
default:
    @just --list

# Format all files.
fmt:
    prettier --write .

# Validate the manifests and check the format.
lint:
    claude plugin validate . --strict
    for p in plugins/*/; do claude plugin validate "$p" --strict || exit 1; done
    cmp plugins/development/skills/github-repo-setup/assets/pr-title.yml .github/workflows/pr-title.yml
    cmp plugins/development/skills/github-repo-setup/assets/pr-body.yml .github/workflows/pr-body.yml
    cmp plugins/development/skills/github-repo-setup/assets/pull_request_template.md .github/pull_request_template.md
    prettier --check .
    find plugins -name "*.sh" -exec shellcheck -x {} +

# Run the tests.
test:
    for t in plugins/*/tests/*.test.sh; do bash "$t" || exit 1; done
    for p in plugins/*/; do [ ! -f "$p/hooks/hooks.json" ] || claude plugin test "$p" || exit 1; done

# Install the plugins from this marketplace into each agent.
smoke: smoke-claude smoke-codex

# Install the plugins from this marketplace into a temporary Claude Code config.
smoke-claude:
    #!/usr/bin/env bash
    set -euo pipefail
    export CLAUDE_CONFIG_DIR="$(mktemp -d)"
    trap 'rm -rf "$CLAUDE_CONFIG_DIR"' EXIT
    claude plugin marketplace add ./ --json
    claude plugin install development@dotptr --json -y
    claude plugin install rllvm@dotptr --json -y

# Install the plugins from this marketplace into a temporary Codex home.
smoke-codex:
    #!/usr/bin/env bash
    set -euo pipefail
    export CODEX_HOME="$(mktemp -d)"
    trap 'rm -rf "$CODEX_HOME"' EXIT
    codex plugin marketplace add ./
    codex plugin add development@dotptr --json
    codex plugin add rllvm@dotptr --json
