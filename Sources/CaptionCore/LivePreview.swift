import Foundation

// A separate Hex engine avoids preempting the dictation engine's live stream
// on every short clip. The stdin lease ends with the service, even on crash.
private final class PreviewEngine: Sendable {
  let hex: Hex
  private let process: Process
  private let lease: FileHandle

  init(executable: URL) throws {
    let child = Process()
    let input = Pipe()
    let output = Pipe()
    child.executableURL = executable
    child.arguments = ["service", "--embedded"]
    child.standardInput = input
    child.standardOutput = output
    child.standardError = FileHandle.nullDevice
    try child.run()
    do {
      let handle = output.fileHandleForReading
      var ready = Data()
      let deadline = ContinuousClock.now + .seconds(4)
      while ready.count < 16384 && ContinuousClock.now < deadline {
        try Task.checkCancellation()
        var fd = pollfd(fd: handle.fileDescriptor, events: Int16(POLLIN), revents: 0)
        if poll(&fd, 1, 50) == 0 { continue }
        var bytes = [UInt8](repeating: 0, count: 16384)
        let count = Darwin.read(fd.fd, &bytes, bytes.count)
        guard count > 0 else { break }
        ready.append(contentsOf: bytes.prefix(count))
        if ready.contains(10) { break }
      }
      hex = try Hex(handshake: ready, pid: child.processIdentifier)
      process = child
      lease = input.fileHandleForWriting
    } catch {
      try? input.fileHandleForWriting.close()
      if child.isRunning { child.terminate() }
      throw error
    }
  }

  deinit { try? lease.close() }
}

// Retain only the warm helper across sessions, never a session's audio buffer.
@MainActor
public final class PreviewService {
  fileprivate let startup: Task<PreviewEngine, Error>

  public init(executable: URL) {
    startup = Task.detached(priority: .userInitiated) {
      let engine = try PreviewEngine(executable: executable)
      try Task.checkCancellation()
      try await engine.hex.preparePreview()
      return engine
    }
  }

  public func ready() async throws {
    _ = try await startup.value
  }

  deinit { startup.cancel() }
}

// Only show words that survive a second decode with more audio. The newest
// token is often half a word, even when the decoder has supplied punctuation.
struct Agreement {
  private var previous: [String] = []
  private var displayed = 0

  mutating func accept(_ text: String) -> String {
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    defer { previous = words }
    func key(_ word: String) -> String {
      word.lowercased().filter { $0.isLetter || $0.isNumber }
    }
    var end = 0
    while end < min(previous.count, words.count) {
      let token = key(words[end])
      guard !token.isEmpty, token == key(previous[end]) else { break }
      end += 1
    }
    guard end >= displayed else { return "" }
    displayed = end
    return words.prefix(end).joined(separator: " ")
  }
}

struct PreviewWindow {
  static let rate = 16000
  private(set) var samples = [Float]()
  private(set) var end = 0
  private(set) var revision = 0
  private var lastSound = 0
  private var requested = 0
  private var committed = 0

  mutating func append(_ chunk: [Float]) {
    let rate = Self.rate
    end += chunk.count
    samples.append(contentsOf: chunk)
    // Skip silence without affecting the real stream. Retain a short lead-in.
    if chunk.contains(where: { abs($0) > 0.002 }) { lastSound = end }
    if end - lastSound > rate && samples.count > rate / 4 {
      trim(before: end - rate / 4)
    } else if samples.count > 6 * rate {
      // Shift infrequently, keeping four seconds of overlapping context.
      trim(before: end - 4 * rate)
    }
  }

  mutating func commit(through ms: Int) {
    let boundary = min(ms * 16, end)
    if boundary <= committed { return }
    committed = boundary
    trim(before: boundary)
  }

  private mutating func trim(before index: Int) {
    let remove = index - (end - samples.count)
    if remove > 0 {
      samples.removeFirst(remove)
      revision += 1
    }
  }

  mutating func next() -> [Float]? {
    guard lastSound > committed, end - lastSound < 12000, samples.count >= 4800,
      end - requested >= (samples.count < 16000 ? 1920 : 2880)
    else { return nil }
    requested = end
    return samples
  }
}

@MainActor
public final class LivePreview {
  public static func supports(_ stream: StreamInfo) -> Bool {
    stream.model == "parakeet_unified_en" && stream.language == "en"
  }

  private var window = PreviewWindow()
  private var agreement = Agreement()
  private var revision = -1
  private var engine: PreviewEngine?
  private var job: Task<Void, Never>?
  private let receive: (String) -> Void
  private let failed: () -> Void

  public init(
    service: PreviewService, receive: @escaping (String) -> Void, failed: @escaping () -> Void
  ) {
    self.receive = receive
    self.failed = failed
    job = Task { [weak self] in
      do {
        let engine = try await service.startup.value
        guard !Task.isCancelled, let self else { return }
        self.engine = engine
        self.job = nil
        self.schedule()
      } catch {
        if !Task.isCancelled { self?.disable() }
      }
    }
  }

  public func append(_ chunk: [Float]) {
    window.append(chunk)
    schedule()
  }

  public func commit(through ms: Int) {
    window.commit(through: ms)
  }

  public func stop() {
    job?.cancel()
    job = nil
    engine = nil
  }

  private func disable() {
    stop()
    failed()
  }

  // Coalesce incoming frames instead of building a queue behind a slow GPU.
  private func schedule() {
    guard job == nil, let engine, let clip = window.next() else { return }
    let version = window.revision
    let offset = window.end
    job = Task { [weak self] in
      do {
        // Give the first consonant 40 ms of left context even if recording
        // started mid-speech. The authoritative stream gets unmodified samples.
        let text = try await engine.hex.preview([Float](repeating: 0, count: 640) + clip)
        guard let self, !Task.isCancelled else { return }
        if self.window.revision == version, self.window.end - offset < 8000 {
          if self.revision != version {
            self.agreement = Agreement()
            self.revision = version
          }
          let draft = self.agreement.accept(text)
          if !draft.isEmpty { self.receive(draft) }
        }
        self.job = nil
        self.schedule()
      } catch {
        if !Task.isCancelled { self?.disable() }
      }
    }
  }
}
