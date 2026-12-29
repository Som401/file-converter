#!/bin/bash
# Builds Sanguine on this Mac and puts it in the Applications folder.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then
    echo "Sanguine needs macOS 14 or later. This Mac has $(sw_vers -productVersion)."
    exit 1
fi
if ! xcode-select -p >/dev/null 2>&1; then
    echo "Apple's developer tools are missing. Run this, finish the installer, then try again:"
    echo "    xcode-select --install"
    exit 1
fi

./build.sh

# Close a running older version. macOS ties the Accessibility permission to the
# exact build, so the old entry is cleared and the new version asks again.
osascript -e 'quit app id "io.github.som401.fileconverter"' >/dev/null 2>&1 || true
tccutil reset Accessibility io.github.som401.fileconverter >/dev/null 2>&1 || true

TARGET="/Applications"
[ -w "$TARGET" ] || { TARGET="$HOME/Applications"; mkdir -p "$TARGET"; }
APP="$TARGET/Sanguine.app"
# Before version 0.6 the app was called File Converter. It is the same app, so it is replaced.
OLD="$TARGET/File Converter.app"
if [ "$(defaults read "$OLD/Contents/Info" CFBundleIdentifier 2>/dev/null)" = io.github.som401.fileconverter ]; then
    rm -rf "$APP"
    mv "$OLD" "$APP"
fi

# Keep an icon that was pasted on the app in Finder's Get Info window. Finder
# stores it in a hidden file inside the app, plus a flag on the app itself.
ICON=$'Icon\r'
SAVED="$(mktemp -d)"
trap 'rm -rf "$SAVED"' EXIT
if [ -e "$APP/$ICON" ]; then
    cp -p "$APP/$ICON" "$SAVED/$ICON"
    xattr -px com.apple.FinderInfo "$APP" > "$SAVED/flag" 2>/dev/null || true
fi

rm -rf "$APP"
cp -R "dist/Sanguine.app" "$TARGET/"

if [ -e "$SAVED/$ICON" ] && [ -s "$SAVED/flag" ]; then
    cp -p "$SAVED/$ICON" "$APP/$ICON"
    xattr -wx com.apple.FinderInfo "$(tr -d ' \n' < "$SAVED/flag")" "$APP"
    echo "Kept your custom icon."
fi
echo "Installed in $TARGET. Opening it now."
open "$TARGET/Sanguine.app"

missing=""
[ -x /opt/homebrew/bin/cwebp ] || [ -x /usr/local/bin/cwebp ] || missing="$missing webp"
[ -x /opt/homebrew/bin/avifenc ] || [ -x /usr/local/bin/avifenc ] || missing="$missing libavif"
[ -x /opt/homebrew/bin/ffmpeg ] || [ -x /usr/local/bin/ffmpeg ] || missing="$missing ffmpeg"
[ -d /Applications/LibreOffice.app ] || [ -d "$HOME/Applications/LibreOffice.app" ] || echo "Optional, for Word, Excel and PowerPoint files: brew install --cask libreoffice"
[ -z "$missing" ] || echo "Optional, for more formats (WebP, AVIF, video and audio): brew install$missing"
