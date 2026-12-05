import Testing

@testable import TunerCore

@Suite struct RingBufferTests {
  @Test func countGrowsToCapacityAndStays() {
    var r = RingBuffer(capacity: 4)
    #expect(r.count == 0 && !r.isFull)
    r.append(contentsOf: [1, 2, 3])
    #expect(r.count == 3)
    r.append(contentsOf: [4, 5, 6])
    #expect(r.count == 4 && r.isFull)
  }

  @Test func copyLatestBeforeAndAfterWrap() {
    var r = RingBuffer(capacity: 5)
    var out: [Float] = [99, 99, 99, 99, 99, 99, 99]
    r.append(contentsOf: [1, 2, 3])
    r.copyLatest(3, into: &out)
    #expect(out == [1, 2, 3])
    r.append(contentsOf: [4, 5, 6, 7])
    r.copyLatest(5, into: &out)
    #expect(out == [3, 4, 5, 6, 7])
    r.copyLatest(2, into: &out)
    #expect(out == [6, 7])
  }

  @Test func chunkLargerThanCapacityKeepsTheNewest() {
    var r = RingBuffer(capacity: 3)
    var out: [Float] = []
    r.append(contentsOf: [1, 2, 3, 4, 5, 6, 7])
    r.copyLatest(3, into: &out)
    #expect(out == [5, 6, 7])
  }

  @Test func appendOneSampleAtATime() {
    var r = RingBuffer(capacity: 3)
    var out: [Float] = []
    for i in 1...10 { r.append(contentsOf: [Float(i)]) }
    r.copyLatest(3, into: &out)
    #expect(out == [8, 9, 10])
  }

  @Test func removeAllEmpties() {
    var r = RingBuffer(capacity: 3)
    var out: [Float] = []
    r.append(contentsOf: [1, 2, 3])
    r.removeAll()
    #expect(r.count == 0)
    r.append(contentsOf: [9])
    r.copyLatest(1, into: &out)
    #expect(out == [9])
  }
}
