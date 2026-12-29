#!/bin/sh
# Shows Fen's pointer, words and questions in a window of its own, on a made-up mail app. Nothing outside that window is read or clicked,
# and no model, network or microphone is used. Close it with its red button, Esc or Command Q. Fen itself isn't built, changed or needed.
#   ./scripts/preview.sh
set -e
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swiftc -parse-as-library -target arm64-apple-macosx15.0 -D SNAP -D TESTS Sources/*.swift Tests/Kit.swift Preview/*.swift -o "$work/fen-preview"
"$work/fen-preview" "$@"
