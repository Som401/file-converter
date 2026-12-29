#!/bin/bash
# Uses the wheel on a file on the desktop, by shortcut and by Shift-drag.
set -uo pipefail
cd "$(dirname "$0")/.."
SHOTS="$PWD/dist/screenshots"; mkdir -p "$SHOTS"
FILE="$HOME/Desktop/sample"
sips -s format png /System/Library/CoreServices/DefaultDesktop.heic --out "$FILE.png" >/dev/null 2>&1 ||
    cp "$(find /System/Library/CoreServices -name '*.png' -size +4k 2>/dev/null | head -1)" "$FILE.png"
[ -x dist/drag-test ] || swiftc scripts/drag-test.swift -o dist/drag-test
osascript -e 'tell application "System Events" to set visible of every process whose name is not "Finder" to false' || true
osascript -e 'tell application "Finder"' -e activate -e 'close every window' \
    -e 'set desktop position of item "sample.png" of desktop to {500, 350}' -e 'end tell'
open -g "dist/File Converter.app"
sleep 4
osascript -e 'tell application "System Events" to set visible of process "FileConverter" to false' || true
osascript -e 'tell application "Finder" to activate' -e 'tell application "Finder" to get desktop position of item "sample.png" of desktop'
sleep 1
screencapture -x "$SHOTS/desktop.png"
swiftc scripts/probe.swift -o dist/probe && dist/probe 500 350 && dist/probe 500 395
failed=0
dist/drag-test 500 350 "$SHOTS" shortcut desktop-
if [ -s "$FILE.jpg" ]; then echo "TEST: desktop shortcut passed"; else echo "TEST: desktop shortcut FAILED"; failed=1; fi
rm -f "$FILE.jpg"
sleep 7
dist/drag-test 500 350 "$SHOTS" drag desktop-
if [ -s "$FILE.jpg" ]; then echo "TEST: desktop Shift-drag passed"; else echo "TEST: desktop Shift-drag FAILED"; failed=1; fi
exit $failed
