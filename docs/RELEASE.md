# Verification and release

## Integration checks

Run tests one at a time with Hex open and Parakeet Unified English selected. Avoid hotkey dictation during the tests.

### API and event stream

```sh
mkdir -p .build
say -o .build/test.aiff 'Welcome to live captions. Today we are testing speech recognition on your Mac.'
HEX_TEST_FILE="$PWD/.build/test.aiff" swift test
```

This sends the fixture at playback speed, prints recognition events, and checks the final text. Use synthetic audio only. The test prints the fixture transcript.

### App and overlay

```sh
swift build
"$(swift build --show-bin-path)/LiveCaption" --check-demo
```

This debug-only check runs the silent sample through the UI and writes snapshots of the app’s own views to `.build/`. Inspect welcome.png, overlay.png, and transcript.png. It does not take a desktop screenshot.

### Real system audio

```sh
./scripts/build.sh
open -W --stdout "$PWD/.build/audio-check.log" dist/LiveCaption.app --args --check-system-audio
cat .build/audio-check.log
```

Quit existing LiveCaption instances first. This explicit test opens a real audio tap, plays a short spoken sentence, stops automatically, and checks two expected words. It prints pass/fail or the error without logging the captured transcript. Allow system audio access if prompted. Use a quiet desktop with no unrelated playback.

### Manual checks before publishing

- Check the permission prompt on a clean account, denial, and recovery after allowing capture.
- Play a long video in a browser and a native player. Check full screen, multiple displays, headphones, and sleep/wake. Verify resume by restarting the session after output changes.
- Check overlay drag, click-through, Stop, copy, and all three export formats. Load SRT and VTT in a player and review cue timing.
- Close Hex mid-stream and confirm a clear error. Reopen it, then start again.
- Review any screenshots for personal data. Never include Hex discovery files, tokens, or real session recordings in issues.

## Packaging

The build script creates an ad hoc signed `dist/LiveCaption.app` and `dist/LiveCaption-macOS.zip`. This is for local development. The default ZIP has no Developer ID signature or Apple notarization. Rebuilding can cause macOS to ask for permission again.

For a public binary, use an Apple Developer ID Application signing identity and a configured notarytool keychain profile. Follow [Apple’s distribution guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution). With those credentials set up locally, run the following from the repository root.

```sh
export SIGNING_IDENTITY='Developer ID Application: YOUR NAME (TEAMID)'
./scripts/build.sh
xcrun notarytool submit dist/LiveCaption-macOS.zip --keychain-profile LiveCaption --wait
```

Confirm the submission is accepted before continuing.

```sh
xcrun stapler staple dist/LiveCaption.app
xcrun stapler validate dist/LiveCaption.app
spctl --assess --type execute --verbose dist/LiveCaption.app
ditto -c -k --keepParent dist/LiveCaption.app dist/LiveCaption-notarized.zip
shasum -a 256 dist/LiveCaption-notarized.zip
```

Test the downloaded archive on a clean Mac. Publish the notarized ZIP and checksum together. A source-only release can use the build instructions in the README.
