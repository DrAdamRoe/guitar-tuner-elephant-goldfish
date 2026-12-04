import AVFoundation
import TunerCore

/// Runs the detector off the main actor, in chunk order.
actor AnalysisActor {
  /// A reading on its way to `TunerModel`, with what the overlay shows.
  nonisolated struct Delivered: Sendable {
    var reading: Reading
    var epoch: Int
    var droppedChunks: Int
    var sampleRate: Double
    var chunkIntervalMs: Double?
  }

  private var detector: Detector?
  private var capture: RingBuffer?
  private var sampleRate: Double = 0
  private var epoch = 0
  private var lastSeq: Int?
  private var lastHostTime: UInt64?
  private var chunkIntervalMs: Double?
  private var droppedChunks = 0
  private var deliver: (@MainActor @Sendable (Delivered) -> Void)?

  init() {}

  func setDeliver(_ deliver: @escaping @MainActor @Sendable (Delivered) -> Void) {
    self.deliver = deliver
  }

  /// Consumes every message in order, until the stream ends.
  func run(
    messages: AsyncStream<AudioMessage>,
    deliver: @escaping @MainActor @Sendable (Delivered) -> Void
  ) async {
    self.deliver = deliver
    for await message in messages {
      await consume(message)
    }
  }

  /// One chunk. Returns only after its reading, if any, reached the model.
  func consume(_ message: AudioMessage) async {
    guard case .chunk(let seq, let samples, let rate, let hostTime) = message else { return }

    if rate != sampleRate || detector == nil {
      // A new rate: a new detector that carries on the pluck IDs, and a
      // capture buffer that never mixes two rates.
      detector = Detector(sampleRate: rate, firstPluckID: detector?.pluckID ?? 0)
      capture = RingBuffer(capacity: Int(TunerConstants.captureSeconds * rate))
      sampleRate = rate
    }

    if let last = lastSeq, seq != last + 1 {
      detector?.reset()
      droppedChunks += max(0, seq - last - 1)
    }
    lastSeq = seq

    if let lastHostTime, hostTime > lastHostTime {
      let seconds =
        AVAudioTime.seconds(forHostTime: hostTime)
        - AVAudioTime.seconds(forHostTime: lastHostTime)
      chunkIntervalMs = seconds * 1000
    }
    lastHostTime = hostTime

    capture?.append(contentsOf: samples)
    guard let reading = detector?.process(chunk: samples) else { return }
    let delivered = Delivered(
      reading: reading, epoch: epoch, droppedChunks: droppedChunks, sampleRate: sampleRate,
      chunkIntervalMs: chunkIntervalMs)
    if let deliver {
      await deliver(delivered)
    }
  }

  /// Resets the detector for a newer epoch. Resets run as separate tasks
  /// and can arrive out of order, so an older epoch is ignored.
  func reset(epoch newEpoch: Int) {
    guard newEpoch > epoch else { return }
    detector?.reset()
    lastSeq = nil
    epoch = newEpoch
  }

  /// The last `captureSeconds` of audio, oldest first, and its sample rate.
  func captureSnapshot() -> ([Float], Double) {
    guard let capture else { return ([], sampleRate) }
    var out: [Float] = []
    capture.copyLatest(capture.count, into: &out)
    return (out, sampleRate)
  }

  /// For tests.
  var currentEpoch: Int { epoch }
  var currentPluckID: Int? { detector?.pluckID }
  var currentDroppedChunks: Int { droppedChunks }
}
