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

The script uses five macOS voices, including a continuous passage with a pause, and optionally [Whisper’s recorded speech fixture](https://github.com/openai/whisper/blob/main/tests/jfk.flac). It replays the same samples at real-time speed with 60 ms packets for the full stream and 20 ms input frames for previews, first through the standard stream, then with previews enabled. The model load is measured separately. The test requires a preview within one second, a first word matching the baseline final text, and an identical final transcript for each clip. It does not grade every interim word against human labels.

One run with Hex 3.8.1 and Parakeet Unified English on an Apple M5 Pro measured the following times from the start of each fixture. Helper preparation took 488 ms once before the run. Standard and preview measurements are from separate passes over the same audio.

| Clip | Standard first text | Fast first text | Final text identical |
| --- | ---: | ---: | :---: |
| Welcome to live captions | 2,223 ms | 503 ms | Yes |
| Karen | 2,221 ms | 422 ms | Yes |
| Aman | 2,225 ms | 835 ms | Yes |
| Moira | 2,226 ms | 417 ms | Yes |
| Samantha, continuous speech and restart | 2,225 ms | 418 ms | Yes |
| Recorded speech | 3,241 ms | 743 ms | Yes |

### Word-by-word overlay latency

The debug app can replay timed speech through the real caption window. Keep Fast previews on, leave the overlay visible, and use a quiet Mac with no competing Hex stream. The fixture plays silently in real time. The debug log includes the words on the overlay and the final transcript. Use only public test audio.

```sh
python3 -B scripts/test_word_latency.py
swift build
app="$(swift build --show-bin-path)/LiveCaption"
python3 scripts/word_latency.py
"$app" --check-words "$PWD/.build/words/replay.wav" > .build/words/run.log
python3 scripts/word_latency.py .build/words/run.log

# Independent evaluation
python3 scripts/word_latency.py --holdout
"$app" --check-words "$PWD/.build/words/holdout/replay.wav" > .build/words/holdout/run.log
python3 scripts/word_latency.py --holdout .build/words/holdout/run.log
```

Pass multiple logs from the same fixture to compare final text. Each log gets a per-word `.tsv` file. Keep the generated WAV and reference JSON together across runs. Audio, labels, and logs stay in the ignored `.build` folder.

The Python script downloads [LibriSpeech audio and forced word alignments](https://huggingface.co/datasets/gilkeyio/librispeech-alignments/blob/main/README.md) and uses macOS afconvert. The development set uses six dev_clean and seven dev_other clips. The holdout uses ten test_clean and ten test_other clips. Each set runs as one continuous session. The script adds seeded, low-pass filtered noise at 12 dB signal-to-noise ratio to the “other” clips. This is a controlled stress test. Live sources may have overlapping speakers, music, or different accents.

We measure from the estimated end of each word to the SwiftUI update that first contains it. The app feeds 16 kHz PCM at playback speed, after the point where system capture and conversion would run. The test excludes hardware capture and display scanout. The scorer aligns the last eight visible words to recent reference words that have started. It ignores case and punctuation and normalizes a few abbreviations. Alignment can be ambiguous for repeated words. Early matches count as zero delay in percentiles.

The table includes all labeled words except unknown tokens in the deadline denominator. The 400 ms column requires that the match persist for at least 200 ms. The one-second column counts first matches. Percentiles include only matched words. Comparisons used Hex 3.8.1 with Parakeet Unified English on an M5 Pro. Version 0.2 used the same overlay logging instrumentation. These long runs preceded a final startup safeguard. When the first guess changes in the first second, the app now waits for two matching words or one stable isolated word. The six startup checks above cover that safeguard.

| Playback | Matched | Sustained by 400 ms | Under 1 s | Median | 90th percentile | 95th percentile |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Development, 0.2 | 249/253 | 203/253 | 239/253 | 242 ms | 553 ms | 774 ms |
| Development, 0.3 | 249/253 | 223/253 | 241/253 | 164 ms | 454 ms | 724 ms |
| Clean development, 0.3 | 144/144 | 138/144 | 143/144 | 145 ms | 267 ms | 346 ms |
| Noisy development, 0.3 | 105/109 | 85/109 | 98/109 | 195 ms | 724 ms | 1,058 ms |
| Holdout, 0.3 | 489/498 | 457/498 | 481/498 | 161 ms | 323 ms | 459 ms |
| Clean holdout, 0.3 | 271/272 | 265/272 | 270/272 | 152 ms | 278 ms | 328 ms |
| Noisy holdout, 0.3 | 218/226 | 192/226 | 211/226 | 167 ms | 459 ms | 711 ms |

The two development runs had identical final text with seven word edits per 253 scored words (2.8%). The separate 191-second holdout run had 18 edits per 498 words (3.6%). Nine reference words were never matched in the overlay. The longest measured delay was 2,855 ms. The scorer counts insertions, deletions and substitutions after normalization, allowing one arbitrary token per unknown label. This measure covers only the final transcript. Earlier drafts may contain errors that disappear.

### App and overlay

Run `swift build && .build/debug/LiveCaption --check-layout` for a visual check without using a live stream. It writes dashboard, settings and sample caption snapshots to `.build/` including both caption styles, checks that Text only persists without changing opacity, and checks that the latest words stay visible at three text sizes on narrow and wide displays.

```sh
swift build
"$(swift build --show-bin-path)/LiveCaption" --check-private
"$(swift build --show-bin-path)/LiveCaption" --check-demo
```

Both checks use synthesized speech and capture only the app’s own views. `--check-private` starts with default settings, waits for a caption, stops, and fails if any draft, overlay text or transcript remains. `--check-demo` opts in for the sample, checks that the transcript is available and that the switch resets, and writes welcome.png, opt-in.png, playing.png, overlay.png and transcript.png in `.build/`. The timed replay also opts in for its fixture.

### Real system audio

```sh
./scripts/build.sh
open -W --stdout "$PWD/.build/audio-check.log" dist/LiveCaption.app --args --check-system-audio
cat .build/audio-check.log
```

Quit existing LiveCaption instances first. This explicit test opens a real audio tap, plays a short spoken sentence, stops automatically, and checks two expected words. It prints pass/fail or the error without logging the captured transcript. Allow system audio access if prompted. Use a quiet desktop with no unrelated playback. Repeat with macOS output muted and the player audio enabled, then restore the previous mute setting.

The app checks also report millisecond offsets from capture start. `sound` is the first batch with a peak above 0.001, `overlay` is the first SwiftUI caption appearance, and `native` is the first text event from the standard stream. A missing measurement is shown as −1. The live check generates the sentence before starting capture, launches afplay as a separate process, and measures the first appearance of “Welcome” from that launch. This includes player startup and output buffering. On version 0.3, a quiet desktop run measured 991 ms from player launch to “Welcome”. From capture start, sound arrived at 381 ms, overlay text at 1,024 ms, and the first native text at 2,377 ms. Two earlier attempts showed “Welcome” but failed the two-word final-text check. Another output process was active when we checked after the second failure. The system tap mixes all playback, so concurrent speech can interfere. The measured result depends on source and model readiness.

### Manual checks before publishing

- Launch two copies. Verify only one process and menu item remain. Quit during live-only capture and start a new session immediately to check that the stream is released.
- Check the permission prompt on a clean account, denial, and recovery after allowing capture.
- Play a long video in a browser and a native player. Check full screen, multiple displays, headphones, and sleep/wake. Verify resume by restarting the session after output changes.
- Confirm **Save transcript** is off at launch. Stop a live-only session and check that the overlay and text disappear. Enable saving, run a second session, cancel the file dialog, and confirm the text can still be exported. Verify a new session defaults to off.
- Test the settings dials with the pointer, keyboard and VoiceOver. Check Reduce Motion, the menu-bar controls, and the close and minimize buttons.
- Toggle Text only in Settings and on the floating bar over both light and dark footage. Verify that the entire panel disappears, the controls remain reachable, and turning it off restores the previous opacity.
- Check overlay drag, click-through, Stop, copy, and all three export formats. Load SRT and VTT in a player and review cue timing.
- Close Hex mid-stream and confirm a clear error. Reopen it, then start again.
- Review any screenshots for personal data. Never include Hex discovery files, tokens, or real session recordings in issues.

## Packaging

The build script creates an ad hoc signed `dist/LiveCaption.app` and `dist/LiveCaption-macOS.zip`. This is for local development. The default ZIP has no Developer ID signature or Apple notarization. Rebuilding can cause macOS to ask for permission again.

### Source release

A source-only release needs the tracked source, MIT license and build instructions. Run the offline tests and integration checks above, inspect the staged files, and archive a clean commit. Verify that `.build`, `dist`, credentials and fixture audio are absent. On a clean Apple silicon Mac with Xcode, open the archive and run the README build steps. The app locates a separately installed Hex.

### Developer ID release

Use a clean checkout on Apple silicon with an Apple Developer ID Application identity and a configured notarytool keychain profile. Follow [Apple’s distribution guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) and [notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). Run this from the repository root when ready to submit the signed bundle to Apple.

```sh
export SIGNING_IDENTITY='Developer ID Application: YOUR NAME (TEAMID)'
export NOTARY_PROFILE='LiveCaption'
./scripts/release.sh
```

The script runs offline tests, signs the hardened app with a timestamp, verifies the signing requirement, submits to Apple, staples and validates the ticket, checks Gatekeeper and creates a versioned ZIP with a SHA-256 checksum. It does not publish a release. Keep credentials in Keychain. Test the downloaded, versioned archive on a clean Mac before publishing it together with the checksum. The unversioned development ZIP is created before stapling.
