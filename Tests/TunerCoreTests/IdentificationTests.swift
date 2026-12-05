import Testing
import TunerTestSupport

@testable import TunerCore

/// Goal G3: auto mode picks the right string, and reads it accurately.
@Suite(.fullTier, .tags(.slow)) struct IdentificationTests {
  /// The realistic pluck (weak fundamental, sharp overtones, attack
  /// transient and glide) locks the right string, and only that string.
  @Test(arguments: 0..<6) func realisticPluckLocksTheRightString(string: Int) {
    for offset in Goal.offsets10 {
      var p = Pluck.phoneLike(f0: Goal.detuned(string, offset))
      p.duration = 1.5
      let shown = Goal.run(Goal.audio(p))
      let named = shown.compactMap { Goal.string(of: $0.display) }
      #expect(!named.isEmpty, "\(Goal.strings[string].name) \(offset): never locked")
      #expect(
        named.allSatisfy { $0 == Goal.strings[string] },
        "\(Goal.strings[string].name) \(offset): showed \(Set(named.map(\.name)))")
    }
  }

  /// A clean pluck (no inharmonicity, no glide) reads within ±0.5 cents of
  /// its offset from 0.75 s onward. The realistic pluck isn't used here:
  /// its sharp overtones and leftover glide make a correct detector read
  /// 0.3–0.6 cents sharp. Accuracy on real strings is checked in G2.
  @Test(arguments: 0..<6) func cleanPluckWithinHalfACent(string: Int) {
    for offset in Goal.offsets10 {
      var p = Pluck.clean(f0: Goal.detuned(string, offset))
      p.duration = 1.5
      let shown = Goal.run(Goal.audio(p))
      let late = shown.filter { $0.time >= 0.25 + 0.75 }
      #expect(!late.isEmpty)
      let target = Goal.strings[string]
      for (time, display) in late {
        switch display {
        case .needle(let s, let c, _, true) where s == target:
          #expect(abs(c - offset) <= 0.5, "\(target.name) \(offset) at \(time) s: \(c)")
        case .tuneUp(let s) where s == target && offset <= -TunerConstants.needleZoneCents + 0.5,
          .tuneDown(let s) where s == target && offset >= TunerConstants.needleZoneCents - 0.5:
          // Outside the needle zone the display has no cents to check. At the
          // zone edge (±50) a reading within 0.5 cents can fall either side.
          break
        default:
          Issue.record("\(target.name) \(offset) at \(time) s: \(display)")
        }
      }
    }
  }
}
