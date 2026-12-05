import Testing
import TunerTestSupport

@testable import TunerCore

/// The auto-mode lock on synthetic signals. Real playing is checked on the
/// phone in milestone 4.
@Suite(.fullTier, .tags(.slow)) struct LockTests {
  static func named(_ shown: [(time: Double, display: Display)]) -> [String] {
    shown.compactMap { Goal.string(of: $0.display)?.name }
  }

  @Test func lowEWithHighEAndBRingingKeepsTheLock() {
    var p = Pluck.phoneLike(f0: Goal.strings[0].hz)
    p.duration = 2.5
    p.background = [
      BackgroundString(f0: Goal.strings[5].hz, levelDB: -25),
      BackgroundString(f0: Goal.strings[4].hz, levelDB: -25),
    ]
    let names = Self.named(Goal.run(Goal.audio(p)))
    #expect(!names.isEmpty)
    #expect(Set(names) == ["E2"])
  }

  @Test func newPluckMovesTheLockAndSilenceReleasesIt() {
    var e = Pluck.phoneLike(f0: Goal.strings[0].hz)
    e.duration = 1.5
    var a = Pluck.phoneLike(f0: Goal.strings[1].hz)
    a.duration = 1.5
    let shown = Goal.run(Goal.audio(e) + render(a) + silence(seconds: 2))
    let names = Self.named(shown)
    #expect(names.first == "E2")
    #expect(names.last == "A2")
    #expect(Set(names) == ["E2", "A2"])
    #expect(shown.last?.display == .noSignal)
  }

  @Test func attackFromTheWrongRangeSettlesOnTheRightString() {
    var p = Pluck.phoneLike(f0: Goal.strings[1].hz)
    p.attackGlideCents = -300
    p.attackGlideSeconds = 0.06
    p.duration = 1.5
    let shown = Goal.run(Goal.audio(p))
    #expect(Set(Self.named(shown)) == ["A2"])
    // Nothing is named before the first settled reading.
    let firstNamed = shown.firstIndex { Goal.string(of: $0.display) != nil }!
    #expect(shown[..<firstNamed].allSatisfy { [.waiting, .settling].contains($0.display) })
  }

  /// A second string started with no loudness rise: the lock is released
  /// once the reading leaves the match limit.
  @Test func missedOnsetReleasesPastTheMatchLimit() {
    var e = Pluck.phoneLike(f0: Goal.strings[0].hz)
    e.duration = 1.5
    e.decaySeconds = 100
    var d = Pluck.phoneLike(f0: Goal.strings[2].hz)
    d.duration = 1.5
    d.decaySeconds = 100
    d.transient = nil
    d.levelDBFS = e.levelDBFS
    // Cross-fade over 50 ms so the level never rises.
    var first = Goal.audio(e)
    let second = render(d)
    let fade = 2400
    let joinAt = first.count - fade
    for i in 0..<fade {
      let w = Float(i) / Float(fade)
      first[joinAt + i] = first[joinAt + i] * (1 - w) + second[i] * w
    }
    let audio = first + second[fade...]
    let names = Self.named(Goal.run(audio))
    #expect(names.first == "E2")
    #expect(names.last == "D3")
  }

  @Test func lockStaysWhileThePegTurns() {
    var p = Pluck.phoneLike(f0: Goal.strings[3].hz)
    p.duration = 3
    p.decaySeconds = 10
    p.pitchRamp = [RampPoint(t: 1, cents: 0), RampPoint(t: 2.5, cents: -40)]
    let shown = Goal.run(Goal.audio(p))
    #expect(Set(Self.named(shown)) == ["G3"])
  }
}
