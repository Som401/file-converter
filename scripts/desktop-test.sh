#!/bin/bash
# Uses the wheel on a file on the desktop, by shortcut and by Shift-drag, while
# the app is hidden: its window has to stay away.
set -uo pipefail
cd "$(dirname "$0")/.."
SHOTS="$PWD/dist/screenshots"; mkdir -p "$SHOTS"
FILE="$HOME/Desktop/sample"
rm -f "$FILE".*
cp "$(find /System/Library/CoreServices -name '*.png' -size +4k 2>/dev/null | head -1)" "$FILE.png"
[ -x dist/drag-test ] || swiftc scripts/drag-test.swift -o dist/drag-test
hide() { osascript -e 'tell application "System Events" to set visible of (first process whose bundle identifier is "io.github.som401.fileconverter") to false'; }
osascript -e 'tell application "Finder"' -e activate -e 'close every window' \
    -e 'set desktop position of item "sample.png" of desktop to {500, 350}' -e 'end tell'
open "dist/Sanguine.app"
sleep 4
hide
osascript -e 'tell application "Finder" to activate'
sleep 1
failed=0
check() {
    if [ -s "$FILE.jpg" ]; then echo "TEST: desktop $1 passed"; else echo "TEST: desktop $1 FAILED"; failed=1; fi
    rm -f "$FILE.jpg"
}
dist/drag-test 500 350 "$SHOTS" shortcut desktop-
check shortcut
visible="$(osascript -e 'tell application "System Events" to get visible of (first process whose bundle identifier is "io.github.som401.fileconverter")')"
echo "TEST: app visible after the shortcut: $visible"
sleep 7
dist/drag-test 500 350 "$SHOTS" drag desktop-
check Shift-drag
sleep 7
# On empty desktop the app has to say why no wheel opens.
dist/drag-test 200 600 "$SHOTS" shortcut desktop-empty-
windows() { osascript -e 'tell application "System Events" to count (windows of (first process whose bundle identifier is "io.github.som401.fileconverter") whose subrole is "AXStandardWindow")'; }
echo "TEST: main windows while hidden: $(windows)"
# Opening the app again, as a click on its Dock icon does, brings the window back.
open "dist/Sanguine.app"
sleep 3
screencapture -x "$SHOTS/desktop-reopened.png"
if [ "$(windows)" = 1 ]; then echo "TEST: window came back"; else echo "TEST: window coming back FAILED: $(windows)"; failed=1; fi
exit $failed
