import Foundation

public struct CaptionError: LocalizedError, Sendable {
  public let errorDescription: String?
  public init(_ message: String) { errorDescription = message }

  static func remote(_ code: String) -> CaptionError {
    switch code {
    case "stream-busy":
      CaptionError("Another app is using Hex’s one live stream. End that session and try again.")
    case "model-not-loaded", "engine-unavailable", "model-changed":
      CaptionError("Select a local model like Parakeet in Hex, enable dictation, then start again.")
    case "lease-expired", "stream-backlog-full":
      CaptionError("Hex fell behind. Start again with a faster model or finish your dictation.")
    case "401", "hex-quitting", "stream-not-found":
      CaptionError("Connection lost. Reopen Hex and start captions again.")
    default:
      CaptionError("Hex returned \(code). Check your dictation model and try again.")
    }
  }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

public struct StreamInfo: Decodable, Sendable {
  let id: Int
  let ownerToken: String
  public let model: String
  public let language: String
  public let partials: Bool
}

public struct StreamEvent: Decodable, Sendable {
  public let type: String
  let segment: Int?
  let stable: String?
  let tentative: String?
  let text: String?
  let startMs: Int?
  let endMs: Int?
  let code: String?
}

public struct Hex: Sendable {
  private struct Endpoint: Decodable {
    let port: UInt16
    let token: String
  }

  private let endpoint: Endpoint
  private static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpShouldSetCookies = false
    config.connectionProxyDictionary = [:]
    config.timeoutIntervalForResource = .greatestFiniteMagnitude
    return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
  }()

  public init() throws {
    let folder =
      ProcessInfo.processInfo.environment["HEX_APPLICATION_SUPPORT_DIR"]
      .map { URL(fileURLWithPath: $0, isDirectory: true) }
      ?? URL.applicationSupportDirectory.appending(path: "hex")
    let url = folder.appending(path: "local-api.json")
    guard let data = try? Data(contentsOf: url),
      let value = try? JSONDecoder().decode(Endpoint.self, from: data),
      value.port > 0, value.token.count >= 32,
      !value.token.contains(where: { $0.isWhitespace })
    else {
      throw CaptionError("Open Hex on this Mac and finish setting up dictation.")
    }
    endpoint = value
  }

  private func request(
    _ path: String, _ stream: StreamInfo? = nil, method: String = "POST",
    body: Data? = nil, timeout: Double = 5
  ) -> URLRequest {
    let route = stream.map { "streams/\($0.id)/" } ?? ""
    let url = URL(string: "http://127.0.0.1:\(endpoint.port)/\(route)\(path)")!
    var req = URLRequest(url: url, timeoutInterval: timeout)
    req.httpMethod = method
    req.setValue("Bearer \(endpoint.token)", forHTTPHeaderField: "Authorization")
    if let stream {
      req.setValue(stream.ownerToken, forHTTPHeaderField: "X-Hex-Stream-Token")
    }
    if let body {
      req.httpBody = body
      req.setValue(
        path == "audio" ? "application/octet-stream" : "application/json",
        forHTTPHeaderField: "Content-Type")
    }
    return req
  }

  private func send(_ request: URLRequest) async throws -> Data {
    struct Failure: Decodable { let code: String }
    let (data, response) = try await Self.session.data(for: request)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200...299).contains(status) else {
      let message = try? JSONDecoder().decode(Failure.self, from: data)
      throw CaptionError.remote(message?.code ?? String(status))
    }
    return data
  }

  public func check() async throws {
    struct Capabilities: Decodable { let streams: Bool? }
    let data = try await send(request("capabilities", method: "GET", timeout: 2))
    guard try JSONDecoder().decode(Capabilities.self, from: data).streams == true else {
      throw CaptionError("Update Hex and enable its dictation listener to use live streams.")
    }
  }

  public func begin() async throws -> StreamInfo {
    let body = Data(#"{"sampleFormat":"f32le","sampleRate":16000}"#.utf8)
    let response = try await send(request("streams", body: body))
    return try JSONDecoder().decode(StreamInfo.self, from: response)
  }

  public func push(_ stream: StreamInfo, _ samples: [Float]) async throws {
    // Little-endian on Apple silicon. Keep each POST below Hex's 256 KiB limit.
    for offset in stride(from: 0, to: samples.count, by: 64000) {
      let slice = samples[offset..<min(offset + 64000, samples.count)]
      let body = slice.withUnsafeBytes { Data($0) }
      _ = try await send(request("audio", stream, body: body))
    }
  }

  public func heartbeat(_ stream: StreamInfo) async throws {
    _ = try await send(request("heartbeat", stream))
  }

  public func finish(_ stream: StreamInfo) async throws -> [Segment] {
    struct Result: Decodable { let segments: [Segment] }
    let data = try await send(request("finish", stream, timeout: 125))
    return try JSONDecoder().decode(Result.self, from: data).segments
  }

  public func cancel(_ stream: StreamInfo) async {
    _ = try? await send(request("cancel", stream, timeout: 2))
  }

  public func listen(_ stream: StreamInfo, receive: @Sendable (StreamEvent) async -> Void)
    async throws
  {
    let req = request("events", stream, method: "GET", timeout: 40)
    let (bytes, response) = try await Self.session.bytes(for: req)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw CaptionError("Couldn’t subscribe to Hex captions. Start again.")
    }
    for try await line in bytes.lines where line.hasPrefix("data:") {
      try Task.checkCancellation()
      let event = try JSONDecoder().decode(StreamEvent.self, from: Data(line.dropFirst(5).utf8))
      switch event.type {
      case "final": return
      case "error", "cancelled": throw CaptionError.remote(event.code ?? event.type)
      case "partial", "segment": await receive(event)
      default: continue
      }
    }
    throw CaptionError("Hex closed the live stream. Start captions again.")
  }
}
