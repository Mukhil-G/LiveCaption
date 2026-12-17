# Contributing to LiveCaption

Build on an Apple silicon Mac with macOS 15 or later and Xcode with Swift 6. LiveCaption uses SwiftUI and AppKit, with a small C ring buffer for the Core Audio callback. You can run the offline checks without Hex or audio capture permission.

```sh
swift test
python3 -B scripts/test_word_latency.py
./scripts/build.sh
```

For a change to recognition, audio capture, or transcript handling, run the relevant [integration checks](docs/RELEASE.md). Use generated speech or public test fixtures. Include the hardware, model, language, and measurement method for timing claims. For UI work, check keyboard operation, Reduce Motion, and the live-only default.

Open a focused pull request with a short explanation and test results. Check screenshots and logs for private information. Keep credentials, real conversations, audio fixtures, and build products out of Git. Contributions are offered under the [MIT license](LICENSE).
