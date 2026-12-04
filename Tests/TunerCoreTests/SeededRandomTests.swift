import Testing
import TunerTestSupport

@Suite struct SeededRandomTests {
  @Test func sameSeedSameSequence() {
    var a = SplitMix64(seed: 42)
    var b = SplitMix64(seed: 42)
    for _ in 0..<100 { #expect(a.next() == b.next()) }
    #expect(a.seed == 42)
  }

  @Test func differentSeedsDiffer() {
    var a = SplitMix64(seed: 1)
    var b = SplitMix64(seed: 2)
    #expect((0..<10).map { _ in a.next() } != (0..<10).map { _ in b.next() })
  }
}
