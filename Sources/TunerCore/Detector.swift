/// Turns audio into readings: buffering, YIN pitch estimation, pluck
/// detection, settling, and the hold after the sound stops. Knows nothing
/// about strings or modes. Time is counted in samples, so results never
/// depend on wall-clock time.
public struct Detector: Sendable {
  public let sampleRate: Double
  /// Increases by one per detected pluck. Never restarts: `reset()` keeps
  /// it, and a replacement detector starts from the previous one's value.
  public private(set) var pluckID: Int

  // Sizes in samples, from the constants.
  private let window: Int
  private let hop: Int
  private let maxLag: Int
  private let onsetRefractory: Int
  private let onsetLookback: Int
  private let settleSkip: Int
  private let settleSpan: Int
  private let hold: Int

  /// Window + maxLag samples. Nothing runs until it is full.
  private var ring: RingBuffer
  private var scratch: [Float] = []
  /// The difference function's buffers, reused every hop.
  private var differenceFunction: DifferenceFunction
  private var samplesSinceHop = 0
  /// The sample clock: samples processed since `init`.
  private var now = 0
  /// Loudness of recent frames, with their times.
  private var rmsHistory: [(time: Int, db: Double)] = []
  /// Time of the last onset; `nil` means "long ago".
  private var onsetClock: Int?
  /// Settled frame frequencies with their times.
  private var settleWindow: [(time: Int, hz: Double)] = []
  private var lastReading: Reading?
  private var lastReadingClock = 0
  /// False until the first pitched reading since `init` or `reset()`.
  private var hasPitched = false

  /// How the difference function is computed (see `DifferenceMethod`).
  public let differenceMethod: DifferenceMethod

  public init(sampleRate: Double, firstPluckID: Int = 0, differenceMethod: DifferenceMethod = .fft)
  {
    self.differenceMethod = differenceMethod
    typealias C = TunerConstants
    self.sampleRate = sampleRate
    self.pluckID = firstPluckID
    func samples(_ seconds: Double) -> Int { Int((seconds * sampleRate).rounded()) }
    window = C.windowSamples(sampleRate: sampleRate)
    hop = C.hopSamples(sampleRate: sampleRate)
    maxLag = lagRange(sampleRate: sampleRate).maxLag
    onsetRefractory = samples(C.onsetRefractorySeconds)
    onsetLookback = samples(C.onsetLookbackSeconds)
    settleSkip = samples(C.settleSkipSeconds)
    settleSpan = samples(C.settleSpanSeconds)
    hold = samples(C.holdSeconds)
    ring = RingBuffer(capacity: window + maxLag)
    differenceFunction = DifferenceFunction(
      count: window + maxLag, maxLag: maxLag, method: differenceMethod)
  }

  /// Clears everything except `pluckID` and the sample clock. Called when the
  /// mode or manual string changes, after an interruption or engine
  /// restart, and after dropped chunks.
  public mutating func reset() {
    ring.removeAll()
    samplesSinceHop = 0
    rmsHistory.removeAll()
    onsetClock = nil
    settleWindow.removeAll()
    lastReading = nil
    lastReadingClock = 0
    hasPitched = false
  }

  /// Adds a chunk of any size. Returns the reading from the last hop that
  /// finished during this call, or `nil` if no hop finished or nothing has
  /// been pitched since `init` or `reset()`.
  public mutating func process(chunk: [Float]) -> Reading? {
    var result: Reading?
    var start = chunk.startIndex
    // Feed the chunk in pieces that end at hop boundaries, so a chunk
    // larger than a hop never overwrites a window before it is analysed.
    while start < chunk.endIndex {
      let needed = hop - samplesSinceHop
      let end = min(chunk.endIndex, start + needed)
      ring.append(contentsOf: chunk[start..<end])
      let n = end - start
      samplesSinceHop += n
      now += n
      start = end
      if samplesSinceHop == hop {
        samplesSinceHop = 0
        if ring.isFull { result = analyzeHop() }
      }
    }
    return result
  }

  private mutating func analyzeHop() -> Reading? {
    typealias C = TunerConstants
    ring.copyLatest(ring.capacity, into: &scratch)
    // Loudness over the latest window, not just the latest hop: a hop
    // (about 5 ms) is shorter than one period of low E, so its level would
    // swing with the waveform's phase and fake plucks.
    let rms = rmsDBFS(scratch[(scratch.count - window)...])
    let frame = analyze(scratch, sampleRate: sampleRate, difference: &differenceFunction)

    // Onset: a rise over the quietest recent frame. The history is cleared
    // at each onset and refills only after the refractory time, so a rise
    // that is still under way when the refractory time ends (the loudness
    // window is about 43 ms long) counts as part of the same pluck.
    var sinceOnset = onsetClock.map { now - $0 } ?? Int.max
    if let quietest = rmsHistory.map(\.db).min(),
      rms >= quietest + C.onsetRiseDB,
      sinceOnset >= onsetRefractory
    {
      pluckID += 1
      settleWindow.removeAll()
      rmsHistory.removeAll()
      onsetClock = now
      sinceOnset = 0
    }
    if sinceOnset >= onsetRefractory {
      rmsHistory.append((now, rms))
      rmsHistory.removeAll { now - $0.time > onsetLookback }
    }

    let debugBase = ReadingDebug(
      lag: frame?.lag ?? 0, subharmonicK: frame?.subharmonicK ?? 1, rmsDBFS: rms)
    guard let frame, rms >= C.silenceDBFS else {
      // Silence, or no clear pitch.
      guard hasPitched else { return nil }
      if now - lastReadingClock < hold, let lastReading { return lastReading }
      return Reading.noSignal(pluckID: pluckID)
    }
    hasPitched = true

    var phase: Phase = sinceOnset < settleSkip ? .rough : .settled
    if phase == .settled {
      settleWindow.append((now, frame.hz))
      settleWindow.removeAll { now - $0.time >= settleSpan }
      if settleWindow.count < C.settleMinFrames { phase = .rough }
    }
    let hz = phase == .settled ? median(settleWindow.map(\.hz)) : frame.hz
    let reading = Reading(
      hz: hz, confidence: frame.confidence, phase: phase, pluckID: pluckID,
      debug: debugBase)
    lastReading = reading
    lastReadingClock = now
    return reading
  }
}

/// The median of a non-empty array (the mean of the middle two for an even
/// count).
func median(_ values: [Double]) -> Double {
  precondition(!values.isEmpty, "median of an empty array")
  let sorted = values.sorted()
  let mid = sorted.count / 2
  return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
}
