#!/bin/sh
# Runs the tests: Fen's real code against pretend windows. Nothing on this Mac is read, clicked or typed into, and no model is called.
#   ./scripts/test.sh
set -e
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swiftc -parse-as-library -target arm64-apple-macosx15.0 -D SNAP -D TESTS Sources/*.swift Tests/*.swift -o "$work/fen-tests"
"$work/fen-tests"
