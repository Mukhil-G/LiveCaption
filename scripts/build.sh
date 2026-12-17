#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
bin="$(swift build -c release --show-bin-path)"
mkdir -p dist .build
work="$(mktemp -d .build/package.XXXXXX)"
trap 'rm -rf "$work"' EXIT
app="$work/LiveCaption.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/AppIcon.iconset"
plutil -lint Resources/Info.plist
cp Resources/Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
strip -S -x -o "$app/Contents/MacOS/LiveCaption" "$bin/LiveCaption"
swift scripts/icon.swift "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
if [[ -n "${SIGNING_IDENTITY:-}" && "$SIGNING_IDENTITY" != "-" ]]; then
  codesign --force --options runtime --timestamp --sign "$SIGNING_IDENTITY" "$app"
else
  codesign --force --options runtime --sign - "$app"
fi
codesign --verify --strict "$app"
ditto -c -k --norsrc --keepParent "$app" "$work/LiveCaption-macOS.zip"
mkdir -p dist/LiveCaption.app
rsync -a --delete "$app/" dist/LiveCaption.app/
mv "$work/LiveCaption-macOS.zip" dist/
codesign --verify --strict dist/LiveCaption.app
echo "Built dist/LiveCaption.app and dist/LiveCaption-macOS.zip"
