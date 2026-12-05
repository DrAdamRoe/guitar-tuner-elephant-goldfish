import Testing
import TunerTestSupport

@testable import TunerCore

/// Goal G4: a harmonic error never shows a different string.
@Suite(.fullTier, .tags(.slow)) struct OctaveErrorTests {
  /// The six harmonic profiles from the design doc's table (entry 21).
  /// The last row is the extreme case kept as a known issue in
  /// `YINTests.goalG4FourthHarmonic30dBAboveTheRest`; it is run separately.
  static let profiles: [(String, [Double?])] = [
    ("fundamental −20 dB", [-20, 0, -3, -6, -20, -20, -20, -20]),
    ("fundamental missing", [nil, 0, -3, -6, -20, -20, -20, -20]),
    ("2nd strongest", [-10, 0, -10, -15, -20, -20, -20, -20]),
    ("3rd strongest", [-10, -10, 0, -15, -20, -20, -20, -20]),
    ("4th strongest", [-10, -15, -10, 0, -20, -20, -20, -20]),
  ]

  static func wrongStrings(_ string: Int, _ levels: [Double?], offset: Double) -> Set<String> {
    var p = Pluck.phoneLike(f0: Goal.detuned(string, offset))
    p.harmonics = levels
    p.duration = 1.2
    let shown = Goal.run(Goal.audio(p))
    return Set(
      shown.compactMap { Goal.string(of: $0.display) }
        .filter { $0 != Goal.strings[string] }.map(\.name))
  }

  @Test(arguments: 0..<6) func neverAnotherString(string: Int) {
    for (name, levels) in Self.profiles {
      for offset in Goal.offsets30 {
        let wrong = Self.wrongStrings(string, levels, offset: offset)
        #expect(wrong.isEmpty, "\(Goal.strings[string].name) \(name) \(offset): showed \(wrong)")
      }
    }
  }

  @Test(arguments: [
    ("low E as E3", 0, [-20, 0, -3, -6, -20, -20, -20, -20] as [Double?]),
    ("low E as B", 0, [-10, -10, 0, -15, -20, -20, -20, -20]),
    ("low E as high E", 0, [-10, -15, -10, 0, -20, -20, -20, -20]),
    ("A as high E", 1, [-10, -10, 0, -15, -20, -20, -20, -20]),
  ])
  func namedCases(name: String, string: Int, levels: [Double?]) {
    #expect(Self.wrongStrings(string, levels, offset: 0).isEmpty, "\(name)")
  }

  /// The extreme row of the table. Known limitation; see
  /// `YINTests.goalG4FourthHarmonic30dBAboveTheRest`.
  @Test func fourthHarmonic30dBAboveTheRest() {
    let wrong = Self.wrongStrings(0, [-30, -30, -30, 0, -30, -30, -30, -30], offset: 0)
    withKnownIssue("absolute margin: reads as high E") {
      #expect(wrong.isEmpty, "showed \(wrong)")
    }
  }
}
