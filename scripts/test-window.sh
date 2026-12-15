#!/usr/bin/env bash
# Exercise the packaged binary on a private bus and display. No desktop writes.
set -euo pipefail
bin=$(realpath "${1:-build/bin/ryomanager}")
home=$(mktemp -d)
trap 'rm -rf "$home"' EXIT
mkdir -m700 "$home/runtime"
for design in lithic material adwaita fluent; do
  echo "Checking native window in $design"
  env -i PATH="$PATH" HOME="$home" XDG_RUNTIME_DIR="$home/runtime" \
      QT_QPA_PLATFORM=offscreen LITHIC_DESIGN="$design" \
      timeout 35s dbus-run-session -- bash -eu -c '
    "$1" >"$HOME/window.log" 2>&1 &
    pid=$!
    trap "kill -CONT $pid 2>/dev/null || true; kill $pid 2>/dev/null || true; cat \"\$HOME/window.log\"" EXIT
    for page in system performance processes history connections files services startup \
                storage/apps storage/folders storage/drives power about system; do
      kill -0 "$pid"
      dbus-send --session --print-reply --dest=dev.ryoku.ryomanager /Manager \
        dev.ryoku.ryomanager.openPage "string:$page" >/dev/null 2>&1 ||
        { sleep 1; dbus-send --session --print-reply --dest=dev.ryoku.ryomanager /Manager \
          dev.ryoku.ryomanager.openPage "string:$page" >/dev/null; }
      sleep 0.12
    done
    # The second invocation must leave the request with a busy instance
    # without waiting for it to render or starting another window.
    kill -STOP "$pid"
    timeout 4s "$1" --page storage/apps
    kill -CONT "$pid"
    dbus-send --session --print-reply --dest=dev.ryoku.ryomanager /Manager \
      dev.ryoku.ryomanager.openPage string:system >/dev/null
    kill -0 "$pid"
    if grep -Eq "qrc:/|QQmlApplicationEngine failed|ReferenceError|TypeError" "$HOME/window.log"; then exit 1; fi
  ' bash "$bin"
done
