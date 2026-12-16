#!/bin/bash
# Builds AK820 Pro.app (ad-hoc signed) into ./build
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/AK820 Pro.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/AK820 "$APP/Contents/MacOS/AK820"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>AK820</string>
    <key>CFBundleIdentifier</key><string>com.amine.ak820</string>
    <key>CFBundleName</key><string>AK820 Pro</string>
    <key>CFBundleDisplayName</key><string>AK820 Pro</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSBluetoothAlwaysUsageDescription</key><string>Reads the AK820 Pro battery level over Bluetooth.</string>
    <key>NSAppleEventsUsageDescription</key><string>Reads the track playing in Music or Spotify for the keyboard info screen.</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key><string>com.amine.ak820</string>
            <key>CFBundleURLSchemes</key><array><string>ak820</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
echo "Built: $(pwd)/$APP"
echo "Tip: copy it to /Applications so Launch at login and ak820:// links keep pointing at it."
