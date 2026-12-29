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

# A colorful desktop shows whether the see-through surfaces work.
WALLPAPER="$(find /System/Library/Desktop\ Pictures -maxdepth 1 -name '*.heic' | head -1)"
osascript -e "tell application \"System Events\" to set picture of every desktop to \"$WALLPAPER\"" || true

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
# Where the icon appears with the window bounds above.
X="${DRAG_X:-376}" Y="${DRAG_Y:-423}"
failed=0
stays_in_finder() {
    front="$(lsappinfo info -only name "$(lsappinfo front)")"
    case "$front" in
        *Finder*) echo "TEST: $1 kept Finder in front" ;;
        *) echo "TEST: $1 FAILED to keep Finder in front: $front"; failed=1 ;;
    esac
}
dist/drag-test "$X" "$Y" "$SHOTS" drag
if [ -s "$WORK/sample.jpg" ]; then echo "TEST: Shift-drag passed"; else echo "TEST: Shift-drag FAILED"; failed=1; fi
stays_in_finder Shift-drag

rm -f "$WORK/sample.jpg"
osascript -e 'tell application "Finder" to activate'
sleep 7
dist/drag-test "$X" "$Y" "$SHOTS" shortcut
if [ -s "$WORK/sample.jpg" ]; then echo "TEST: shortcut passed"; else echo "TEST: shortcut FAILED"; failed=1; fi
stays_in_finder shortcut

open -a "$PWD/dist/File Converter.app" "$WORK/sample.png"
sleep 2
screencapture -x "$SHOTS/list.png"
osascript -e 'quit app id "io.github.som401.fileconverter"'
sleep 1
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true'
open "dist/File Converter.app"
sleep 3
open -a "$PWD/dist/File Converter.app" "$WORK/sample.png"
sleep 2
screencapture -x "$SHOTS/dark.png"
osascript -e 'tell application "Finder" to activate'
sleep 1
dist/drag-test "$X" "$Y" "$SHOTS" shortcut dark-
/opt/homebrew/bin/ffmpeg -v error -f lavfi -i testsrc=s=640x360:d=2 -pix_fmt yuv420p "$WORK/clip.mp4"
osascript -e 'quit app id "io.github.som401.fileconverter"'
sleep 1
open -a "$PWD/dist/File Converter.app" "$WORK/clip.mp4"
sleep 3
screencapture -x "$SHOTS/video.png"
osascript -e 'quit app id "io.github.som401.fileconverter"'
sleep 1

# Two selected PDFs, with the pointer on one: the top slice merges both.
for name in one two; do sips -s format pdf "$WORK/sample.png" --out "$WORK/$name.pdf" >/dev/null; done
rm -f "$WORK"/sample.* "$WORK/clip.mp4"
open "dist/File Converter.app"
sleep 3
osascript <<OSA
tell application "Finder"
    activate
    set position of item "one.pdf" of (POSIX file "$WORK" as alias) to {120, 120}
    set position of item "two.pdf" of (POSIX file "$WORK" as alias) to {320, 120}
    select {item "one.pdf" of (POSIX file "$WORK" as alias), item "two.pdf" of (POSIX file "$WORK" as alias)}
end tell
OSA
sleep 2
dist/drag-test "$X" "$Y" "$SHOTS" shortcut pdf-
cat > /tmp/pages.swift <<'EOF'
import PDFKit
print(PDFDocument(url: URL(fileURLWithPath: CommandLine.arguments[1]))?.pageCount ?? 0)
EOF
if [ "$(swift /tmp/pages.swift "$WORK/one merged.pdf")" = 2 ]; then echo "TEST: merge passed"; else echo "TEST: merge FAILED: $(ls "$WORK")"; failed=1; fi

# With the window closed, opening files has to bring it back.
open "dist/File Converter.app"
sleep 1
osascript -e 'tell application "System Events" to keystroke "w" using command down'
sleep 7
screencapture -x "$SHOTS/closed.png"
open -a "$PWD/dist/File Converter.app" "$WORK/one.pdf" "$WORK/two.pdf"
sleep 3
screencapture -x "$SHOTS/merge.png"
osascript -e 'quit app id "io.github.som401.fileconverter"'
sleep 1
open -a "$PWD/dist/File Converter.app" "$WORK/one merged.pdf"
sleep 3
dist/drag-test 741 597 "$SHOTS" click
sleep 1
screencapture -x "$SHOTS/split.png"
osascript -e 'tell application "System Events" to key code 36'
sleep 2
if [ "$(ls "$WORK/one merged split" | wc -l)" -eq 2 ]; then echo "TEST: split passed"; else echo "TEST: split FAILED: $(ls "$WORK")"; failed=1; fi
osascript -e 'quit app id "io.github.som401.fileconverter"'
sleep 1
printf 'A letter\n' > "$WORK/letter.rtf.txt"
textutil -convert docx "$WORK/letter.rtf.txt" -output "$WORK/letter.docx"
open -a "$PWD/dist/File Converter.app" "$WORK/letter.docx"
sleep 3
osascript -e 'tell application "System Events" to key code 36'
for _ in $(seq 40); do [ -s "$WORK/letter.pdf" ] && break; sleep 1; done
if [ -s "$WORK/letter.pdf" ]; then echo "TEST: Word to PDF in the app passed"; else echo "TEST: Word to PDF in the app FAILED"; failed=1; fi
sleep 1
screencapture -x "$SHOTS/word.png"
exit $failed
