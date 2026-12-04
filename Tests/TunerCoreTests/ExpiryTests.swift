import Testing

@testable import TunerCore

@Suite struct ExpiryTests {
  static let day = 86_400.0

  @Test(arguments: [
    (0.0, 0), (0.5, 1), (1.0, 1), (6.1, 7), (6.9, 7), (-2.0, 0),
  ])
  func roundsUpAndNeverBelowZero(daysLeft: Double, expected: Int) {
    let now = 1_800_000_000.0
    let result = daysRemaining(
      expirationEpochSeconds: now + daysLeft * Self.day, nowEpochSeconds: now)
    #expect(result == expected)
  }
}
