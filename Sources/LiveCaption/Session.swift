import AppKit
import CaptionCore
import Observation
import UniformTypeIdentifiers

@Observable @MainActor
final class Session {
  enum Phase { case idle, preparing, live, finishing }
  var phase = Phase.idle
  var active: Bool { phase != .idle }
  var demo = false
  var connected = false
  var message: String?
  var engine = ""
  var transcript = Transcript()
  var caption = ""
  var hint = ""
  var meter = Array(repeating: 0.0, count: 22)
  var elapsed = 0
  var size = UserDefaults.standard.object(forKey: "size") as? Double ?? 28 {
    didSet { UserDefaults.standard.set(size, forKey: "size") }
  }
  var opacity = UserDefaults.standard.object(forKey: "opacity") as? Double ?? 0.88 {
    didSet { UserDefaults.standard.set(opacity, forKey: "opacity") }
  }

  @ObservationIgnored var showOverlay: () -> Void = {}
  @ObservationIgnored var hideOverlay: () -> Void = {}
  @ObservationIgnored var showWindow: () -> Void = {}
  @ObservationIgnored private var listeningError: Error?
  @ObservationIgnored private var lastCaption = Date.distantPast
  @ObservationIgnored private var lastSound = Date.distantPast
  @ObservationIgnored private var stopRequested = false
  @ObservationIgnored private var hiddenCount = 0
  @ObservationIgnored private var worker: Task<Void, Never>?

  var status: String {
    switch phase {
    case .idle: connected ? "Hex connected" : "Hex offline"
    case .preparing: "Connecting…"
    case .live: demo ? "Sample audio" : "System audio"
    case .finishing: "Finishing…"
    }
  }

  func refresh() async {
    guard !active else { return }
    do {
      try await Hex().check()
      if !active { connected = true }
    } catch {
      if !active { connected = false }
    }
  }

  func start(demo: Bool = false) {
    guard !active else { return }
    self.demo = demo
    message = nil
    listeningError = nil
    stopRequested = false
    phase = .preparing
    worker = Task { await run() }
  }

  func stop() {
    guard active else { return }
    if phase == .finishing {
      worker?.cancel()
    } else {
      stopRequested = true
      phase = .finishing
    }
  }

  private func run() async {
    defer {
      phase = .idle
      worker = nil
      hideOverlay()
      meter = Array(repeating: 0, count: meter.count)
      showWindow()
    }
    do {
      let hex = try Hex()
      try await hex.check()
      connected = true
      let sample = demo ? try await Self.sampleAudio() : nil
      guard !stopRequested else { return }
      let stream = try await hex.begin()
      do {
        guard !stopRequested else {
          await hex.cancel(stream)
          return
        }
        try await capture(hex, stream, sample)
        phase = .finishing
        hint = "Finishing captions…"
        let segments = try await hex.finish(stream)
        transcript.finalize(segments)
      } catch {
        await Task { await hex.cancel(stream) }.value
        throw error
      }
    } catch {
      message =
        Task.isCancelled
        ? "Finalization cancelled. Some words may be missing."
        : error.localizedDescription
      if error is URLError { connected = false }
    }
  }

  private func capture(_ hex: Hex, _ stream: StreamInfo, _ sample: [Float]?) async throws {
    // Keep the lease alive even during the first macOS permission prompt.
    let heartbeat = Task {
      do {
        while !Task.isCancelled {
          try await Task.sleep(for: .seconds(3))
          try await hex.heartbeat(stream)
        }
      } catch {
        if !Task.isCancelled { listeningError = error }
      }
    }
    defer { heartbeat.cancel() }
    let listener = Task {
      do {
        try await hex.listen(stream) { [weak self] event in
          if !Task.isCancelled { await self?.receive(event) }
        }
      } catch {
        if !Task.isCancelled { listeningError = error }
      }
    }
    defer { listener.cancel() }
    let audio = try (sample == nil ? SystemAudio() : nil)
    try Task.checkCancellation()
    engine =
      stream.model.replacingOccurrences(of: "_", with: " ").capitalized
      + " · " + stream.language.uppercased() + (stream.partials ? "" : " · Segments only")
    transcript = Transcript()
    hiddenCount = 0
    caption = ""
    hint = demo ? "Transcribing sample…" : "Listening for system audio…"
    elapsed = 0
    lastSound = .now
    lastCaption = .distantPast
    phase = .live
    showOverlay()
    var cursor = 0
    let start = ContinuousClock.now
    while !stopRequested {
      try Task.checkCancellation()
      if let listeningError { throw listeningError }
      try await Task.sleep(for: .milliseconds(120))
      let samples: [Float]
      if let sample {
        let end = min(cursor + 1920, sample.count)
        samples = Array(sample[cursor..<end])
      } else {
        samples = try audio?.read() ?? []
      }
      cursor += samples.count
      elapsed = Int(start.duration(to: .now).components.seconds)
      let peak = Double(samples.reduce(Float.zero) { max($0, abs($1)) })
      meter.removeFirst()
      meter.append(min(1, sqrt(peak) * 1.7))
      if peak > 0.001 { lastSound = .now }
      if !caption.isEmpty && Date.now.timeIntervalSince(lastCaption) > 5 {
        caption = ""
        hiddenCount = transcript.segments.count
      }
      if !demo {
        let nextHint =
          Date.now.timeIntervalSince(lastSound) > 10
          ? "No audio detected. Check playback and audio access."
          : (stream.partials ? "Listening…" : "Waiting for a pause in speech…")
        if hint != nextHint { hint = nextHint }
      }
      if !samples.isEmpty { try await hex.push(stream, samples) }
      if let sample, cursor >= sample.count { break }
    }
    if let audio { try await hex.push(stream, audio.finish()) }
    if let listeningError { throw listeningError }
  }

  private func receive(_ event: StreamEvent) {
    guard !Task.isCancelled else { return }
    transcript.apply(event)
    let previous = transcript.segments.dropFirst(hiddenCount).suffix(2).map(\.text)
    let line = (previous + [transcript.draft]).filter { !$0.isEmpty }.joined(separator: " ")
    if !line.isEmpty && line != caption {
      caption = line
      lastCaption = .now
    }
  }

  nonisolated private static func sampleAudio() async throws -> [Float] {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).aiff")
    defer { try? FileManager.default.removeItem(at: file) }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    process.arguments = [
      "-o", file.path, "-r", "160",
      "Welcome to Live Caption. This is a sample of how captions appear while you watch a video. You can drag the captions anywhere on your screen.",
    ]
    try process.run()
    process.waitUntilExit()
    return try Resampler.readMonoFile(file)
  }

  func save(_ format: Transcript.Format) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "LiveCaption.\(format.rawValue)"
    panel.allowedContentTypes = [UTType(filenameExtension: format.rawValue) ?? .plainText]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try transcript.export(format).write(to: url, atomically: true, encoding: .utf8)
    } catch {
      message = error.localizedDescription
    }
  }
}
