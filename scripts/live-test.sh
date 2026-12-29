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
# The same app again, saying what TextEdit says about itself: that it edits plain text files.
doc="$work/Fen Fixture.app/Contents"; mkdir -p "$doc/MacOS"; cp "$work/fen-fixture" "$doc/MacOS/fen-fixture"
cat > "$doc/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>local.fen.fixture</string><key>CFBundleExecutable</key><string>fen-fixture</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDocumentTypes</key><array><dict><key>CFBundleTypeRole</key><string>Editor</string><key>LSItemContentTypes</key><array><string>public.plain-text</string></array></dict></array></dict></plist>
P
swiftc -O -parse-as-library -target arm64-apple-macosx15.0 -D SNAP Sources/*.swift Tests/Kit.swift Live/Main.swift -o "$work/fen-live"
# And once more, saying what Terminal says: that it runs commands.
cp -R "$work/Fen Fixture.app" "$work/Fen Shell.app"; plutil -replace CFBundleDocumentTypes -json '[{"CFBundleTypeRole":"Shell","LSItemContentTypes":["public.unix-executable"]}]' "$work/Fen Shell.app/Contents/Info.plist"; plutil -replace CFBundleIdentifier -string local.fen.shell "$work/Fen Shell.app/Contents/Info.plist"
"$work/fen-live" "$work/fen-fixture" "$doc/MacOS/fen-fixture" "$work/Fen Shell.app/Contents/MacOS/fen-fixture" "$@"
