#!/bin/sh
# Makes Fen.dmg, ready to share.
#   ./scripts/release.sh
# Without an Apple Developer account, macOS warns people who download it. With one, it opens normally:
#   SIGN="Developer ID Application: Your Name (TEAMID)" NOTARY=fen ./scripts/release.sh
# where "fen" was saved once with: xcrun notarytool store-credentials fen
set -e
cd "$(dirname "$0")/.."
./build.sh
work="$(mktemp -d)"; at="$work/mount"
trap 'hdiutil detach "$at" -quiet 2>/dev/null || true; rm -rf "$work"' EXIT
mkdir "$work/in" "$at"
ditto Fen.app "$work/in/Fen.app"
if [ -n "$SIGN" ]; then
  codesign --force --options runtime --timestamp --entitlements scripts/entitlements.plist --sign "$SIGN" "$work/in/Fen.app"
fi
ln -s /Applications "$work/in/Applications"
mkdir "$work/in/.background"; cp Resources/dmg.tiff "$work/in/.background/"
hdiutil create -quiet -volname Fen -srcfolder "$work/in" -fs HFS+ -format UDRW "$work/rw.dmg"
hdiutil attach -quiet -noautoopen -mountpoint "$at" "$work/rw.dmg"
# Finder remembers how the window looks. If it isn't allowed to help, the DMG still works, only plainer.
osascript - "$at" <<'S' || echo "(Finder couldn't arrange the window)"
on run argv
  tell application "Finder"
    set d to (POSIX file (item 1 of argv)) as alias
    open d
    set w to container window of d
    set current view of w to icon view
    set toolbar visible of w to false
    set statusbar visible of w to false
    set bounds of w to {200, 200, 840, 628}
    set o to icon view options of w
    set arrangement of o to not arranged
    set icon size of o to 112
    set text size of o to 13
    set background picture of o to file ".background:dmg.tiff" of d
    set position of item "Fen.app" of d to {170, 205}
    set position of item "Applications" of d to {470, 205}
    update d
    delay 1
    close w
  end tell
end run
S
# macOS shouldn't remember the copies made here, or the one in Applications may not show up.
ls="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
"$ls" -u "$at/Fen.app" 2>/dev/null || true; "$ls" -u "$work/in/Fen.app" 2>/dev/null || true
sync; hdiutil detach -quiet "$at"
rm -f Fen.dmg; hdiutil convert -quiet "$work/rw.dmg" -format ULFO -o Fen.dmg
if [ -n "$SIGN" ]; then
  codesign --timestamp --sign "$SIGN" Fen.dmg
  xcrun notarytool submit Fen.dmg --keychain-profile "$NOTARY" --wait
  xcrun stapler staple Fen.dmg
fi
hdiutil verify -quiet Fen.dmg && echo "Made Fen.dmg ($(du -h Fen.dmg | cut -f1 | tr -d ' '))"
shasum -a 256 Fen.dmg
