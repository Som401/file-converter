#!/bin/bash
# Starts the app, drags a picture from a Finder window with Shift held, drops it
# on the top slice of the wheel (JPG) and checks that the JPG appears.
set -euo pipefail
cd "$(dirname "$0")/.."
SHOTS="$PWD/dist/screenshots"
WORK="$HOME/wheel-test"
mkdir -p "$SHOTS"
rm -rf "$WORK" && mkdir "$WORK"
cp "$(find /System/Library/CoreServices -name '*.png' -size +4k 2>/dev/null | head -1)" "$WORK/sample.png"

swiftc scripts/drag-test.swift -o dist/drag-test
open "dist/File Converter.app"
sleep 4
screencapture -x "$SHOTS/window.png"

osascript <<OSA
tell application "Finder"
    activate
    set w to make new Finder window to (POSIX file "$WORK" as alias)
    set current view of w to icon view
    set bounds of w to {100, 250, 700, 650}
    set arrangement of icon view options of w to not arranged
    set position of item "sample.png" of (POSIX file "$WORK" as alias) to {120, 120}
end tell
OSA
sleep 2
screencapture -x "$SHOTS/finder.png"
# Icon positions count from the window's content area, below the title bar.
dist/drag-test "${DRAG_X:-220}" "${DRAG_Y:-420}" "$SHOTS"
sleep 1
ls -la "$WORK"
test -s "$WORK/sample.jpg"
echo "The wheel converted the file."
