#!/bin/bash
#
# package-app.sh — builds GOES19Viewer and wraps it as a double-clickable
# GOES19Viewer.app, then copies that app to the Desktop.
#
# Usage:  bash package-app.sh
#
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="GOES19Viewer"
DISPLAY_NAME="GOES-19 Viewer"
APP="$APP_NAME.app"

echo "==> Building $DISPLAY_NAME (the first build can take a minute)…"
swift build -c release

echo "==> Assembling $APP …"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>GOES-19 Viewer</string>
    <key>CFBundleDisplayName</key>
    <string>GOES-19 Viewer</string>
    <key>CFBundleIdentifier</key>
    <string>com.morrison.goes19viewer</string>
    <key>CFBundleExecutable</key>
    <string>GOES19Viewer</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "==> Code-signing (ad-hoc)…"
codesign --force --sign - "$APP"

DEST="$HOME/Desktop/$APP"
echo "==> Copying to the Desktop…"
rm -rf "$DEST"
cp -R "$APP" "$DEST"

echo ""
echo "✓ Done."
echo "  $DISPLAY_NAME is on the Desktop — double-click it to launch."
echo "  Re-run this script any time the project changes to rebuild."
