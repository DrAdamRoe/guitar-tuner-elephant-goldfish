import Foundation
import Testing
import TunerTestSupport

@testable import TunerCore

@Suite struct YINTests {
  static let sr = 48_000.0
  static let strings = Tuning.standard

  /// The analysis input for a signal: the last window + maxLag samples.
  static func input(_ signal: [Float]) -> [Float] {
    let n = TunerConstants.windowSamples(sampleRate: sr) + lagRange(sampleRate: sr).maxLag
    return Array(signal.suffix(n))
  }

  static func cmnd(_ signal: [Float]) -> [Float] {
    cumulativeMeanNormalized(difference(input(signal), maxLag: lagRange(sampleRate: sr).maxLag))
  }

  /// A steady harmonic tone: `levels` in dB per harmonic, nil = absent.
  static func tone(_ f0: Double, _ levels: [Double?], background: [BackgroundString] = [])
    -> [Float]
  {
    var p = Pluck(f0: f0)
    p.duration = 0.2
    p.decaySeconds = 1000
    p.harmonics = levels
    p.background = background
    return render(p)
  }

  // MARK: Steps 2 and 3

  /// The direct sum, the definition the FFT version must match.
  static func directDifference(_ x: [Float], maxLag: Int) -> [Double] {
    let w = x.count - maxLag
    return (0...maxLag).map { tau in
      var sum = 0.0
      for j in 0..<w {
        let diff = Double(x[j]) - Double(x[j + tau])
        sum += diff * diff
      }
      return sum
    }
  }

  @Test func directDifferenceMatchesTheFormulaExactlyIncludingTail() {
    // Window of 45 samples: one 32-sample block plus a tail of 13.
    let x: [Float] = (0..<50).map { Float(($0 * 7) % 5) - 2 }
    let maxLag = 5
    let d = difference(x, maxLag: maxLag, method: .direct)
    let expected = Self.directDifference(x, maxLag: maxLag)
    #expect(d[0] == 0)
    for tau in 1...maxLag {
      #expect(Double(d[tau]) == expected[tau], "tau \(tau)")
    }
  }

  @Test func differenceMatchesTheFormulaOnASmallInput() {
    // Window of 13 samples plus maxLag 4: not a power of two.
    let x: [Float] = (0..<17).map { Float(($0 * 7) % 5) - 2 }
    let maxLag = 4
    let d = difference(x, maxLag: maxLag)
    let expected = Self.directDifference(x, maxLag: maxLag)
    #expect(d.count == maxLag + 1)
    #expect(d[0] == 0)
    for tau in 1...maxLag {
      #expect(abs(Double(d[tau]) - expected[tau]) <= 1e-4, "tau \(tau)")
    }
  }

  @Test(arguments: DifferenceMethod.allCases)
  func differenceMatchesTheFormulaAtFullSize(method: DifferenceMethod) {
    // The detector's size at 48 kHz, on a pluck with noise.
    let (_, maxLag) = lagRange(sampleRate: Self.sr)
    let n = TunerConstants.windowSamples(sampleRate: Self.sr) + maxLag
    var p = Pluck.phoneLike(f0: 98)
    p.duration = Double(n) / Self.sr + 0.01
    let x = Array(render(p).prefix(n))
    let d = difference(x, maxLag: maxLag, method: method)
    let expected = Self.directDifference(x, maxLag: maxLag)
    let energy = expected.max()!
    for tau in 0...maxLag {
      // Relative to the largest value: Float storage limits the precision.
      #expect(abs(Double(d[tau]) - expected[tau]) <= 1e-6 * energy, "tau \(tau)")
    }
  }

  @Test func fftRoundTripAndKnownTransform() {
    let fft = FFT(size: 8)
    var re: [Double] = [1, 0, 0, 0, 0, 0, 0, 0]
    var im = [Double](repeating: 0, count: 8)
    fft.transform(re: &re, im: &im, inverse: false)
    // An impulse has a flat spectrum.
    #expect(re.allSatisfy { abs($0 - 1) < 1e-12 } && im.allSatisfy { abs($0) < 1e-12 })
    let original: [Double] = [3, -1, 4, 1, -5, 9, 2, -6]
    re = original
    im = [Double](repeating: 0, count: 8)
    fft.transform(re: &re, im: &im, inverse: false)
    // X[1] of a real sequence, by the definition.
    var x1r = 0.0
    var x1i = 0.0
    for (j, v) in original.enumerated() {
      x1r += v * cos(2 * Double.pi * Double(j) / 8)
      x1i -= v * sin(2 * Double.pi * Double(j) / 8)
    }
    #expect(abs(re[1] - x1r) < 1e-9 && abs(im[1] - x1i) < 1e-9)
    fft.transform(re: &re, im: &im, inverse: true)
    for j in 0..<8 { #expect(abs(re[j] / 8 - original[j]) < 1e-12 && abs(im[j]) < 1e-12) }
  }

  @Test func cumulativeMeanNormalizedByHand() {
    let c = cumulativeMeanNormalized([0, 2, 4, 6])
    #expect(c[0] == 1)
    #expect(c[1] == 1)  // 2·1 / 2
    #expect(abs(c[2] - 4 * 2 / 6) < 1e-6)
    #expect(abs(c[3] - 6 * 3 / 12) < 1e-6)
    #expect(cumulativeMeanNormalized([0, 0, 0]) == [1, 1, 1])
  }

  // MARK: Step 4

  @Test func firstDipFollowsToTheLocalMinimum() {
    let c: [Float] = [1, 0.9, 0.8, 0.14, 0.1, 0.05, 0.2, 0.01, 0.5]
    #expect(firstDip(c, minLag: 1, maxLag: 8, threshold: 0.15) == 5)
  }

  @Test func firstDipIsNilOnWhiteNoise() {
    var rng = SplitMix64(seed: 7)
    let noise = (0..<6000).map { _ in Float.random(in: -1..<1, using: &rng) }
    let (minLag, maxLag) = lagRange(sampleRate: Self.sr)
    #expect(
      firstDip(
        Self.cmnd(noise), minLag: minLag, maxLag: maxLag,
        threshold: TunerConstants.yinThreshold) == nil)
  }

  /// Runs the check from the lag of harmonic `h` of `f0`.
  static func check(_ signal: [Float], startHarmonicOf f0: Double, h: Int) -> (lag: Int, k: Int) {
    let c = cmnd(signal)
    let maxLag = lagRange(sampleRate: sr).maxLag
    // The deepest dip near the harmonic's period.
    let guess = Int((sr / (f0 * Double(h))).rounded())
    var start = guess
    for l in (guess - 2)...(guess + 2) where c[l] < c[start] { start = l }
    return subharmonicCheck(c, lag: start, maxLag: maxLag, margin: TunerConstants.octaveCheckMargin)
  }

  static let full: [Double?] = [0, -3, -6, -9, -12, -15, -18, -21]

  @Test(arguments: [5, 4]) func keepsTheLagOfCleanSines(string: Int) {
    let f0 = Self.strings[string].hz
    let result = Self.check(sine(f0: f0, duration: 0.2), startHarmonicOf: f0, h: 1)
    #expect(result.k == 1)
  }

  @Test func keepsTheLagOfFullHarmonicLowE() {
    let f0 = Self.strings[0].hz
    #expect(Self.check(Self.tone(f0, Self.full), startHarmonicOf: f0, h: 1).k == 1)
  }

  @Test func weakFundamentalLowEFromSecondHarmonic() {
    let f0 = Self.strings[0].hz
    let signal = Self.tone(f0, [-20, 0, -3, -6, -20, -20, -20, -20])
    #expect(Self.check(signal, startHarmonicOf: f0, h: 2).k == 2)
  }

  @Test(arguments: [0, 1]) func thirdHarmonicStrongest(string: Int) {
    let f0 = Self.strings[string].hz
    let signal = Self.tone(f0, [-10, -10, 0, -15, -20, -20, -20, -20])
    #expect(Self.check(signal, startHarmonicOf: f0, h: 3).k == 3)
  }

  @Test func fourthHarmonicStrongestLowE() {
    let f0 = Self.strings[0].hz
    let signal = Self.tone(f0, [-10, -15, -10, 0, -20, -20, -20, -20])
    #expect(Self.check(signal, startHarmonicOf: f0, h: 4).k == 4)
  }

  @Test(arguments: [2, 3, 4, 5]) func secondHarmonicStrongestEndsAtOwnPitch(string: Int) {
    let f0 = Self.strings[string].hz
    let signal = Self.tone(f0, [-10, 0, -10, -15, -20, -20, -20, -20])
    let result = Self.check(signal, startHarmonicOf: f0, h: 2)
    #expect(result.k == 2)
    #expect(abs(Double(result.lag) - Self.sr / f0) <= 2)
  }

  /// A low E whose 4th harmonic is 20 dB above the rest is first read at
  /// the high E lag, and ends at its own period.
  @Test func lowEReadAtTheHighELagEndsAtItsOwnPeriod() {
    let f0 = Self.strings[0].hz
    let signal = Self.tone(f0, [-20, -20, -20, 0, -20, -20, -20, -20])
    let result = Self.check(signal, startHarmonicOf: f0, h: 4)
    #expect(result.k == 4)
    #expect(abs(Double(result.lag) - Self.sr / f0) <= 2)
  }

  @Test func dipOneSampleOffTheMultipleIsFound() {
    var c = [Float](repeating: 0.5, count: 120)
    c[30] = 0.12
    c[61] = 0.01  // 2·30 + 1
    let result = subharmonicCheck(c, lag: 30, maxLag: 119, margin: 0.05)
    #expect(result == (61, 2))
  }

  @Test func cleanBWithLowERingingKeepsK1() {
    let b = Self.strings[4].hz
    let signal = Self.tone(
      b, [0], background: [BackgroundString(f0: Self.strings[0].hz, levelDB: -25)])
    #expect(Self.check(signal, startHarmonicOf: b, h: 1).k == 1)
  }

  /// Known limitation, kept visible. A low E whose 4th harmonic is 30 dB
  /// above everything else has the same dip pattern as a clean B with low E
  /// ringing at −25 dB (`cleanBWithLowERingingKeepsK1`): a shallow dip at
  /// the short lag and a near-zero dip at the long one. No margin rule
  /// passes both. The absolute margin keeps the B case, the common one in
  /// real playing, and reads this extreme case as high E. Up to 20 dB
  /// (`lowEReadAtTheHighELagEndsAtItsOwnPeriod`) low E still reads right.
  /// See the design doc, Technical Plan step 4.
  @Test func goalG4FourthHarmonic30dBAboveTheRest() {
    let f0 = Self.strings[0].hz
    let signal = Self.tone(f0, [-30, -30, -30, 0, -30, -30, -30, -30])
    let result = Self.check(signal, startHarmonicOf: f0, h: 4)
    withKnownIssue("absolute margin: a 4th harmonic 30 dB above the rest reads as high E") {
      #expect(abs(Double(result.lag) - Self.sr / f0) <= 2, "k = \(result.k)")
    }
  }

  // MARK: Steps 3–5 together

  @Test(arguments: 0..<6) func cleanSinesWithinATenthOfACent(string: Int) throws {
    let f0 = Self.strings[string].hz
    let frame = try #require(analyze(Self.input(sine(f0: f0, duration: 0.2)), sampleRate: Self.sr))
    #expect(abs(cents(frame.hz, relativeTo: f0)) < 0.1)
  }

  @Test func parabolaBeatsTheWholeLagOnHighE() throws {
    let f0 = Self.strings[5].hz
    let frame = try #require(analyze(Self.input(sine(f0: f0, duration: 0.2)), sampleRate: Self.sr))
    let refined = abs(cents(frame.hz, relativeTo: f0))
    let whole = abs(cents(Self.sr / Double(frame.lag), relativeTo: f0))
    #expect(refined < 0.1)
    #expect(refined < whole)
  }

  @Test func rmsOfAFullScaleSineIsAbout3dBDown() {
    let s = sine(f0: 1000, duration: 0.1, levelDBFS: -3.0103)
    #expect(abs(rmsDBFS(s) - -3.0103) < 0.01)
    #expect(rmsDBFS([Float](repeating: 0, count: 10)) == -160)
  }
}
