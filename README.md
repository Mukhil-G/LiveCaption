# LiveCaption

Read live captions over videos, podcasts, livestreams, and calls on your Mac. LiveCaption captures the audio your apps play and uses [Hex](https://anoma.ly/hex/) to recognize speech locally. The floating bar works independently of a player’s built-in subtitles.

<img src="docs/LiveCaption.png" width="388" alt="LiveCaption with Hex ready, Start captions, and Save transcript off">

**Live-only by default.** Captions disappear when you stop. Turn on **Save transcript** before starting if you want a copy of that session.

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

3. Click **Sample** to transcribe a short, synthesized English clip silently. This checks the connection to Hex without capturing any system audio.
4. Play something with speech. Click **Start captions** and allow macOS system audio access when prompted. You can move the app to Applications before granting access.

If you used an earlier build, macOS may prompt again for audio access under the new app name. Opening LiveCaption again brings its controls forward.

## While watching

**Watching silently?** Mute your Mac’s speakers and leave audio enabled in the player. LiveCaption can still hear system playback. Muting the video or browser tab itself can silence the audio the app needs.

<img src="docs/Overlay.png" width="495" alt="Monochrome floating caption with sample text">

The clock shows the current or last session duration. The dashboard stays open during **Sample**. Starting system captions hides the dashboard. Choose **Show LiveCaption** from the menu bar to see it again.

- Drag the caption bar to move it. Hover over it to adjust text size, switch the background on or off, open settings, or stop. Open **Settings** to adjust text size and background opacity. Drag a dial up or right to increase its value, or use the plus and minus buttons. Focus a dial to use the arrow keys, Home or End.
- The menu bar’s caption bubble lets you start and stop, reopen the window, or enable **Click Through Captions** to reach controls behind the text. Turn click-through off in the same menu to drag again.
- Drag the header or the blank margin to move the dashboard. Press **⌘ Return** to start or stop, **⌘ ,** for Settings and **⇧ ⌘ S** to toggle saving before a session. Closing the window leaves the app in the menu bar.
- Turn on **Text only** in Settings for white lettering with a dark outline and no panel. Turn it off to restore the light background at your previous opacity. The app remembers your choice. Reduce Transparency makes the panel solid when shown. Settings and opted-in transcripts expand below the controls. Controls respect Reduce Motion.

## Save one session

| Save transcript | What happens |
| --- | --- |
| Off (default) | LiveCaption keeps the current draft and at most two completed segments for display. It clears them and cancels the Hex stream when you stop. There is no history to recover. |
| On | LiveCaption retains this session in memory. When you stop with recognized speech, choose a destination for the TXT file. Cancelling the dialog leaves the text in memory for review. The switch resets to Off. |

Choose **Copy** to send text to the clipboard or **Export** for TXT, SRT or WebVTT. **Clear** removes the in-app copy. Files you saved and clipboard contents remain under your control. The sample uses the same switch and allows manual export, but never opens the save dialog automatically. You can only change saving between sessions.

Subtitle time starts with the captured audio. Pausing or seeking a video won’t move the caption clock. Hex provides segment timestamps. When a segment needs several two-line cues, LiveCaption estimates their boundaries from text length. Check timing and transcription before publishing.

## Fast previews

For English audio, choose **Parakeet Unified English** in Hex and leave **Fast previews** on in LiveCaption. The app starts a second local Hex helper while the dashboard is open, loads the installed model, then checks short overlapping clips as you listen. The helper checks for new words as often as every 80 ms. A word must survive two passes. The last word gets extra time if it might still be incomplete. Previews can change as more speech arrives.

The original Hex stream receives all the audio. It supplies final captions, timestamps, and exports. If the helper is unavailable, or you select another model or language, captions use the standard stream. Turn off Fast previews between sessions to save memory and energy. The toggle stops the helper without changing Hex’s settings.

In a [version 0.3 startup benchmark](docs/RELEASE.md#preview-latency-and-transcript-parity) on an M5 Pro, all six clips produced first words in under a second with the model warm. Their final transcripts matched the standard stream. These timings measure the first readable preview. They don’t guarantee that every word will appear within a second. Cold model loading, background noise, accents, and hardware all affect performance.

To measure speed during continuous speech, we [timed individual words in the overlay](docs/RELEASE.md#word-by-word-overlay-latency). On the same 98-second recording, version 0.3 displayed 223 of 253 reference words within 400 ms of their estimated ends, up from 203 in version 0.2. The saved text was identical. On a separate 191-second recording, 457 of 498 words appeared within 400 ms and stayed visible for at least 200 ms. Background noise can still cause delays of several seconds.

## Troubleshooting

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

A bounded C ring buffer keeps network requests and allocation out of the audio callback. Swift converts mono samples to 16 kHz Float32 and sends them over Hex’s [authenticated local streaming API](https://github.com/anomalyco/hex/blob/dev/docs/streams.md). The client reads Hex’s discovery file, uses loopback only, refuses redirects, and never requests Hex output transformations. Provisional words are replaced as recognition improves. When saving is enabled, stopping drains the converter and requests final segments. Live-only mode sends a cancellation instead.

LiveCaption has no analytics or cloud service. It doesn’t save captured audio. The silent sample uses a temporary synthesized file that is removed after reading. Copy and export send text to the system clipboard or your chosen file. Hex and model files are installed separately. This is an independent client.

## Development

```sh
swift test
./scripts/build.sh
```

The default tests cover partial revisions, subtitle timing, Unicode wrapping, sample-rate conversion and ring buffer behavior. They require neither a running Hex instance nor audio permission. See [verification and release notes](docs/RELEASE.md) for integration tests and signing.

Read the [contributing guide](CONTRIBUTING.md) and [security policy](SECURITY.md). The app has no third-party package dependencies. Its native SwiftUI controls adapt timing and interaction ideas from [Microinteractions](https://microinteractions.dev/) by Juan Di Nella. The dashboard takes visual inspiration from [Sean’s widget studies](https://x.com/seanaiux/status/2126763054687715686).

## License

[MIT](LICENSE) covers the LiveCaption code and original artwork. The build includes the license in the app bundle. Hex and speech models are separate installations with their own terms. This project has no affiliation with Hex.
