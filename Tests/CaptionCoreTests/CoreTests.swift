import AudioRing
import Foundation
import Testing

@testable import CaptionCore

private func event(_ json: String) throws -> StreamEvent {
  try JSONDecoder().decode(StreamEvent.self, from: Data(json.utf8))
}

@Test func revisionsAndReplay() throws {
  var transcript = Transcript(keepingHistory: true)
  transcript.apply(
    try event(#"{"type":"partial","segment":0,"stable":"Hello","tentative":" worm"}"#))
  #expect(transcript.text == "Hello worm")
  transcript.apply(
    try event(#"{"type":"partial","segment":0,"stable":"Hello","tentative":" world"}"#))
  #expect(transcript.text == "Hello world")
  let final = try event(
    #"{"type":"segment","segment":0,"text":"Hello world!","startMs":0,"endMs":3456}"#)
  transcript.apply(final)
  transcript.apply(final)
  transcript.apply(try event(#"{"type":"partial","segment":0,"stable":"Late"}"#))
  #expect(transcript.draft.isEmpty)
  #expect(transcript.text == "Hello world!")
  transcript.apply(try event(#"{"type":"partial","segment":3,"stable":"Next"}"#))
  transcript.apply(
    try event(#"{"type":"segment","segment":2,"text":"Two.","startMs":4000,"endMs":5000}"#))
  #expect(transcript.text == "Hello world!\nTwo.\nNext")
  transcript.finalize([])
  #expect(transcript.text.isEmpty)
}

@Test func subtitleFormats() {
  var transcript = Transcript(keepingHistory: true)
  transcript.finalize([
    Segment(segment: 1, startMs: 3_661_002, endMs: 3_662_345, text: "One < two & three")
  ])
  #expect(transcript.export(.txt) == "One < two & three\n")
  #expect(
    transcript.export(.srt) == "1\n01:01:01,002 --> 01:01:02,345\nOne &lt; two &amp; three\n\n")
  #expect(
    transcript.export(.vtt)
      == "WEBVTT\n\n1\n01:01:01.002 --> 01:01:02.345\nOne &lt; two &amp; three\n\n")
}

@Test func longCuesPreserveWindowAndWords() {
  var transcript = Transcript(keepingHistory: true)
  let long = String(repeating: "音", count: 168)
  transcript.finalize([Segment(segment: 0, startMs: 300, endMs: 6300, text: long)])
  let cues = transcript.export(.srt)
  #expect(cues.contains("00:00:00,300 --> 00:00:03,300"))
  #expect(cues.contains("00:00:03,300 --> 00:00:06,300"))
  #expect(cues.filter { $0 == "音" }.count == 168)
}

@Test(arguments: [44100, 48000, 96000, 16000])
func resamplingMaintainsCadence(rate: Int) throws {
  let resampler = try Resampler(rate: Double(rate))
  var samples = [Float]()
  for index in 0..<10 {
    let input = (0..<rate / 10).map { i in
      Float(sin(2 * Double.pi * 440 * Double(index * rate / 10 + i) / Double(rate)))
    }
    samples += try resampler.convert(input)
    #expect(abs(samples.count - (index + 1) * 1600) < 1000)
  }
  samples += try resampler.finish()
  #expect(abs(samples.count - 16000) < 100)
  #expect(samples.allSatisfy { $0.isFinite })
  let crossings = zip(samples, samples.dropFirst()).filter { $0 <= 0 && $1 > 0 }
  #expect(abs(crossings.count - 440) < 5)
}

@Test func ringWrapAndOverflow() throws {
  let ring = try #require(ringCreate())
  defer { ringDestroy(ring) }
  var dest = [Float](repeating: 0, count: 10000)
  for n in 0..<80 {
    let src = (0..<10000).map { Float($0 + n) }
    ringPush(ring, src, src.count)
    let count = ringPop(ring, &dest, dest.count)
    #expect(count == dest.count)
    #expect(src == dest)
  }
  #expect(!ringFailed(ring))
  for _ in 0..<60 { ringPush(ring, dest, dest.count) }
  #expect(ringFailed(ring))
}

@Test func liveOnlyIsBoundedAndDoesNotExport() throws {
  var history = Transcript()
  for id in 0..<100 {
    history.apply(
      try event(#"{"type":"segment","segment":\#(id),"text":"word","startMs":0,"endMs":100}"#))
  }
  #expect(history.segments.map(\.id) == [98, 99])
  history.apply(try event(#"{"type":"partial","segment":100,"stable":"draft"}"#))
  #expect(history.latest == "word word draft")
  for format in Transcript.Format.allCases { #expect(history.export(format).isEmpty) }
  let last = history.segments
  history.endSession()
  #expect(history.text.isEmpty)
  history.finalize(last)
  #expect(history.text.isEmpty)
}

@Test func optInKeepsFinalTranscriptOnlyForThatSession() {
  var history = Transcript(keepingHistory: true)
  history.finalize([Segment(segment: 0, startMs: 0, endMs: 200, text: "Saved")])
  history.endSession()
  #expect(history.export(.txt) == "Saved\n")
  #expect(!Transcript().keepingHistory)
}
