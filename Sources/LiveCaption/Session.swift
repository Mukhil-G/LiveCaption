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
  private(set) var transcript = Transcript()
  var saveTranscript = false
  private(set) var savedName: String?
  var hasTranscript: Bool { !active && transcript.keepingHistory && !transcript.text.isEmpty }

  func clearTranscript() {
    guard !active else { return }
    transcript = Transcript()
    savedName = nil
  }
  var caption = ""
  var fastEnabled = UserDefaults.standard.object(forKey: "fastEnabled") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(fastEnabled, forKey: "fastEnabled")
      if !fastEnabled { service = nil } else { Task { await refresh() } }
    }
  }
  private var fastDraft = ""
  var displayDraft: String { fastDraft.isEmpty ? transcript.draft : fastDraft }
  @ObservationIgnored private var service: PreviewService?
  @ObservationIgnored private var preview: LivePreview?
  @ObservationIgnored private var lastPreview = Date.distantPast
  @ObservationIgnored private var startTime = ContinuousClock.now
  @ObservationIgnored private(set) var firstCaptionMS: Int?
  @ObservationIgnored private(set) var firstSoundMS: Int?
  @ObservationIgnored private(set) var firstNativeMS: Int?

  private var measuredMS: Int {
    let parts = startTime.duration(to: .now).components
    return Int(parts.seconds) * 1000 + Int(parts.attoseconds / 1_000_000_000_000_000)
  }

  @ObservationIgnored private var playbackMS: Int?
  @ObservationIgnored private var welcomeMS: Int?

  func markPlayback() { playbackMS = measuredMS }

  #if DEBUG
    var replay: URL?
  #endif
  func displayedCaption(_ lines: String) {
    #if DEBUG
      if demo && replay != nil {
        print("FRAME", measuredMS, lines.replacingOccurrences(of: "\n", with: " "))
      }
    #endif
    if let playbackMS, welcomeMS == nil, caption.localizedCaseInsensitiveContains("welcome") {
      welcomeMS = measuredMS - playbackMS
    }
    if firstCaptionMS == nil, caption.contains(where: { $0.isLetter || $0.isNumber }) {
      firstCaptionMS = measuredMS
    }
  }

  func printTiming() {
    if let playbackMS {
      print(
        "Playback launched at", playbackMS, "ms. First expected word after launch (ms):",
        welcomeMS ?? -1)
    }
    print(
      "From capture start (ms): sound", firstSoundMS ?? -1, "overlay", firstCaptionMS ?? -1,
      "native", firstNativeMS ?? -1, engine)
  }
  var hint = ""
  var elapsed = 0
  var level = 0.0
  @ObservationIgnored var dashboardVisible = true
  var adjusting = false
  var size = UserDefaults.standard.object(forKey: "size") as? Double ?? 28 {
    didSet { UserDefaults.standard.set(size, forKey: "size") }
  }
  var opacity = UserDefaults.standard.object(forKey: "opacity") as? Double ?? 0.88 {
    didSet { UserDefaults.standard.set(opacity, forKey: "opacity") }
  }

  @ObservationIgnored var showOverlay: () -> Void = {}
  @ObservationIgnored var hideOverlay: () -> Void = {}
  @ObservationIgnored var dismissWindow: () -> Void = {}
  @ObservationIgnored var minimizeWindow: () -> Void = {}
  @ObservationIgnored var showAbout: () -> Void = {}
  @ObservationIgnored var showWindow: () -> Void = {}
  @ObservationIgnored private var listeningError: Error?
  @ObservationIgnored private var lastCaption = Date.distantPast
  @ObservationIgnored private var lastSound = Date.distantPast
  @ObservationIgnored private var stopRequested = false
  @ObservationIgnored private var hiddenThrough = -1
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
    guard
      NSApp.windows.contains(where: {
        $0.isVisible && !$0.isMiniaturized && $0.title == "LiveCaption"
      })
    else {
      service = nil
      return
    }
    do {
      let hex = try Hex()
      try await hex.check()
      guard !active else { return }
      connected = true
      if fastEnabled, service == nil, let executable = hexExecutable,
        (try? await hex.hasPreviewModel()) == true, !active, fastEnabled, service == nil
      {
        service = PreviewService(executable: executable)
      }
    } catch {
      if !active {
        connected = false
        service = nil
      }
    }
  }

  private var hexExecutable: URL? {
    NSRunningApplication.runningApplications(withBundleIdentifier: "anomaly.hex")
      .first?.executableURL
  }

  func start(demo: Bool = false) {
    guard !active else { return }
    if hasTranscript && savedName == nil {
      let alert = NSAlert()
      alert.messageText = "Discard the previous transcript?"
      alert.informativeText = "Starting a new session clears the unsaved text."
      alert.addButton(withTitle: "Keep transcript")
      alert.addButton(withTitle: "Discard and start")
      guard alert.runModal() == .alertSecondButtonReturn else { return }
    }
    self.demo = demo
    message = nil
    listeningError = nil
    stopRequested = false
    phase = .preparing
    let retain = saveTranscript
    worker = Task { await run(retain: retain) }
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

  private func run(retain: Bool) async {
    var started = false
    defer {
      fastDraft = ""
      caption = ""
      saveTranscript = false
      if started { transcript.endSession() }
      phase = .idle
      level = 0
      worker = nil
      hideOverlay()
      showWindow()
      if started, retain, !demo, hasTranscript, message == nil, playbackMS == nil {
        save(.txt)
      }
    }
    do {
      let hex = try Hex()
      try await hex.check()
      connected = true
      let sample: [Float]?
      #if DEBUG
        if let replay, demo {
          sample = try Resampler.readMonoFile(replay)
        } else {
          sample = demo ? try await Self.sampleAudio() : nil
        }
      #else
        sample = demo ? try await Self.sampleAudio() : nil
      #endif
      guard !stopRequested else { return }
      let stream = try await hex.begin()
      do {
        guard !stopRequested else {
          await hex.cancel(stream)
          return
        }
        transcript = Transcript(keepingHistory: retain)
        savedName = nil
        started = true
        try await capture(hex, stream, sample)
        phase = .finishing
        if !retain {
          // No full text request for a live-only session.
          fastDraft = ""
          caption = ""
          transcript.endSession()
          hideOverlay()
          await hex.cancel(stream)
          return
        }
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
    if fastEnabled, LivePreview.supports(stream), let executable = hexExecutable {
      let warm = service ?? PreviewService(executable: executable)
      service = warm
      preview = LivePreview(
        service: warm,
        receive: { [weak self] draft in
          guard let self, self.phase == .live else { return }
          self.lastPreview = .now
          self.fastDraft = draft
          self.render()
        },
        failed: { [weak self] in
          self?.service = nil
          self?.preview = nil
          self?.fastDraft = ""
          self?.engine = self?.engine.replacingOccurrences(of: " · Fast", with: " · Standard") ?? ""
        })
    }
    defer {
      preview?.stop()
      preview = nil
    }
    let audio = try (sample == nil ? SystemAudio() : nil)
    try Task.checkCancellation()
    engine =
      stream.model.replacingOccurrences(of: "_", with: " ").capitalized
      + " · " + stream.language.uppercased() + (stream.partials ? "" : " · Segments only")
    engine += preview == nil ? " · Standard" : " · Fast"
    firstCaptionMS = nil
    firstSoundMS = nil
    firstNativeMS = nil
    fastDraft = ""
    lastPreview = .distantPast
    hiddenThrough = -1
    caption = ""
    hint = demo ? "Transcribing sample…" : "Listening for system audio…"
    elapsed = 0
    lastSound = .now
    lastCaption = .distantPast
    startTime = .now
    phase = .live
    adjusting = false
    showOverlay()
    var cursor = 0
    var outgoing = [Float]()
    let start = startTime
    // Collect short frames for the preview while preserving the 60 ms
    // delivery cadence of the full stream.
    let tick = preview == nil ? 60 : 20
    var deadline = start
    var peakWindow = 0.0
    var lastLevelUpdate = start
    while !stopRequested {
      try Task.checkCancellation()
      if let listeningError { throw listeningError }
      deadline += .milliseconds(tick)
      try await Task.sleep(until: deadline, clock: .continuous)
      if sample == nil && deadline < ContinuousClock.now - .milliseconds(60) {
        deadline = .now
      }
      let samples: [Float]
      if let sample {
        let end = min(cursor + tick * 16, sample.count)
        samples = Array(sample[cursor..<end])
      } else {
        samples = try audio?.read() ?? []
      }
      cursor += samples.count
      elapsed = Int(start.duration(to: .now).components.seconds)
      let peak = Double(samples.reduce(Float.zero) { max($0, abs($1)) })
      peakWindow = max(peakWindow, peak)
      if ContinuousClock.now - lastLevelUpdate >= .milliseconds(65) {
        // Peak of the input frames, relative to full scale. No audio tap while idle.
        if dashboardVisible && !adjusting {
          level = min(1, max(0, 1 + 20 * log10(max(peakWindow, 0.001)) / 60))
        }
        peakWindow = 0
        lastLevelUpdate = .now
      }
      if peak > 0.001 {
        lastSound = .now
        if firstSoundMS == nil { firstSoundMS = measuredMS }
      }
      if !caption.isEmpty && Date.now.timeIntervalSince(lastCaption) > 5 {
        caption = ""
        hiddenThrough = transcript.segments.last?.id ?? -1
      }
      if !demo {
        let nextHint =
          Date.now.timeIntervalSince(lastSound) > 10
          ? "No audio detected. Check playback and audio access."
          : (stream.partials ? "Listening…" : "Waiting for a pause in speech…")
        if hint != nextHint { hint = nextHint }
      }
      if !samples.isEmpty {
        preview?.append(samples)
        outgoing.append(contentsOf: samples)
        if outgoing.count >= 960 {
          try await hex.push(stream, outgoing)
          outgoing.removeAll(keepingCapacity: true)
        }
      }
      if let sample, cursor >= sample.count {
        #if DEBUG
          if replay != nil { print("END", measuredMS) }
        #endif
        break
      }
    }
    if !transcript.keepingHistory { return }
    if let audio { outgoing.append(contentsOf: try audio.finish()) }
    if !outgoing.isEmpty { try await hex.push(stream, outgoing) }
    if let listeningError { throw listeningError }
  }

  private func receive(_ event: StreamEvent) {
    guard !Task.isCancelled, phase == .live else { return }
    transcript.apply(event)
    if firstNativeMS == nil && transcript.latest.contains(where: { $0.isLetter || $0.isNumber }) {
      firstNativeMS = measuredMS
    }
    if event.type == "segment", let end = transcript.segments.last?.endMs {
      preview?.commit(through: end)
      fastDraft = ""
    } else if Date.now.timeIntervalSince(lastPreview) > 1.3 {
      fastDraft = ""
    }
    render()
  }

  private func render() {
    let previous = transcript.segments.suffix(2).filter { $0.id > hiddenThrough }.map(\.text)
    let line = (previous + [displayDraft]).filter { !$0.isEmpty }.joined(separator: " ")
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
    guard hasTranscript else { return }
    let panel = NSSavePanel()
    let timestamp = Date.now.ISO8601Format().replacingOccurrences(of: ":", with: "-")
    panel.nameFieldStringValue = "LiveCaption-\(timestamp).\(format.rawValue)"
    panel.allowedContentTypes = [UTType(filenameExtension: format.rawValue) ?? .plainText]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try transcript.export(format).write(to: url, atomically: true, encoding: .utf8)
      savedName = url.lastPathComponent
    } catch {
      message = error.localizedDescription
    }
  }
}
