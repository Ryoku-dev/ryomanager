#!/usr/bin/env bash
# The version this commit releases as: frontend/package.json's own, or the next
# free patch after it once that version is taken. Stable and unstable releases
# share one count, so moving between channels never offers an older build.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
declared=$(node -p 'require("./frontend/package.json").version')
[[ $declared =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "unexpected version $declared" >&2; exit 1; }
line=${declared%.*}
last=$(git tag -l "v$line.*" | sed -n "s/^v${line//./\\.}\.\([0-9]\+\)$/\1/p" | sort -n | tail -1)
patch=${declared##*.}
if [[ -n $last ]] && ((last >= patch)); then patch=$((last + 1)); fi
printf '%s.%s\n' "$line" "$patch"
