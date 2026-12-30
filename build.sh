#!/bin/sh
# Builds Fen.app next to this script.
set -e
cd "$(dirname "$0")"
[ "$(uname -m)" = arm64 ] || { echo "Fen needs a Mac with Apple silicon (M1 or later)."; exit 1; }
xcode-select -p >/dev/null 2>&1 || { echo "First install Apple’s command line tools: xcode-select --install"; exit 1; }
mkdir -p Fen.app/Contents/MacOS Fen.app/Contents/Resources
cp Resources/AppIcon.icns LICENSE NOTICE Fen.app/Contents/Resources/
swiftc -O -parse-as-library -target arm64-apple-macosx15.0 Sources/*.swift -o Fen.app/Contents/MacOS/Fen
cat > Fen.app/Contents/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<!-- The ID stays as it was: macOS ties permissions and settings to it. -->
<key>CFBundleIdentifier</key><string>local.dot</string>
<key>CFBundleName</key><string>Fen</string>
<key>CFBundleExecutable</key><string>Fen</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.9.12</string>
<key>CFBundleVersion</key><string>13</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>NSHumanReadableCopyright</key><string>© 2026 0xAdityaSingh. MIT license.</string>
<key>NSMicrophoneUsageDescription</key><string>So you can talk to your assistant. It listens only after you start it.</string>
<key>NSSpeechRecognitionUsageDescription</key><string>To turn what you say into text on this Mac.</string>
<key>NSAppleEventsUsageDescription</key><string>To control the apps you ask it to use.</string>
<key>NSDesktopFolderUsageDescription</key><string>To find and open what you ask for.</string>
<key>NSDocumentsFolderUsageDescription</key><string>To find and open what you ask for.</string>
<key>NSDownloadsFolderUsageDescription</key><string>To find and open what you ask for.</string>
<key>LSUIElement</key><true/>
<key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
</dict></plist>
P
# codesign only finds keys on the keychain search list, so add ours for a moment, then put the list back.
id="$(sh scripts/sign.sh)"
old="$(security list-keychains -d user | sed 's/^ *"//; s/"$//')"
lists() { printf '%s\n' "$1" | tr '\n' '\0' | xargs -0 security list-keychains -d user -s; }
trap 'lists "$old"' EXIT
lists "$old
$HOME/Library/Keychains/dot-signing.keychain-db"
codesign --force --sign "$id" --keychain "$HOME/Library/Keychains/dot-signing.keychain-db" Fen.app
Fen.app/Contents/MacOS/Fen --check
echo "Built Fen.app"
