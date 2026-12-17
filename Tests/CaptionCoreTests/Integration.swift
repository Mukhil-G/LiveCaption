import Foundation
import Testing

@testable import CaptionCore

@Test(.enabled(if: ProcessInfo.processInfo.environment["HEX_TEST_FILE"] != nil))
func liveHex() async throws {
  let path = try #require(ProcessInfo.processInfo.environment["HEX_TEST_FILE"])
  let audio = try Resampler.readMonoFile(URL(fileURLWithPath: path))
  let hex = try Hex()
  try await hex.check()
  let stream = try await hex.begin()
  let clock = ContinuousClock()
  let start = clock.now
  let events = Task {

    try await hex.listen(stream) { event in
      print(
        clock.now - start, event.type, event.stable ?? "", event.tentative ?? "", event.text ?? "")
    }

  }
  do {
    try await hex.heartbeat(stream)
    for i in stride(from: 0, to: audio.count, by: 3200) {
      try await Task.sleep(for: .milliseconds(200))
      try await hex.push(stream, Array(audio[i..<min(i + 3200, audio.count)]))
    }
    let segments = try await hex.finish(stream)
    try await events.value
    let text = segments.map(\.text).joined(separator: " ")
    print("Final:", text)
    #expect(text.localizedCaseInsensitiveContains("captions"))
    #expect(text.localizedCaseInsensitiveContains("testing"))
  } catch {
    events.cancel()
    await hex.cancel(stream)
    throw error
  }
}
