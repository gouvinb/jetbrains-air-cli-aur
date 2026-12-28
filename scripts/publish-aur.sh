#!/usr/bin/env bash
set -euo pipefail

repo=$(git rev-parse --show-toplevel)
cd "$repo"

FILES=(PKGBUILD .SRCINFO LICENSE)
pkgver=$(sed -n 's/^pkgver=//p' PKGBUILD)
pkgrel=$(sed -n 's/^pkgrel=//p' PKGBUILD)
msg="${1:-Bump version to ${pkgver}-${pkgrel}}"

# .SRCINFO doit correspondre au PKGBUILD
if ! makepkg --printsrcinfo | cmp -s - .SRCINFO; then
    echo "error: .SRCINFO is outdated, run: makepkg --printsrcinfo > .SRCINFO" >&2
    exit 1
fi

# Récupère l'historique AUR (échoue si le paquet n'existe pas encore)
git fetch aur || echo "warning: aur fetch failed (first publish?)" >&2
parent=$(git rev-parse --verify -q refs/remotes/aur/master || true)

# Index temporaire : uniquement les fichiers whitelistés
tmp_index=$(mktemp -u)
trap 'rm -f "$tmp_index"' EXIT
export GIT_INDEX_FILE="$tmp_index"

git read-tree --empty
for f in "${FILES[@]}"; do
    blob=$(git hash-object -w -- "$f")
    git update-index --add --cacheinfo "100644,${blob},${f}"
done
tree=$(git write-tree)

if [ -n "$parent" ] && [ "$tree" = "$(git rev-parse "${parent}^{tree}")" ]; then
    echo "nothing to publish: AUR already up to date"
    exit 0
fi

if [ -n "$parent" ]; then
    commit=$(git commit-tree "$tree" -p "$parent" -m "$msg")
else
    commit=$(git commit-tree "$tree" -m "$msg")
fi

unset GIT_INDEX_FILE
git push aur "${commit}:refs/heads/master"
echo "published ${pkgver}-${pkgrel} to aur"