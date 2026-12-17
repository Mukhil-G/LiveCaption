import Foundation
import Testing

@testable import CaptionCore

@MainActor
private final class Measurements {
  let start = ContinuousClock.now
  var first = 0
  var firstWord = ""
  var native = 0
  var failed = false
  var lines = [String]()
  var time: Int {
    let d = start.duration(to: .now).components
    return Int(d.seconds) * 1000 + Int(d.attoseconds / 1_000_000_000_000_000)
  }
  func record(_ text: String, preview: Bool) {
    guard text.contains(where: { $0.isLetter }) else { return }
    if preview && first == 0 {
      first = time
      firstWord =
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).first.map(
          String.init) ?? ""
    }
    if !preview && native == 0 { native = time }
    let entry = "\(preview ? "draft" : "stream") \(text)"
    if lines.last?.hasSuffix(entry) != true { lines.append("\(time) \(entry)") }
  }
}

@MainActor
private func play(_ samples: [Float], service: PreviewService?) async throws -> (
  String, Measurements
) {
  let hex = try Hex()
  let stream = try await hex.begin()
  let stats = Measurements()
  let preview = service.map {
    LivePreview(
      service: $0,
      receive: { stats.record($0, preview: true) }, failed: { stats.failed = true })
  }
  defer { preview?.stop() }
  let events = Task {
    try await hex.listen(stream) { event in
      await MainActor.run {
        if let end = event.endMs { preview?.commit(through: end) }
        stats.record(event.text ?? ((event.stable ?? "") + (event.tentative ?? "")), preview: false)
      }
    }
  }
  do {
    var sent = 0
    for index in stride(from: 0, to: samples.count, by: 320) {
      let end = min(index + 320, samples.count)
      try await Task.sleep(
        until: stats.start + .microseconds(end * 1_000_000 / 16000), clock: .continuous)
      let chunk = Array(samples[index..<end])
      preview?.append(chunk)
      if end - sent >= 960 || end == samples.count {
        try await hex.push(stream, Array(samples[sent..<end]))
        sent = end
      }
    }
    let segments = try await hex.finish(stream)
    try await events.value
    return (segments.map(\.text).joined(separator: " "), stats)
  } catch {
    events.cancel()
    await hex.cancel(stream)
    throw error
  }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["HEX_BENCH_DIR"] != nil))
@MainActor func benchmark() async throws {
  let dir = try #require(ProcessInfo.processInfo.environment["HEX_BENCH_DIR"])
  let files = try FileManager.default.contentsOfDirectory(atPath: dir).filter {
    $0.hasSuffix(".aiff")
  }.sorted()
  #expect(!files.isEmpty)
  let service = PreviewService(
    executable: URL(fileURLWithPath: "/Applications/Hex.app/Contents/MacOS/hex"))
  let before = ContinuousClock.now
  try await service.ready()
  print("Helper warm-up:", before.duration(to: .now))
  var latencies = [Int]()
  for file in files {
    let samples = try Resampler.readMonoFile(URL(fileURLWithPath: dir).appending(path: file))
    let (baseline, normal) = try await play(samples, service: nil)
    let (final, fast) = try await play(samples, service: service)
    print(
      file, "baseline", normal.native, "preview", fast.first, "native", fast.native, "identical",
      baseline == final, final)
    for line in fast.lines { print(line) }
    latencies.append(fast.first)
    #expect(!fast.failed)
    #expect(!fast.firstWord.isEmpty)
    #expect(
      baseline.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).first.map(
        String.init) == fast.firstWord)
    #expect(normal.native > 0 && fast.native > 0)
    #expect(fast.first > 0 && fast.first < 1000)
    #expect(baseline == final)
  }
  print("First preview, sorted (ms):", latencies.sorted())
}
