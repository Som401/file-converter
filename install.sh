#!/bin/bash
# Builds File Converter on this Mac and puts it in the Applications folder.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then
    echo "File Converter needs macOS 14 or later. This Mac has $(sw_vers -productVersion)."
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
rm -rf "$TARGET/File Converter.app"
cp -R "dist/File Converter.app" "$TARGET/"
echo "Installed in $TARGET. Opening it now."
open "$TARGET/File Converter.app"

missing=""
[ -x /opt/homebrew/bin/cwebp ] || [ -x /usr/local/bin/cwebp ] || missing="$missing webp"
[ -x /opt/homebrew/bin/avifenc ] || [ -x /usr/local/bin/avifenc ] || missing="$missing libavif"
[ -z "$missing" ] || echo "Optional, for more formats (WebP, AVIF): brew install$missing"
