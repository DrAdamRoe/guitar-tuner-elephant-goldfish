import TunerTestSupport

@testable import TunerCore

/// Helpers shared by the goal suites.
enum Goal {
  static let strings = Tuning.standard
  static let sr = 48_000.0

  /// A pluck of `string` detuned by `offset` cents, after 0.25 s of silence
  /// so the onset is heard.
  static func audio(_ pluck: Pluck) -> [Float] {
    silence(seconds: 0.25) + render(pluck)
  }

  static func detuned(_ string: Int, _ offset: Double) -> Double {
    frequency(from: strings[string].hz, offsetCents: offset)
  }

  /// Runs audio through a fresh pipeline, optionally in manual mode on
  /// `manualIndex`, and returns every display with the time it appeared.
  static func run(_ audio: [Float], manualIndex: Int? = nil) -> [(time: Double, display: Display)] {
    var runner = PipelineRunner(sampleRate: sr)
    if let manualIndex {
      runner.send(.toggleManual)
      if manualIndex > 0 { runner.send(.tap(manualIndex)) }
    }
    var shown: [(Double, Display)] = [(0, runner.state.display)]
    var start = 0
    while start < audio.count {
      let end = min(audio.count, start + 1024)
      if runner.feed(Array(audio[start..<end])) != nil {
        shown.append((Double(end) / sr, runner.state.display))
      }
      start = end
    }
    return shown
  }

  /// The string a display names, for the auto-mode checks.
  static func string(of display: Display) -> GuitarString? {
    switch display {
    case .needle(let s, _, _, _), .tuneUp(let s), .tuneDown(let s): s
    default: nil
    }
  }

  /// Whether a display would tell the author a string is close to in tune.
  static func isCloseCall(_ display: Display) -> Bool {
    switch display {
    case .needle, .tuneUp, .tuneDown: true
    default: false
    }
  }

  static let offsets30 = Array(stride(from: -180.0, through: 180, by: 30))
  static let offsets10 = Array(stride(from: -180.0, through: 180, by: 10))
}
