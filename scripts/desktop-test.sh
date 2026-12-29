#!/bin/bash
set -uo pipefail
cd "$(dirname "$0")/.."
SHOTS="$PWD/dist/screenshots"; mkdir -p "$SHOTS"
ID=io.github.som401.fileconverter
FILE="$HOME/Desktop/sample"
cp "$(find /System/Library/CoreServices -name '*.png' -size +4k 2>/dev/null | head -1)" "$FILE.png"
swiftc scripts/drag-test.swift -o dist/drag-test
DB="$HOME/Library/Application Support/com.apple.TCC/TCC.db"
for d in "$DB" "/Library/Application Support/com.apple.TCC/TCC.db"; do
  sudo sqlite3 "$d" "select service,client,auth_value from access where service like '%Policy%'" | sed 's/^/PROBE tcc /'
done
osascript -e 'tell application "Finder"' -e activate -e 'close every window' -e 'set desktop position of item "sample.png" of desktop to {900, 350}' -e 'end tell'
cat > /tmp/ref.swift <<'EOF'
import Foundation
EOF
for mode in none denied; do
  tccutil reset SystemPolicyDesktopFolder $ID
  [ $mode = denied ] && sudo sqlite3 "$DB" "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier, flags) VALUES ('kTCCServiceSystemPolicyDesktopFolder', '$ID', 0, 0, 2, 1, 'UNUSED', 0);"
  sudo killall tccd; sleep 1
  open -g "dist/File Converter.app"; sleep 4
  osascript -e 'tell application "Finder" to activate'; sleep 1
  dist/drag-test 900 350 "$SHOTS" shortcut desktop-$mode-
  screencapture -x "$SHOTS/desktop-$mode-after.png"
  [ -s "$FILE.jpg" ] && echo "TEST: $mode converted" || echo "TEST: $mode not converted"
  rm -f "$FILE.jpg"
  sudo sqlite3 "$DB" "select service,client,auth_value from access where client='$ID'" | sed "s/^/PROBE $mode /"
  osascript -e "quit app id \"$ID\""; killall FileConverter; sleep 2
done
