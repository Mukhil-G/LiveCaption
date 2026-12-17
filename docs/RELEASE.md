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

### Preview latency and transcript parity

With Hex in /Applications and Parakeet Unified English selected, run the following. The optional argument is a short, non-sensitive audio fixture with speech at the start. The benchmark prints transcripts to the terminal.

```sh
./scripts/benchmark.sh
# Optional sixth sample used in development
curl -fL https://raw.githubusercontent.com/openai/whisper/main/tests/jfk.flac -o .build/jfk.flac
./scripts/benchmark.sh .build/jfk.flac
```

The script uses five macOS voices, including a continuous passage with a pause, and optionally [Whisper’s recorded speech fixture](https://github.com/openai/whisper/blob/main/tests/jfk.flac). It replays the same samples at real-time speed with 60 ms packets, first through the standard stream, then with previews enabled. The model load is measured separately. The test requires a preview within one second, a first word matching the baseline final text, and an identical final transcript for each clip. It does not grade every interim word against human labels.

One run with Hex 3.8.1 and Parakeet Unified English on an Apple M5 Pro measured the following times from the start of each fixture. Helper preparation took 459 ms once before the run. Standard and preview measurements are from separate passes over the same audio.

| Clip | Standard first text | Fast first text | Final text identical |
| --- | ---: | ---: | :---: |
| Welcome to live captions | 2,220 ms | 470 ms | Yes |
| Karen | 2,220 ms | 462 ms | Yes |
| Aman | 2,222 ms | 865 ms | Yes |
| Moira | 2,226 ms | 464 ms | Yes |
| Samantha, continuous speech and restart | 2,225 ms | 465 ms | Yes |
| Recorded speech | 3,186 ms | 709 ms | Yes |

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

The app checks also report millisecond offsets from capture start. `sound` is the first batch with a peak above 0.001, `overlay` is the first SwiftUI caption appearance, and `native` is the first text event from the standard stream. A missing measurement is shown as −1. The live check generates the sentence before starting capture, launches afplay as a separate process, and measures the first appearance of “Welcome” from that launch. This includes player startup and output buffering. A local run measured 705 ms to “Welcome”, with first overlay text at 747 ms and the first native text at 2,246 ms from capture start. An earlier cold run using live speech synthesis took 2,022 ms from capture start, including synthesis startup. The measured result depends on source and model readiness.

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
