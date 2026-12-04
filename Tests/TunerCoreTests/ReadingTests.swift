import Testing

@testable import TunerCore

@Suite struct ReadingTests {
  @Test func noSignalHasNoPitchAndKeepsPluckID() {
    let r = Reading.noSignal(pluckID: 7)
    #expect(r.hz == nil)
    #expect(r.pluckID == 7)
    #expect(r.confidence == 0)
  }
}
