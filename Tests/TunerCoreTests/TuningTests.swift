import Testing

@testable import TunerCore

@Suite struct TuningTests {
  /// The targets in the design doc's Goals table.
  static let goalsTable: [(String, Double)] = [
    ("E2", 82.4069), ("A2", 110.0000), ("D3", 146.8324),
    ("G3", 195.9977), ("B3", 246.9417), ("E4", 329.6276),
  ]

  @Test func sixStringsMatchTheGoalsTable() {
    #expect(Tuning.standard.count == Self.goalsTable.count)
    for (string, (name, hz)) in zip(Tuning.standard, Self.goalsTable) {
      #expect(string.name == name)
      #expect(abs(string.hz - hz) < 0.0001, "\(name): \(string.hz)")
    }
  }

  @Test func labels() {
    #expect(Tuning.standard.map(\.label) == ["Low E", "A", "D", "G", "B", "High E"])
  }

  /// The gaps behind `matchLimitCents`: four fourths and one major third.
  @Test func adjacentGaps() {
    let s = Tuning.standard
    let gaps = (1..<s.count).map { cents(s[$0].hz, relativeTo: s[$0 - 1].hz) }
    for (gap, expected) in zip(gaps, [500.0, 500, 500, 400, 500]) {
      #expect(abs(gap - expected) < 1e-9)
    }
  }

  @Test func concertPitch() {
    #expect(Tuning.a4 == 440)
  }
}
