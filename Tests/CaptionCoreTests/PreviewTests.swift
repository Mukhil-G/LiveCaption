import Foundation
import Testing

@testable import CaptionCore

@Test func requireWordAgreement() {
  var agreement = Agreement()
  #expect(agreement.accept("Welcome to live cat") == "")
  #expect(agreement.accept("Welcome to Live Captions.") == "Welcome to Live")
  #expect(agreement.accept("Welcome to live captions today") == "Welcome to live captions")
  #expect(agreement.accept("Welcome") == "")
  #expect(agreement.accept("Welcome to live") == "")
}

@Test func skipSilenceAndRetainContext() {
  var window = PreviewWindow()
  for _ in 0..<100 { window.append([Float](repeating: 0, count: 960)) }
  #expect(window.next() == nil)
  #expect(window.samples.count <= 4000)
  window.append([Float](repeating: 0.25, count: 4800))
  #expect(window.next()?.suffix(4800).allSatisfy { $0 == 0.25 } == true)
  #expect(window.next() == nil)
  let old = window.revision
  window.commit(through: 6300)
  #expect(window.revision > old)
  #expect(window.samples.isEmpty)
  #expect(window.next() == nil)
}

@Test func boundedPreviewWithLateCommit() {
  var window = PreviewWindow()
  for _ in 0..<200 {
    window.append([Float](repeating: 0.25, count: 960))
    #expect(window.samples.count <= 96000)
  }
  let previous = window.samples.count
  window.commit(through: 2000)
  #expect(window.samples.count == previous)
  window.commit(through: 11500)
  #expect(window.samples.count == 8000)
  #expect(window.next()?.count == 8000)
}

@Test func floatWaveKeepsOriginalSamples() {
  let pcm: [Float] = [-1, 0, 0.1, 0.95, 1]
  let wave = Hex.wave(pcm)
  #expect(wave.count == 44 + pcm.count * 4)
  #expect(String(decoding: wave.prefix(4), as: UTF8.self) == "RIFF")
  #expect(wave[20] == 3)
  #expect(wave[22] == 1)
  #expect(wave[24] == 0x80 && wave[25] == 0x3e)
  #expect(wave[34] == 32)
  #expect(wave.dropFirst(44) == pcm.withUnsafeBytes { Data($0) })
}

@Test func ephemeralHelperChecksIdentity() throws {
  func hello(_ url: String) -> Data {
    Data(
      #"{"type":"ready","pid":123,"url":"\#(url)","token":"abcdefghijklmnopqrstuvwxyz123456"}"#.utf8
    )
  }
  let valid = hello("http://127.0.0.1:3001")
  _ = try Hex(handshake: valid, pid: 123)
  #expect(throws: CaptionError.self) { try Hex(handshake: valid, pid: 124) }
  #expect(throws: CaptionError.self) {
    try Hex(handshake: hello("http://example.org:3001"), pid: 123)
  }
}
