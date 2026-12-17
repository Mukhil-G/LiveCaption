#!/bin/bash
# Run explicitly for a public binary. Does not publish to GitHub.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGNING_IDENTITY:?Set SIGNING_IDENTITY to a Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
if [[ "$SIGNING_IDENTITY" != "Developer ID Application: "* ]]; then
  echo "A Developer ID Application identity is required." >&2
  exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
  echo "Release from a clean checkout." >&2
  exit 1
fi
swift test
python3 -B scripts/test_word_latency.py
./scripts/build.sh
app=dist/LiveCaption.app
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")"
arch="$(lipo -archs "$app/Contents/MacOS/LiveCaption")"
[[ "$arch" == arm64 ]] || { echo "Build on Apple silicon." >&2; exit 1; }
codesign --verify --strict -R='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$app"
xcrun notarytool submit dist/LiveCaption-macOS.zip --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"
cd dist
archive="LiveCaption-$version-macOS-$arch.zip"
ditto -c -k --sequesterRsrc --keepParent LiveCaption.app "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
echo "Verified dist/$archive and its checksum"
