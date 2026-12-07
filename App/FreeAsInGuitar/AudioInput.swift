import AVFoundation
import TunerCore
import os

/// The microphone: the only file that talks to the audio session and engine.
///
/// Two locks, each held only to read or swap a value, never across an
/// AVFoundation call, so `stop()` can't deadlock with a tap in flight.
nonisolated final class AudioInput: AudioSource {
  /// Engine and observer tokens. Not `Sendable`, hence the unchecked lock.
  private struct Running {
    var engine: AVAudioEngine?
    var configObserver: (any NSObjectProtocol)?
  }

  let messages: AsyncStream<AudioMessage>
  private let continuation: AsyncStream<AudioMessage>.Continuation
  private let seq = OSAllocatedUnfairLock<Int>(initialState: 0)
  private let running = OSAllocatedUnfairLock(uncheckedState: Running())
  /// Set once in `init`, read only in `deinit`.
  private nonisolated(unsafe) let sessionObservers: [any NSObjectProtocol]
  private let onSystemEvent: @MainActor @Sendable (Event) -> Void

  init(onSystemEvent: @escaping @MainActor @Sendable (Event) -> Void) {
    self.onSystemEvent = onSystemEvent
    (messages, continuation) = AsyncStream.makeStream(
      of: AudioMessage.self,
      bufferingPolicy: .bufferingNewest(TunerConstants.analysisQueueDepth))

    let center = NotificationCenter.default
    let session = AVAudioSession.sharedInstance()
    sessionObservers = [
      center.addObserver(
        forName: AVAudioSession.interruptionNotification, object: session, queue: .main
      ) { note in
        guard let event = Self.interruptionEvent(note.userInfo) else { return }
        MainActor.assumeIsolated { onSystemEvent(event) }
      },
      center.addObserver(
        forName: AVAudioSession.mediaServicesWereResetNotification, object: session,
        queue: .main
      ) { _ in
        MainActor.assumeIsolated { onSystemEvent(.mediaServicesReset) }
      },
    ]
  }

  deinit {
    for observer in sessionObservers { NotificationCenter.default.removeObserver(observer) }
  }

  func requestPermission() async -> Bool {
    await AVAudioApplication.requestRecordPermission()
  }

  func start() {
    let session = AVAudioSession.sharedInstance()
    let engine = AVAudioEngine()
    var tapInstalled = false
    do {
      try session.setCategory(.record, mode: .measurement, options: [])
      // Asks for hardware blocks about the tap's size; without it the tap
      // delivered 100 ms chunks on the iPhone 15 (design doc, Q1). Only a
      // request, so a refusal doesn't stop the start.
      try? session.setPreferredIOBufferDuration(
        Double(TunerConstants.tapBufferSize) / 48_000)
      try session.setActive(true)
      if let mic = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
        try session.setPreferredInput(mic)
      }
      // The new engine replaces any previous one.
      let previous = running.withLockUnchecked { state -> Running in
        let old = state
        state = Running(engine: engine, configObserver: nil)
        return old
      }
      Self.tearDown(previous)

      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else {
        throw StartError.noInputFormat
      }
      input.installTap(
        onBus: 0, bufferSize: AVAudioFrameCount(TunerConstants.tapBufferSize), format: format,
        block: Self.makeTap(seq: seq, continuation: continuation))
      tapInstalled = true
      engine.prepare()
      try engine.start()

      let onSystemEvent = self.onSystemEvent
      let observer = NotificationCenter.default.addObserver(
        forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
      ) { _ in
        MainActor.assumeIsolated { onSystemEvent(.engineConfigurationChanged) }
      }
      running.withLockUnchecked { $0.configObserver = observer }
    } catch {
      print("AudioInput.start failed: \(error)")
      if tapInstalled { engine.inputNode.removeTap(onBus: 0) }
      engine.stop()
      running.withLockUnchecked { state in
        if state.engine === engine { state = Running() }
      }
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
      let onSystemEvent = self.onSystemEvent
      // Delivered after the current `send` has finished, never inside it.
      Task { @MainActor in onSystemEvent(.audioStartFailed) }
    }
  }

  func stop() {
    let previous = running.withLockUnchecked { state -> Running in
      let old = state
      state = Running()
      return old
    }
    Self.tearDown(previous)
    try? AVAudioSession.sharedInstance().setActive(
      false, options: .notifyOthersOnDeactivation)
  }

  private enum StartError: Error { case noInputFormat }

  private static func tearDown(_ state: Running) {
    if let observer = state.configObserver {
      NotificationCenter.default.removeObserver(observer)
    }
    if let engine = state.engine {
      engine.inputNode.removeTap(onBus: 0)
      engine.stop()
    }
  }

  /// The tap closure, built outside any actor: it runs on the audio thread.
  private static func makeTap(
    seq: OSAllocatedUnfairLock<Int>, continuation: AsyncStream<AudioMessage>.Continuation
  ) -> AVAudioNodeTapBlock {
    { buffer, when in
      guard let channel = buffer.floatChannelData?[0] else { return }
      let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
      let n = seq.withLock { value -> Int in
        defer { value += 1 }
        return value
      }
      continuation.yield(
        .chunk(
          seq: n, samples: samples, sampleRate: buffer.format.sampleRate,
          hostTime: when.hostTime))
    }
  }

  private static func interruptionEvent(_ info: [AnyHashable: Any]?) -> Event? {
    guard let raw = info?[AVAudioSessionInterruptionTypeKey] as? UInt,
      let type = AVAudioSession.InterruptionType(rawValue: raw)
    else { return nil }
    switch type {
    case .began:
      return .interruptionBegan
    case .ended:
      let options = (info?[AVAudioSessionInterruptionOptionKey] as? UInt).map {
        AVAudioSession.InterruptionOptions(rawValue: $0)
      }
      return .interruptionEnded(shouldResume: options?.contains(.shouldResume) ?? false)
    @unknown default:
      return nil
    }
  }
}
