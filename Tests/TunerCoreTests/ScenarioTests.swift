import Foundation
import Testing
import TunerTestSupport

@testable import TunerCore

/// The Linux half of the end-to-end tests: each scenario through
/// `PipelineRunner` (Detector → reduce).
@Suite(.fullTier, .tags(.slow)) struct ScenarioTests {
  @Test(arguments: Scenario.all.map(\.name))
  func scenarioProducesItsExpectedStates(name: String) {
    let scenario = Scenario.all.first { $0.name == name }!
    let rendered = render(scenario, sampleRate: 48_000)
    var runner = PipelineRunner(sampleRate: 48_000)
    let shown = runner.run(audio: rendered.audio, events: rendered.events)
    #expect(scenario.matches(shown), "\(name): shown \(Self.summary(shown))")
  }

  @Test func scenariosAreCodable() throws {
    // Scenarios carry no tuples or infinities, so they encode and decode.
    for scenario in Scenario.all {
      let data = try JSONEncoder().encode(scenario)
      #expect(try JSONDecoder().decode(Scenario.self, from: data) == scenario)
    }
  }

  static func summary(_ shown: [Display]) -> String {
    var out: [String] = []
    for d in shown {
      let s: String =
        switch d {
        case .needle(let g, let c, _, _): "needle(\(g.name) \(Int(c.rounded())))"
        case .tuneUp(let g): "tuneUp(\(g.name))"
        case .tuneDown(let g): "tuneDown(\(g.name))"
        case .farBelow(let g): "farBelow(\(g.name))"
        case .farAbove(let g): "farAbove(\(g.name))"
        case .notThisString(let g): "notThisString(\(g.name))"
        default: "\(d)"
        }
      if out.last != s { out.append(s) }
    }
    return out.joined(separator: " → ")
  }
}
