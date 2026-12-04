import Testing

@testable import TunerCore

/// The relationships the design depends on. They must stay true after
/// retuning in milestones 4 and 5.
@Suite struct ConstantsTests {
  typealias C = TunerConstants
  let strings = Tuning.standard

  @Test func matchLimitBelowHalfTheSmallestGap() {
    #expect(C.matchLimitCents < 200)
  }

  @Test func zonesAreOrdered() {
    #expect(C.needleZoneCents < C.matchLimitCents)
    #expect(C.matchLimitCents < C.manualFarLimitCents)
    #expect(C.inTuneCents < C.needleZoneCents)
  }

  /// A string read at its octave (1200 cents) must never get a "far" hint,
  /// even 180 cents out of tune.
  @Test func farLimitBelowOctaveMinusG3Range() {
    #expect(C.manualFarLimitCents < 1200 - 180)
  }

  /// The smallest gap between strings is 400 cents (G3 to B3). A wrong
  /// string up to 180 cents out stays beyond the match limit, so manual
  /// mode never says "tune up" or "tune down" for it (G5).
  @Test func wrongStringWithinG3RangeIsBeyondMatchLimit() {
    #expect(400 - 180 > C.matchLimitCents)
  }

  @Test func searchRangeCoversEveryStringPlusMatchLimit() {
    #expect(cents(strings.first!.hz, relativeTo: C.minHz) > C.matchLimitCents)
    #expect(cents(C.maxHz, relativeTo: strings.last!.hz) > C.matchLimitCents)
  }

  /// The subharmonic check can only fire while the dip at L is above the
  /// margin, so the margin must stay well below the threshold.
  @Test func octaveMarginWellBelowThreshold() {
    #expect(C.octaveCheckMargin < C.yinThreshold / 2)
  }

  @Test func settleNeedsAtLeastThreeFrames() {
    #expect(C.settleMinFrames >= 3)
  }

  @Test(arguments: [44_100.0, 48_000.0])
  func windowAndHopInSamples(sampleRate: Double) {
    let window = C.windowSamples(sampleRate: sampleRate)
    let hop = C.hopSamples(sampleRate: sampleRate)
    #expect(window % 2 == 0)
    #expect(abs(Double(window) - C.windowSeconds * sampleRate) <= 1)
    #expect(abs(Double(hop) - C.hopSeconds * sampleRate) <= 0.5)
    #expect(hop > 0 && hop < window)
  }

  @Test func windowAndHopAt48kHzAreExact() {
    #expect(C.windowSamples(sampleRate: 48_000) == 2048)
    #expect(C.hopSamples(sampleRate: 48_000) == 256)
  }
}
