# LiveCaption

Read live captions over videos, podcasts, livestreams, and calls on your Mac. LiveCaption captures the audio your apps play and uses [Hex](https://anoma.ly/hex/) to recognize speech locally. The floating bar works independently of a player’s built-in subtitles.

<img src="docs/LiveCaption.png" width="508" alt="LiveCaption controls with an adjustable caption preview over a moonlit mountain landscape">

## Get started

You need an Apple silicon Mac running macOS 15 or later, [Hex for Mac](https://anoma.ly/hex/) with a downloaded dictation model, and Xcode with Swift 6 to build from source. Tested with Hex 3.8.1 and Parakeet Unified English.

1. Start Hex and finish setting up dictation. Select a model and language that match the audio. Keep Hex running.
2. Build and open LiveCaption.

   ```sh
   git clone https://github.com/Mukhil-G/LiveCaption.git
   cd LiveCaption
   ./scripts/build.sh
   open dist/LiveCaption.app
   ```

3. Click **Try sample** to transcribe a short, synthesized English clip silently. This checks the connection to Hex without capturing any system audio.
4. Play something with speech. Click **Start captions** and allow macOS system audio access when prompted. You can move the app to Applications before granting access.

## While watching

- Drag the caption bar to move it. Hover over it to adjust text size, open settings, or stop. Use the background slider to change contrast.
- The menu bar’s caption bubble lets you start and stop, reopen the window, or enable **Click Through Captions** to reach controls behind the text. Turn click-through off in the same menu to drag again.
- Press **⌘ Return** with the dashboard focused to start or stop. Closing the dashboard leaves the menu bar app running.
- Stop to review the transcript, copy it, or export TXT, SRT, or WebVTT. **Export before starting another session or quitting.** The app keeps just the current session in memory. The trash button clears it.

Subtitle time starts with the captured audio. Pausing or seeking a video won’t move the caption clock. Hex provides segment timestamps. When a segment needs several two-line cues, LiveCaption estimates their boundaries from text length. Check timing and transcription before publishing.

## What to expect

Live speech recognition takes time and can make mistakes. On one Mac with Parakeet Unified English, the first readable words appeared about 2.4 seconds into a clean synthetic sample. That is an example, not a latency guarantee. Music, crosstalk, accents, hardware, and model choice affect results.

| Symptom | What to check |
| --- | --- |
| Hex offline | Start or update Hex, enable its dictation listener, and choose a local GGUF model. Standalone embedded Hex services don’t provide live streams. |
| No captions | Try the sample first. Check **System Settings → Privacy & Security → Screen & System Audio Recording** for LiveCaption. Reopen after changing permissions. Some protected players may deliver silence. |
| Words only appear after a pause | The selected Hex model may lack partial results. Try Parakeet Unified English for English playback. |
| Captions lag or stop | Hex prioritizes hotkey dictation. Finish dictating. If you switched the model, changed output devices, or woke the Mac from sleep, stop and start captions again. |
| Stream busy | Hex accepts one live stream. End the other session, or wait about ten seconds after an abrupt quit. |
| Missing overlay | Use the menu bar to stop and start. Some exclusive full-screen apps can obscure floating panels. |

## Privacy and design

LiveCaption uses an [Apple Core Audio process tap](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) for **all system playback**, including background apps and notifications. It does not capture screen images or the microphone. On calls, it normally hears remote voices only. Tell participants and get permission before transcribing conversations.

A bounded C ring buffer keeps network requests and allocation out of the audio callback. Swift converts mono samples to 16 kHz Float32 and sends them over Hex’s [authenticated local streaming API](https://github.com/anomalyco/hex/blob/dev/docs/streams.md). The client reads Hex’s discovery file, uses loopback only, refuses redirects, and never requests Hex output transformations. Provisional words are replaced as recognition improves. Stopping drains the converter and requests final segments.

LiveCaption has no analytics or cloud service. It doesn’t save captured audio. The silent sample uses a temporary synthesized file that is removed after reading. Copy and export send text to the system clipboard or your chosen file. Hex and model files are installed separately. This is an independent client.

## Development

```sh
swift test
./scripts/build.sh
```

The default tests cover partial revisions, subtitle timing, Unicode wrapping, sample-rate conversion and ring buffer behavior. They require neither a running Hex instance nor audio permission. See [verification and release notes](docs/RELEASE.md) for integration tests and signing.

[MIT license](LICENSE)
