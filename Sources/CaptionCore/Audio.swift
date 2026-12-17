import AVFoundation
import AudioRing
import CoreAudio

public final class Resampler {
  private let converter: AVAudioConverter

  public init(rate: Double) throws {
    guard rate >= 8000, rate <= 384000,
      let input = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
      let output = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1),
      let converter = AVAudioConverter(from: input, to: output)
    else {
      throw CaptionError("Unsupported audio sample rate. Try another output device.")
    }
    self.converter = converter
  }

  public func convert(_ samples: [Float]) throws -> [Float] {
    guard !samples.isEmpty else { return [] }
    let format = converter.inputFormat
    let capacity = AVAudioFrameCount(ceil(Double(samples.count) * 16000 / format.sampleRate)) + 512
    guard
      let input = AVAudioPCMBuffer(
        pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
      let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity)
    else {
      throw CaptionError("Couldn’t allocate the audio conversion buffers.")
    }
    input.frameLength = input.frameCapacity
    input.floatChannelData![0].update(from: samples, count: samples.count)
    var error: NSError?
    nonisolated(unsafe) var supplied = false
    let status = converter.convert(to: output, error: &error) { _, state in
      if supplied {
        state.pointee = .noDataNow
        return nil
      }
      supplied = true
      state.pointee = .haveData
      return input
    }
    if let error { throw error }
    guard status != .error else { throw CaptionError("Couldn’t convert system audio.") }
    return Array(
      UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
  }

  public func finish() throws -> [Float] {
    guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: 4096)
    else { throw CaptionError("Couldn’t flush audio.") }
    var error: NSError?
    var result: [Float] = []
    repeat {
      let status = converter.convert(to: output, error: &error) { _, state in
        state.pointee = .endOfStream
        return nil
      }
      if let error { throw error }
      result += UnsafeBufferPointer(
        start: output.floatChannelData![0], count: Int(output.frameLength))
      if status != .haveData || output.frameLength == 0 { break }
    } while true
    return result
  }

  public static func readMonoFile(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    guard file.processingFormat.channelCount == 1, file.length > 0, file.length < 5_000_000,
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat,
        frameCapacity: AVAudioFrameCount(file.length))
    else {
      throw CaptionError("Expected a short mono sample.")
    }
    try file.read(into: buffer)
    let pcm = Array(
      UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    let resampler = try Resampler(rate: file.processingFormat.sampleRate)
    return try resampler.convert(pcm) + resampler.finish()
  }
}

public final class SystemAudio {
  private var tap: AudioObjectID = 0
  private var aggregate: AudioObjectID = 0
  private var io: AudioDeviceIOProcID?
  private let ring: OpaquePointer
  private var resampler: Resampler?
  private var buffer = [Float](repeating: 0, count: 65536)

  public init() throws {
    guard let ring = ringCreate() else { throw CaptionError("Couldn’t allocate audio buffers.") }
    self.ring = ring
    let description = CATapDescription(monoGlobalTapButExcludeProcesses: [])
    description.name = "LiveCaption"
    description.isPrivate = true
    description.muteBehavior = .unmuted
    try check(AudioHardwareCreateProcessTap(description, &tap))
    var property = AudioObjectPropertyAddress(
      mSelector: kAudioTapPropertyFormat,
      mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var format = AudioStreamBasicDescription()
    var size = UInt32(MemoryLayout.size(ofValue: format))
    try check(AudioObjectGetPropertyData(tap, &property, 0, nil, &size, &format))
    guard format.mFormatID == kAudioFormatLinearPCM, format.mBitsPerChannel == 32,
      format.mFormatFlags & kAudioFormatFlagIsFloat != 0, format.mChannelsPerFrame == 1
    else {
      throw CaptionError("This output doesn’t support mono audio capture. Try built-in speakers.")
    }
    resampler = try Resampler(rate: format.mSampleRate)
    let spec: [String: Any] = [
      kAudioAggregateDeviceNameKey: "LiveCaption",
      kAudioAggregateDeviceUIDKey: "livecaption.\(UUID().uuidString)",
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceTapAutoStartKey: true,
      kAudioAggregateDeviceTapListKey: [
        [
          kAudioSubTapUIDKey: description.uuid.uuidString,
          kAudioSubTapDriftCompensationKey: true,
        ]
      ],
    ]
    try check(AudioHardwareCreateAggregateDevice(spec as CFDictionary, &aggregate))
    try check(ringAttach(ring, aggregate, &io))
    try check(AudioDeviceStart(aggregate, io))
  }

  private func check(_ status: OSStatus) throws {
    guard status == noErr else {
      throw CaptionError(
        "Can’t capture audio (\(status)). Allow LiveCaption in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen the app."
      )
    }
  }

  public func read() throws -> [Float] {
    if ringFailed(ring) {
      throw CaptionError("Audio capture fell behind or the output changed. Start captions again.")
    }
    let count = ringPop(ring, &buffer, buffer.count)
    return try resampler?.convert(Array(buffer.prefix(count))) ?? []
  }

  public func finish() throws -> [Float] {
    if let io {
      AudioDeviceStop(aggregate, io)
      AudioDeviceDestroyIOProcID(aggregate, io)
      self.io = nil
    }
    var remaining = [Float]()
    while true {
      let count = ringPop(ring, &buffer, buffer.count)
      if count == 0 { break }
      remaining += try resampler?.convert(Array(buffer.prefix(count))) ?? []
    }
    return try remaining + (resampler?.finish() ?? [])
  }

  deinit {
    if let io {
      AudioDeviceStop(aggregate, io)
      AudioDeviceDestroyIOProcID(aggregate, io)
    }
    if aggregate != 0 { AudioHardwareDestroyAggregateDevice(aggregate) }
    if tap != 0 { AudioHardwareDestroyProcessTap(tap) }
    ringDestroy(ring)
  }
}
