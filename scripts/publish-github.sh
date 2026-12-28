#!/usr/bin/env bash
set -e

PKGVER=$(grep -E '^pkgver=' PKGBUILD | cut -d'=' -f2)
PKGREL=$(grep -E '^pkgrel=' PKGBUILD | cut -d'=' -f2)
DEFAULT_MSG="Bump version to ${PKGVER}-${PKGREL}"

MSG="${1:-$DEFAULT_MSG}"

git add .

git commit -m "$MSG"
git push aur master
