import Foundation

public struct Segment: Decodable, Identifiable, Sendable {
  public var id: Int { segment }
  public let segment: Int
  public let startMs: Int
  public let endMs: Int
  public let text: String
}

public struct Transcript: Sendable {
  public private(set) var segments: [Segment] = []
  public private(set) var draft = ""
  private var draftID = -1

  public let keepingHistory: Bool

  public init(keepingHistory: Bool = false) {
    self.keepingHistory = keepingHistory
  }

  // A closed session without consent must leave no transcript, even if
  // Hex sent a final result or the session ended on an error.
  public mutating func endSession() {
    if !keepingHistory { self = Transcript() }
  }

  public mutating func apply(_ event: StreamEvent) {
    guard let id = event.segment, id > (segments.last?.id ?? -1) else { return }
    if event.type == "partial", id >= draftID {
      draftID = id
      draft = ((event.stable ?? "") + (event.tentative ?? ""))
        .trimmingCharacters(in: .whitespacesAndNewlines)
    } else if event.type == "segment", let start = event.startMs,
      let end = event.endMs, let text = event.text
    {
      segments.append(Segment(segment: id, startMs: start, endMs: end, text: text))
      if !keepingHistory, segments.count > 2 { segments.removeFirst() }
      if draftID <= id { draft = "" }
    }
  }

  public mutating func finalize(_ finished: [Segment]) {
    segments = keepingHistory ? finished : []
    draft = ""
    draftID = -1
  }

  public var text: String {
    (segments.map(\.text) + [draft]).filter { !$0.isEmpty }.joined(separator: "\n")
  }

  public var latest: String {
    (segments.suffix(2).map(\.text) + [draft]).filter { !$0.isEmpty }.joined(separator: " ")
  }

  public enum Format: String, CaseIterable, Sendable { case txt, srt, vtt }

  public func export(_ format: Format) -> String {
    guard keepingHistory else { return "" }
    if format == .txt { return text + "\n" }
    func time(_ ms: Int) -> String {
      String(
        format: "%02d:%02d:%02d%@%03d", ms / 3_600_000, ms / 60000 % 60,
        ms / 1000 % 60, format == .srt ? "," : ".", ms % 1000)
    }
    var result = format == .vtt ? "WEBVTT\n\n" : ""
    var number = 1
    for segment in segments {
      let lines = Self.wrap(segment.text)
      guard !lines.isEmpty else { continue }
      // Hex supplies window timestamps, not word timings. Allocate long
      // windows proportionally so a single cue never fills the screen.
      let total = lines.reduce(0) { $0 + $1.count }
      var used = 0
      func instant() -> Int {
        segment.startMs + (segment.endMs - segment.startMs) * used / total
      }
      for i in stride(from: 0, to: lines.count, by: 2) {
        let start = instant()
        let group = lines[i..<min(lines.count, i + 2)]
        for line in group { used += line.count }
        let cue = group.joined(separator: "\n")
          .replacingOccurrences(of: "&", with: "&amp;")
          .replacingOccurrences(of: "<", with: "&lt;")
          .replacingOccurrences(of: ">", with: "&gt;")
        result += "\(number)\n\(time(start)) --> \(time(instant()))\n\(cue)\n\n"
        number += 1
      }
    }
    return result
  }

  private static func wrap(_ text: String) -> [String] {
    var lines: [String] = []
    var line = ""
    for word in text.split(whereSeparator: \.isWhitespace) {
      if !line.isEmpty && line.count + word.count + 1 > 42 {
        lines.append(line)
        line = ""
      }
      var rest = word
      while rest.count > 42 {
        lines.append(String(rest.prefix(42)))
        rest = rest.dropFirst(42)
      }
      line += (line.isEmpty ? "" : " ") + rest
    }
    if !line.isEmpty { lines.append(line) }
    return lines
  }
}
