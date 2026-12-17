#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
bin="$(swift build -c release --show-bin-path)"
app="dist/LiveCaption.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/AppIcon.iconset
cp Resources/Info.plist "$app/Contents/"
cp "$bin/LiveCaption" "$app/Contents/MacOS/"
swift scripts/icon.swift .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --options runtime --sign "${SIGNING_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" dist/LiveCaption-macOS.zip
echo "Built $app and dist/LiveCaption-macOS.zip"
