/// One string of the guitar and its target pitch.
public struct GuitarString: Equatable, Sendable {
  /// Scientific pitch name, for example "E2".
  public let name: String
  /// Name shown on screen, for example "Low E".
  public let label: String
  /// Target frequency in Hz.
  public let hz: Double

  public init(name: String, label: String, hz: Double) {
    self.name = name
    self.label = label
    self.hz = hz
  }
}

/// The tuning the app supports: standard tuning at A4 = 440 Hz.
public enum Tuning {
  /// Concert pitch.
  public static let a4 = 440.0

  /// The six strings from low E to high E. Each target is
  /// `a4 × 2^(semitonesFromA4 / 12)`.
  public static let standard: [GuitarString] = [
    string("E2", "Low E", semitonesFromA4: -29),
    string("A2", "A", semitonesFromA4: -24),
    string("D3", "D", semitonesFromA4: -19),
    string("G3", "G", semitonesFromA4: -14),
    string("B3", "B", semitonesFromA4: -10),
    string("E4", "High E", semitonesFromA4: -5),
  ]

  private static func string(
    _ name: String, _ label: String, semitonesFromA4 semitones: Double
  ) -> GuitarString {
    GuitarString(
      name: name, label: label,
      hz: frequency(from: a4, offsetCents: semitones * 100))
  }
}
