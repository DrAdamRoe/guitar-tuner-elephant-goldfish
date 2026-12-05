import Testing
import TunerTestSupport

@testable import TunerCore

/// Goal G5: manual mode never shows a wrong string as close to in tune.
@Suite(.fullTier, .tags(.slow)) struct ManualWrongStringTests {
  @Test(arguments: 0..<6) func wrongStringIsNeverACloseCall(expected: Int) {
    for plucked in Goal.strings.indices where plucked != expected {
      for offset in Goal.offsets30 {
        var p = Pluck.phoneLike(f0: Goal.detuned(plucked, offset))
        p.duration = 1.0
        let shown = Goal.run(Goal.audio(p), manualIndex: expected)
        let bad = shown.map(\.display).filter(Goal.isCloseCall)
        #expect(
          bad.isEmpty,
          "expected \(Goal.strings[expected].name), plucked \(Goal.strings[plucked].name) \(offset): \(bad.first.map { "\($0)" } ?? "")"
        )
        let hints = shown.map(\.display).filter {
          switch $0 {
          case .farBelow, .farAbove, .notThisString: true
          default: false
          }
        }
        #expect(!hints.isEmpty, "no hint for \(Goal.strings[plucked].name) \(offset)")
      }
    }
  }
}
