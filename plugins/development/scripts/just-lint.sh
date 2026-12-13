#!/usr/bin/env bash
# The just-lint pre-commit hook: run `just lint` when the justfile in the
# current directory has a `lint` recipe. Do nothing otherwise.
set -euo pipefail

[[ -f justfile || -f Justfile || -f .justfile ]] || exit 0
command -v just >/dev/null || exit 0
grep -qxF lint <<<"$(just --summary 2>/dev/null | tr ' ' '\n')" || exit 0
exec just lint
