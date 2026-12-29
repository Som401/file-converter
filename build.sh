#!/bin/bash
# Builds dist/File Converter.app
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --product FileConverter
APP="dist/File Converter.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/FileConverter" "$APP/Contents/MacOS/"
cp Support/Info.plist "$APP/Contents/"
cp Support/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"
