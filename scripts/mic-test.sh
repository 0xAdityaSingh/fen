#!/bin/sh
# Opens and closes the real microphone hundreds of times with Fen's own code, to see that it never crashes. Nothing it hears is kept.
# It asks macOS for no permission, and leaves with 77 if the microphone isn't allowed for this Terminal.
#   ./scripts/mic-test.sh [times] [seconds for each long listen]
set -e
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
say -o "$work/said.wav" --data-format=LEF32@22050 "Scroll down please"
swiftc -O -parse-as-library -target arm64-apple-macosx15.0 -D SNAP Sources/*.swift Live/Mic/Main.swift -o "$work/mic-test"
"$work/mic-test" "${1:-300}" "${2:-20}" "$work/said.wav"
