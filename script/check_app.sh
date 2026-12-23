#!/bin/bash
# Runs the Debug app's own checks without touching the desktop: a copy with another bundle ID that has no Dock
# icon, can't be activated and keeps its windows off screen.
#   script/check_app.sh journey            the acceptance scenario, inside the app sandbox
#   script/check_app.sh snapshots <folder> pictures of every screen, light and dark
set -euo pipefail
cd "$(dirname "$0")/.."
BUILT="$HOME/Library/Developer/Xcode/DerivedData/LyricVdo-local/Build/Products/Debug/LyricVdo.app"
WORK="$HOME/Library/Developer/Xcode/DerivedData/LyricVdo-local/Checks"
APP="$WORK/LyricVdo.app"
rm -rf "$WORK"; mkdir -p "$WORK"
ditto "$BUILT" "$APP"
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.macloving.lyricvdo.checks" -c "Add :LSUIElement bool true" "$PLIST"
# Ends the app itself if a check hangs.
LIMIT=(perl -e 'alarm 240; exec @ARGV')
SIGN=(codesign --force --deep --sign -)
if [ "$1" = journey ]; then
  cat > "$WORK/checks.entitlements" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/><key>com.apple.security.files.user-selected.read-write</key><true/><key>com.apple.security.files.bookmarks.app-scope</key><true/></dict></plist>
P
  "${SIGN[@]}" "$APP" 2>/dev/null
  codesign --force --sign - --entitlements "$WORK/checks.entitlements" "$APP" 2>/dev/null
  "${LIMIT[@]}" "$APP/Contents/MacOS/LyricVdo" -LyricVdoJourney YES 2> "$WORK/stderr.log" | tee "$WORK/result.log"
else
  "${SIGN[@]}" "$APP" 2>/dev/null
  "${LIMIT[@]}" "$APP/Contents/MacOS/LyricVdo" -LyricVdoSnapshots "$2" 2> "$WORK/stderr.log" | tee "$WORK/result.log"
fi
! grep -q FAIL "$WORK/result.log"
