#!/usr/bin/env bash
# Build the release files of HEAD into OUT: the source archive with the built
# frontend and vendored modules, the Arch package, and their checksums.
#
#   release-build.sh VERSION OUT
set -euo pipefail

version=${1:?version} out=${2:?output directory}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "unexpected version $version" >&2; exit 1; }
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mkdir -p "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

name=ryomanager-$version
mkdir "$work/src" "$work/arch"
git -C "$root" archive --prefix="$name/" HEAD | tar -xf - -C "$work/src"
(
  cd "$work/src/$name"
  npm --prefix frontend version --no-git-tag-version --allow-same-version "$version" >/dev/null
  npm --prefix frontend ci --no-audit --no-fund
  npm --prefix frontend run check
  npm --prefix frontend test
  npm --prefix frontend run build
  go mod vendor
  GOFLAGS=-mod=vendor go vet ./...
  GOFLAGS=-mod=vendor go test ./...
  rm -rf frontend/node_modules
)
tar --sort=name --owner=0 --group=0 --numeric-owner -C "$work/src" -cf - "$name" | gzip -n > "$out/$name.tar.gz"

cp "$root/packaging/arch/PKGBUILD" "$out/$name.tar.gz" "$work/arch/"
(cd "$work/arch" && RYOMANAGER_VERSION=$version PKGDEST=$out makepkg --nodeps --noconfirm)
package=$name-1-x86_64.pkg.tar.zst
[[ -f $out/$package ]] || { echo "makepkg did not produce $package" >&2; exit 1; }
cd "$out"
for file in "$package" "$name.tar.gz"; do sha256sum "$file" > "$file.sha256"; done
