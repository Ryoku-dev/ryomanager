#!/usr/bin/env bash
# Build the release files of HEAD into OUT: the source archive with native
# UI sources and vendored modules, the Arch package, and their checksums.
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
  printf '%s\n' "$version" > VERSION
  go mod vendor
  make generate
  GOFLAGS=-mod=vendor go vet ./...
  GOFLAGS=-mod=vendor make test
  rm bridge_generated.moc resources_generated.cpp
)
tar --sort=name --owner=0 --group=0 --numeric-owner -C "$work/src" -cf - "$name" | gzip -n > "$out/$name.tar.gz"

cp "$root/packaging/arch/PKGBUILD" "$out/$name.tar.gz" "$work/arch/"
(cd "$work/arch" && RYOMANAGER_VERSION=$version PKGDEST=$out makepkg --nodeps --noconfirm)
package=$name-1-x86_64.pkg.tar.zst
[[ -f $out/$package ]] || { echo "makepkg did not produce $package" >&2; exit 1; }
bsdtar -xf "$out/$package" -C "$work" usr/bin/ryomanager
"$root/scripts/test-window.sh" "$work/usr/bin/ryomanager"
cd "$out"
for file in "$package" "$name.tar.gz"; do sha256sum "$file" > "$file.sha256"; done
