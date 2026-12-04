import Testing

@testable import TunerCore

@Suite struct MathTests {
  @Test func octaveIsExactly1200Cents() {
    #expect(abs(cents(880, relativeTo: 440) - 1200) < 1e-9)
    #expect(abs(cents(220, relativeTo: 440) + 1200) < 1e-9)
  }

  @Test func unisonIsZeroCents() {
    #expect(cents(Tuning.a4, relativeTo: Tuning.a4) == 0)
  }

  @Test(arguments: [82.4069, 110, 196, 329.6276, 1000])
  func frequencyInvertsCents(x: Double) {
    let r = Tuning.a4
    let back = frequency(from: r, offsetCents: cents(x, relativeTo: r))
    #expect(abs(back - x) < 1e-9 * x)
  }

  @Test func knownValueE4BelowA4() {
    let e4 = Tuning.standard[5].hz
    #expect(abs(cents(e4, relativeTo: Tuning.a4) - -500) < 1e-9)
  }

  @Test func wrappersMatchDefinitions() {
    #expect(log2d(8) == 3)
    #expect(exp2d(-1) == 0.5)
    #expect(abs(log10d(1000) - 3) < 1e-12)
  }
}
