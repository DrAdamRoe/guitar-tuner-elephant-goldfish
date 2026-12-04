import Testing

@testable import TunerCore

@Suite struct ClassifyAndMatchTests {
  typealias C = TunerConstants
  static let s = Tuning.standard
  static let g = s[3]

  static func at(_ string: GuitarString, _ c: Double) -> Double {
    frequency(from: string.hz, offsetCents: c)
  }

  @Test func needleZoneBoundary() {
    let inside = classify(
      hz: Self.at(Self.g, C.needleZoneCents - 0.01), target: Self.g, settled: true)
    let outside = classify(
      hz: Self.at(Self.g, C.needleZoneCents + 0.01), target: Self.g, settled: true)
    guard case .needle = inside else {
      Issue.record("\(inside)")
      return
    }
    #expect(outside == .tuneDown(Self.g))
    #expect(
      classify(hz: Self.at(Self.g, -C.needleZoneCents - 0.01), target: Self.g, settled: true)
        == .tuneUp(Self.g))
  }

  @Test func matchLimitBoundary() {
    #expect(
      classify(hz: Self.at(Self.g, -C.matchLimitCents + 0.01), target: Self.g, settled: true)
        == .tuneUp(Self.g))
    #expect(
      classify(hz: Self.at(Self.g, -C.matchLimitCents - 0.01), target: Self.g, settled: true)
        == .farBelow(expected: Self.g))
    #expect(
      classify(hz: Self.at(Self.g, C.matchLimitCents + 0.01), target: Self.g, settled: true)
        == .farAbove(expected: Self.g))
  }

  @Test func farLimitBoundary() {
    #expect(
      classify(hz: Self.at(Self.g, C.manualFarLimitCents - 0.01), target: Self.g, settled: true)
        == .farAbove(expected: Self.g))
    #expect(
      classify(hz: Self.at(Self.g, C.manualFarLimitCents + 0.01), target: Self.g, settled: true)
        == .notThisString(expected: Self.g))
    #expect(
      classify(hz: Self.at(Self.g, -C.manualFarLimitCents - 0.01), target: Self.g, settled: true)
        == .notThisString(expected: Self.g))
  }

  @Test func inTuneMarkOnlyWhenSettled() {
    let hz = Self.at(Self.g, C.inTuneCents - 0.5)
    guard
      case .needle(_, _, let inTuneSettled, true) = classify(hz: hz, target: Self.g, settled: true),
      case .needle(_, _, let inTuneRough, false) = classify(hz: hz, target: Self.g, settled: false)
    else {
      Issue.record("not a needle")
      return
    }
    #expect(inTuneSettled)
    #expect(!inTuneRough)
    guard
      case .needle(_, _, let outside, _) = classify(
        hz: Self.at(Self.g, C.inTuneCents + 0.5), target: Self.g, settled: true)
    else {
      Issue.record("not a needle")
      return
    }
    #expect(!outside)
  }

  @Test func matchesNearestStringWithOffset() throws {
    for string in Self.s {
      for c in [-C.matchLimitCents + 1, 0, C.matchLimitCents - 1] {
        let m = try #require(matchString(hz: Self.at(string, c)))
        #expect(m.string == string)
        #expect(abs(m.cents - c) < 1e-6)
      }
    }
  }

  /// The unclear bands, in terms of the match limit.
  @Test func unclearBands() {
    for i in 0..<(Self.s.count - 1) {
      let gap = cents(Self.s[i + 1].hz, relativeTo: Self.s[i].hz)
      #expect(matchString(hz: Self.at(Self.s[i], C.matchLimitCents + 1)) == nil)
      #expect(matchString(hz: Self.at(Self.s[i], gap - C.matchLimitCents - 1)) == nil)
      #expect(matchString(hz: Self.at(Self.s[i], gap / 2)) == nil)
    }
    #expect(matchString(hz: Self.at(Self.s[0], -C.matchLimitCents - 1)) == nil)
    #expect(matchString(hz: Self.at(Self.s[5], C.matchLimitCents + 1)) == nil)
  }

  /// CUJ 3: a slack G reads as D, a sharp G as B.
  @Test func cuj3Examples() throws {
    let low = try #require(matchString(hz: Self.at(Self.g, -400)))
    #expect(low.string == Self.s[2])
    #expect(
      classify(hz: Self.at(Self.g, -400), target: low.string, settled: true) == .tuneDown(Self.s[2])
    )
    let high = try #require(matchString(hz: Self.at(Self.g, 300)))
    #expect(high.string == Self.s[4])
    #expect(
      classify(hz: Self.at(Self.g, 300), target: high.string, settled: true) == .tuneUp(Self.s[4]))
  }
}
