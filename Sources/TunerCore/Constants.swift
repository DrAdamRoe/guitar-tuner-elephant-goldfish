/// Every tunable value in the tuner. The design doc's Constants table
/// (Technical Plan → Constants) gives the starting values; when a value is
/// retuned, that table and this file change together. Tests refer to these
/// by name.
public enum TunerConstants {
  // MARK: Detector (retuned in milestone 4)

  /// Analysis window length, in seconds. Converted to samples with
  /// `windowSamples(sampleRate:)`.
  public static let windowSeconds: Double = 2048.0 / 48000.0
  /// Time between analyses, in seconds. Converted with
  /// `hopSamples(sampleRate:)`.
  public static let hopSeconds: Double = 256.0 / 48000.0
  /// Normalised YIN dip below which a lag counts as a clear period.
  public static let yinThreshold: Double = 0.15
  /// How much deeper (normalised) a dip at k·L must be than the dip at L
  /// for the subharmonic check to move to it. Must stay below
  /// `yinThreshold / 2`.
  public static let octaveCheckMargin: Double = 0.05
  /// Lowest pitch searched, in Hz.
  public static let minHz: Double = 65
  /// Highest pitch searched, in Hz.
  public static let maxHz: Double = 400
  /// Loudness rise, in dB, over the quietest recent hop that marks a pluck.
  public static let onsetRiseDB: Double = 6
  /// How far back, in seconds, "recent" reaches for `onsetRiseDB`.
  public static let onsetLookbackSeconds: Double = 0.05
  /// No new pluck is detected within this many seconds of the last one.
  public static let onsetRefractorySeconds: Double = 0.1
  /// Hop loudness below this, in dBFS, is silence. -50 cut off a loud low E
  /// after 1.5 s on the iPhone 15's microphone (peak -35 dBFS at 20 cm); the
  /// first capture still read cleanly down to -67 dBFS. Unpitched noise above
  /// this is still rejected by the YIN threshold.
  public static let silenceDBFS: Double = -70
  /// Seconds after a pluck during which readings are rough.
  public static let settleSkipSeconds: Double = 0.25
  /// Frames needed in the settle window before a reading counts as settled.
  public static let settleMinFrames: Int = 3
  /// Length, in seconds, of the sliding median of settled frames.
  public static let settleSpanSeconds: Double = 0.5
  /// Seconds the last reading is kept after the sound stops.
  public static let holdSeconds: Double = 1.0

  // MARK: Display (retuned in milestone 5)

  /// The needle is shown within this many cents of the target.
  public static let needleZoneCents: Double = 50
  /// Auto-mode match limit, and the limit for "tune up / tune down", in
  /// cents. Must stay below 200.
  public static let matchLimitCents: Double = 190
  /// Manual mode: "far below / far above" up to this many cents, "not this
  /// string" beyond. Must stay below 1020.
  public static let manualFarLimitCents: Double = 700
  /// The in-tune mark is shown within this many cents.
  public static let inTuneCents: Double = 3

  // MARK: iOS layer (retuned in milestone 3)

  /// Chunks the audio stream buffers before it drops the oldest.
  public static let analysisQueueDepth: Int = 16
  /// Length of the debug capture buffer, in seconds.
  public static let captureSeconds: Double = 5
  /// Chunk size requested from `installTap`, in samples. iOS may use
  /// another size.
  public static let tapBufferSize: Int = 1024

  // MARK: Conversions

  /// The window in samples at `sampleRate`, rounded to an even number.
  public static func windowSamples(sampleRate: Double) -> Int {
    Int((windowSeconds * sampleRate / 2).rounded()) * 2
  }

  /// The hop in samples at `sampleRate`, rounded to a whole sample.
  public static func hopSamples(sampleRate: Double) -> Int {
    Int((hopSeconds * sampleRate).rounded())
  }
}
