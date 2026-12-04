/// Whether a reading comes from the start of a pluck or after it settled.
public enum Phase: Equatable, Sendable {
  /// Within `settleSkipSeconds` of a pluck, or before the settle window
  /// has `settleMinFrames` frames: a single frame's estimate.
  case rough
  /// The median of the settle window.
  case settled
}

/// Values behind a reading, shown in the debug overlay and by `tuner-trace`.
public struct ReadingDebug: Equatable, Sendable {
  /// The YIN lag, in samples, of the chosen period.
  public var lag: Int
  /// The total multiple applied by the subharmonic check (1 if unchanged).
  public var subharmonicK: Int
  /// Loudness of the latest hop, in dBFS.
  public var rmsDBFS: Double

  public init(lag: Int, subharmonicK: Int, rmsDBFS: Double) {
    self.lag = lag
    self.subharmonicK = subharmonicK
    self.rmsDBFS = rmsDBFS
  }
}

/// The only value that crosses from analysis to the UI.
public struct Reading: Equatable, Sendable {
  /// Pitch in Hz, or `nil` for no signal.
  public var hz: Double?
  /// `1 − cmnd[lag]`: close to 1 for a clear period.
  public var confidence: Double
  public var phase: Phase
  /// Increases by one per detected pluck; never restarts.
  public var pluckID: Int
  public var debug: ReadingDebug

  public init(
    hz: Double?, confidence: Double, phase: Phase, pluckID: Int,
    debug: ReadingDebug
  ) {
    self.hz = hz
    self.confidence = confidence
    self.phase = phase
    self.pluckID = pluckID
    self.debug = debug
  }

  /// No signal: the sound stopped and the hold ran out.
  public static func noSignal(pluckID: Int) -> Reading {
    Reading(
      hz: nil, confidence: 0, phase: .rough, pluckID: pluckID,
      debug: ReadingDebug(lag: 0, subharmonicK: 1, rmsDBFS: -160))
  }
}
