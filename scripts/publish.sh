#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

if [ "$(git branch --show-current)" != "main" ]; then
    echo "error: must be on main" >&2
    exit 1
fi

echo "==> Pushing to GitHub (origin)"
./scripts/publish-github.sh "$@"

echo "==> Publishing to AUR"
./scripts/publish-aur.sh "$@"