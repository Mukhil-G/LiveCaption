import Foundation
import Testing

@testable import CaptionCore

@Test func requireWordAgreement() {
  var agreement = Agreement()
  #expect(agreement.accept("Welcome to live cat", at: 0) == "")
  #expect(agreement.accept("Welcome to Live Captions.", at: 2000) == "Welcome to Live")
  #expect(
    agreement.accept("Welcome to live captions today", at: 4000) == "Welcome to live captions")
  #expect(agreement.accept("Welcome", at: 6000) == "")
  #expect(agreement.accept("Welcome to live", at: 8000) == "")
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
    #expect(window.samples.count <= 80000)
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

@Test func waitForLastWordBeforeDisplayingIt() {
  var agreement = Agreement()
  #expect(agreement.accept("Follow the", at: 4800).isEmpty)
  #expect(agreement.accept("follow the", at: 6080) == "follow")
  #expect(agreement.accept("follow the", at: 7360).isEmpty)
  #expect(agreement.accept("Follow the", at: 8000) == "Follow the")
  #expect(agreement.accept("follow the.", at: 9280).isEmpty)
}

@Test func olderSpellingChangesDoNotStallNewWords() {
  var agreement = Agreement()
  _ = agreement.accept("Jon said we should go", at: 5000)
  #expect(agreement.accept("Jon said we should go", at: 6280) == "Jon said we should")
  #expect(agreement.accept("John said we should go now", at: 7560) == "Jon said we should go")
  #expect(
    agreement.accept("John said we should go now please", at: 8840) == "John said we should go now")
}

@Test func waitWhenAnchorRepeats() {
  var agreement = Agreement()
  let first = "Jon said we should stop"
  _ = agreement.accept(first, at: 5000)
  _ = agreement.accept(first, at: 6280)
  #expect(agreement.accept("John said we should stop he said we should wait", at: 7560).isEmpty)
}

@Test func chooseQuietCutAndCoalesceFrames() {
  var window = PreviewWindow()
  var source = [Float](repeating: 0.25, count: 80320)
  source.replaceSubrange(23360..<23680, with: repeatElement(0, count: 320))
  window.append(source)
  #expect(window.samples.count == source.count - 23520)
  #expect(window.samples.first == 0)
  #expect(window.next() != nil)
  for _ in 0..<3 {
    window.append([Float](repeating: 0.25, count: 320))
    #expect(window.next() == nil)
  }
  window.append([Float](repeating: 0.25, count: 320))
  #expect(window.next() != nil)
}

@Test func uncertainOpeningNeedsMoreContext() {
  var agreement = Agreement()
  for (index, draft) in [
    "free", "please", "fleece set", "fleece set", "fleece and", "please send the",
  ].enumerated() {
    #expect(agreement.accept(draft, at: 4800 + index * 1280).isEmpty)
  }
  #expect(agreement.accept("Please send the", at: 12480) == "Please send")

  var short = Agreement()
  _ = short.accept("free", at: 4800)
  _ = short.accept("please", at: 6080)
  #expect(short.accept("Please", at: 9600) == "Please")
}
