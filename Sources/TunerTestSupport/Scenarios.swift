import TunerCore

/// A UI event a scenario can script.
public enum ScenarioEvent: Codable, Sendable, Equatable {
  case toggleManual
  case swipeNext
  case swipePrevious
  case tap(Int)

  public var event: Event {
    switch self {
    case .toggleManual: .toggleManual
    case .swipeNext: .swipeNext
    case .swipePrevious: .swipePrevious
    case .tap(let i): .tap(i)
    }
  }
}

/// One step of a scenario.
public enum Step: Codable, Sendable, Equatable {
  case pluck(Pluck)
  case pause(seconds: Double)
  case event(ScenarioEvent)
}

/// A display state a scenario expects, with ranges where the real display
/// has exact values. Strings are named as in `GuitarString.name`.
public enum ExpectedDisplay: Codable, Sendable, Equatable {
  case needle(string: String, minCents: Double, maxCents: Double)
  case tuneUp(String)
  case tuneDown(String)
  case farBelow(String)
  case farAbove(String)
  case notThisString(String)
  case unclear
  case settling
  case waiting
  case noSignal

  public func matches(_ display: Display) -> Bool {
    switch (self, display) {
    case (.needle(let name, let lo, let hi), .needle(let s, let c, _, _)):
      s.name == name && c >= lo && c <= hi
    case (.tuneUp(let name), .tuneUp(let s)),
      (.tuneDown(let name), .tuneDown(let s)),
      (.farBelow(let name), .farBelow(let s)),
      (.farAbove(let name), .farAbove(let s)),
      (.notThisString(let name), .notThisString(let s)):
      s.name == name
    case (.unclear, .unclear), (.settling, .settling), (.waiting, .waiting),
      (.noSignal, .noSignal):
      true
    default:
      false
    }
  }
}

/// An event at a sample offset in rendered audio.
public struct TimedEvent: Sendable, Equatable {
  public var sampleOffset: Int
  public var event: Event

  public init(sampleOffset: Int, event: Event) {
    self.sampleOffset = sampleOffset
    self.event = event
  }
}

/// A scenario rendered to audio and timed events.
public struct RenderedScenario: Sendable {
  public var audio: [Float]
  public var events: [TimedEvent]
}

/// A named, scripted sequence of plucks, pauses and UI events, with the
/// display states it must produce. Every scenario starts in auto mode,
/// listening, with 0.3 s of silence.
public struct Scenario: Codable, Sendable, Equatable {
  public var name: String
  public var steps: [Step]
  /// Must appear, in this order, as a subsequence of the displayed states.
  public var expected: [ExpectedDisplay]
  /// If true, every displayed state must match the current or the next
  /// expected state: nothing else may appear.
  public var exhaustive: Bool

  public init(
    name: String, steps: [Step], expected: [ExpectedDisplay], exhaustive: Bool = false
  ) {
    self.name = name
    self.steps = steps
    self.expected = expected
    self.exhaustive = exhaustive
  }

  /// Whether `shown` satisfies `expected`.
  public func matches(_ shown: [Display]) -> Bool {
    if exhaustive {
      var i = 0
      for display in shown {
        if i < expected.count && expected[i].matches(display) { continue }
        if i + 1 < expected.count && expected[i + 1].matches(display) {
          i += 1
          continue
        }
        return false
      }
      return i == expected.count - 1
    }
    var i = 0
    for display in shown where i < expected.count && expected[i].matches(display) {
      i += 1
    }
    return i == expected.count
  }
}

/// Renders a scenario: 0.3 s of silence, then the steps in order.
public func render(_ scenario: Scenario, sampleRate: Double = 48_000) -> RenderedScenario {
  var audio = silence(seconds: 0.3, sampleRate: sampleRate)
  var events: [TimedEvent] = []
  for step in scenario.steps {
    switch step {
    case .pluck(var pluck):
      pluck.sampleRate = sampleRate
      audio += render(pluck)
    case .pause(let seconds):
      audio += silence(seconds: seconds, sampleRate: sampleRate)
    case .event(let e):
      events.append(TimedEvent(sampleOffset: audio.count, event: e.event))
    }
  }
  return RenderedScenario(audio: audio, events: events)
}

extension Scenario {
  static func target(_ i: Int) -> Double { Tuning.standard[i].hz }

  static func pluck(
    _ string: Int, cents: Double = 0, duration: Double = 2.5,
    configure: (inout Pluck) -> Void = { _ in }
  ) -> Step {
    var p = Pluck.phoneLike(f0: frequency(from: target(string), offsetCents: cents))
    p.duration = duration
    configure(&p)
    return .pluck(p)
  }

  /// The end-to-end cases, shared by Linux (`ScenarioTests`) and the Mac
  /// integration tests.
  public static let all: [Scenario] = [
    Scenario(
      name: "auto-low-e-in-tune",
      steps: [pluck(0)],
      expected: [.waiting, .settling, .needle(string: "E2", minCents: -3, maxCents: 3)]),
    Scenario(
      name: "auto-low-e-flat-then-into-tune",
      steps: [
        pluck(0, duration: 3.5) {
          $0.pitchRamp = [RampPoint(t: 1.0, cents: -30), RampPoint(t: 2.5, cents: 0)]
        }
      ],
      expected: [
        .settling, .needle(string: "E2", minCents: -40, maxCents: -20),
        .needle(string: "E2", minCents: -3, maxCents: 3),
      ]),
    Scenario(
      name: "auto-low-e-then-a-sharp",
      steps: [pluck(0), pluck(1, cents: 20)],
      expected: [
        .settling, .needle(string: "E2", minCents: -3, maxCents: 3), .settling,
        .needle(string: "A2", minCents: 15, maxCents: 25),
      ]),
    Scenario(
      name: "auto-slack-g-reads-d",
      steps: [pluck(3, cents: -400)],
      expected: [.settling, .tuneDown("D3")]),
    Scenario(
      name: "auto-unclear-band",
      steps: [pluck(0, cents: 250)],
      expected: [.settling, .unclear]),
    Scenario(
      name: "manual-slack-g-rising",
      steps: [
        .event(.toggleManual), .event(.tap(3)),
        pluck(3, cents: -400, duration: 10) {
          $0.decaySeconds = 8
          $0.pitchRamp = [RampPoint(t: 1, cents: 0), RampPoint(t: 8, cents: 400)]
        },
      ],
      expected: [
        .waiting, .farBelow("G3"), .tuneUp("G3"),
        .needle(string: "G3", minCents: -3, maxCents: 3),
      ]),
    Scenario(
      name: "manual-wrong-strings",
      steps: [.event(.toggleManual), pluck(5), .pause(seconds: 1.5), pluck(1)],
      expected: [.waiting, .notThisString("E2"), .noSignal, .farAbove("E2")]),
    Scenario(
      name: "manual-swipe-through-returns-to-auto",
      steps: [.event(.toggleManual)]
        + Array(repeating: .event(.swipeNext), count: Tuning.standard.count)
        + [pluck(1)],
      expected: [.waiting, .settling, .needle(string: "A2", minCents: -3, maxCents: 3)]),
    Scenario(
      name: "silence",
      steps: [.pause(seconds: 2)],
      expected: [.waiting],
      exhaustive: true),
    Scenario(
      name: "auto-attack-glides-up-into-range",
      steps: [
        pluck(1) {
          $0.attackGlideCents = -300
          $0.attackGlideSeconds = 0.06
        },
        .pause(seconds: 1.5),
      ],
      expected: [
        .waiting, .settling, .needle(string: "A2", minCents: -20, maxCents: 5), .noSignal,
      ],
      exhaustive: true),
  ]
}
