#!/bin/sh
# Fen's real code on a real window: a small app made for it (Fixture/App.swift), with real Accessibility, clicks, drags and keys.
# It takes about a minute, and the window comes to the front. Keep your hands off the mouse. It asks macOS for no permission, and leaves with
#   0 passed, 1 failed, 77 skipped (no Accessibility for this Terminal, locked, or someone is using the Mac)
#   ./scripts/live-test.sh [--now]    --now doesn't wait for the Mac to be idle
set -e
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swiftc -parse-as-library -target arm64-apple-macosx15.0 Fixture/App.swift -o "$work/fen-fixture"
swiftc -O -parse-as-library -target arm64-apple-macosx15.0 -D SNAP Sources/*.swift Tests/Kit.swift Live/Main.swift -o "$work/fen-live"
"$work/fen-live" "$work/fen-fixture" "$@"
