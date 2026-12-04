import Foundation
import Testing
import TunerTestSupport

@testable import TunerCore

@Suite struct DetectorTests {
  typealias C = TunerConstants
  static let a2 = Tuning.standard[1].hz

  /// A clean A2 with no noise, after 0.2 s of silence.
  static func cleanA2(sampleRate: Double = 48_000, level: Double = -20, duration: Double = 1.2)
    -> [Float]
  {
    var p = Pluck.clean(f0: a2)
    p.sampleRate = sampleRate
    p.levelDBFS = level
    p.duration = duration
    p.noiseDBFS = nil
    return silence(seconds: 0.2, sampleRate: sampleRate) + render(p)
  }

  /// Runs `audio` through a detector in chunks of the given sizes (cycled)
  /// and returns every reading with the sample time it was returned at.
  static func readings(
    _ audio: [Float], sampleRate: Double = 48_000, chunks: [Int] = [256],
    detector: inout Detector
  ) -> [(time: Int, reading: Reading)] {
    var out: [(Int, Reading)] = []
    var start = 0
    var i = 0
    while start < audio.count {
      let end = min(audio.count, start + chunks[i % chunks.count])
      if let r = detector.process(chunk: Array(audio[start..<end])) { out.append((end, r)) }
      start = end
      i += 1
    }
    return out
  }

  static func readings(_ audio: [Float], sampleRate: Double = 48_000, chunks: [Int] = [256])
    -> [(time: Int, reading: Reading)]
  {
    var d = Detector(sampleRate: sampleRate)
    return readings(audio, sampleRate: sampleRate, chunks: chunks, detector: &d)
  }

  static func lastSettledHz(_ rs: [(time: Int, reading: Reading)]) -> Double? {
    rs.last { $0.reading.phase == .settled && $0.reading.hz != nil }?.reading.hz
  }

  // MARK: Same answer however the audio arrives

  @Test func sameReadingAt44And48kHz() throws {
    let a = try #require(Self.lastSettledHz(Self.readings(Self.cleanA2(sampleRate: 48_000))))
    let b = try #require(
      Self.lastSettledHz(
        Self.readings(Self.cleanA2(sampleRate: 44_100), sampleRate: 44_100)))
    #expect(abs(cents(a, relativeTo: b)) < 0.1)
  }

  @Test func sameReadingForAnyChunkSize() throws {
    let audio = Self.cleanA2()
    let reference = try #require(Self.lastSettledHz(Self.readings(audio, chunks: [256])))
    var rng = SplitMix64(seed: 2026)
    let random = (0..<200).map { _ in Int.random(in: 1...3000, using: &rng) }
    for chunks in [[1], [64], [4800], random] {
      let hz = try #require(Self.lastSettledHz(Self.readings(audio, chunks: chunks)))
      #expect(abs(cents(hz, relativeTo: reference)) < 0.1, "chunks \(chunks.prefix(3)), seed 2026")
    }
  }

  @Test func sameReadingAtAnyLevel() throws {
    let quiet = try #require(Self.lastSettledHz(Self.readings(Self.cleanA2(level: -40))))
    let loud = try #require(Self.lastSettledHz(Self.readings(Self.cleanA2(level: -6))))
    #expect(abs(cents(quiet, relativeTo: loud)) < 0.1)
  }

  // MARK: Plucks

  static func pluckCount(_ audio: [Float]) -> Int {
    var d = Detector(sampleRate: 48_000)
    _ = readings(audio, detector: &d)
    return d.pluckID
  }

  static func pluck(_ f0: Double, level: Double = -20, duration: Double = 1.0, decay: Double = 2)
    -> [Float]
  {
    var p = Pluck.phoneLike(f0: f0)
    p.levelDBFS = level
    p.duration = duration
    p.decaySeconds = decay
    return render(p)
  }

  static func mix(_ a: [Float], _ b: [Float], at offset: Int) -> [Float] {
    var out = a
    if out.count < offset + b.count {
      out += [Float](repeating: 0, count: offset + b.count - out.count)
    }
    for (i, x) in b.enumerated() { out[offset + i] += x }
    return out
  }

  @Test func onePluckOneID() {
    #expect(Self.pluckCount(silence(seconds: 0.3) + Self.pluck(Self.a2)) == 1)
  }

  @Test func rePluckingTheSameStringWhileItRings() {
    let audio = silence(seconds: 0.3) + Self.pluck(Self.a2, duration: 1.5) + Self.pluck(Self.a2)
    #expect(Self.pluckCount(audio) == 2)
  }

  @Test func secondStringWhileTheFirstRings() {
    let first = silence(seconds: 0.3) + Self.pluck(Self.a2, duration: 2.5)
    let audio = Self.mix(first, Self.pluck(Tuning.standard[2].hz, level: -14), at: 72_000)
    #expect(Self.pluckCount(audio) == 2)
  }

  @Test func pegNoiseIsNotAPluck() {
    let ringing = silence(seconds: 0.3) + Self.pluck(Self.a2, duration: 2.5, decay: 20)
    let audio = Self.mix(ringing, pegNoise(duration: 1.5, levelDB: -40, seed: 3), at: 48_000)
    #expect(Self.pluckCount(audio) == 1)
  }

  @Test func twoRisesWithinTheRefractoryTimeCountOnce() {
    let first = silence(seconds: 0.3) + Self.pluck(Self.a2, level: -30)
    let gap = Int(C.onsetRefractorySeconds / 2 * 48_000)
    let audio = Self.mix(first, Self.pluck(Self.a2, level: -14), at: 14_400 + gap)
    #expect(Self.pluckCount(audio) == 1)
  }

  @Test func resetKeepsPluckIDAndInitContinuesFromIt() {
    var d = Detector(sampleRate: 48_000)
    _ = Self.readings(silence(seconds: 0.3) + Self.pluck(Self.a2), detector: &d)
    #expect(d.pluckID == 1)
    d.reset()
    #expect(d.pluckID == 1)
    var replacement = Detector(sampleRate: 44_100, firstPluckID: d.pluckID)
    _ = Self.readings(
      silence(seconds: 0.3, sampleRate: 44_100)
        + render(
          {
            var p = Pluck.phoneLike(f0: Self.a2)
            p.sampleRate = 44_100
            p.duration = 1
            return p
          }()), sampleRate: 44_100, detector: &replacement)
    #expect(replacement.pluckID == 2)
  }

  // MARK: Start-up, silence and hold

  @Test func nothingUntilTheRingBufferIsFull() {
    var d = Detector(sampleRate: 48_000)
    let needed = C.windowSamples(sampleRate: 48_000) + lagRange(sampleRate: 48_000).maxLag
    let tone = sine(f0: Self.a2, duration: 1)
    for i in 0..<(needed - 1) { #expect(d.process(chunk: [tone[i]]) == nil) }
    var got: Reading?
    for i in (needed - 1)..<(needed + 512) where got == nil {
      got = d.process(chunk: [tone[i]])
    }
    #expect(got != nil)
  }

  @Test func silenceAfterInitOrResetIsNilNeverNoSignal() {
    var d = Detector(sampleRate: 48_000)
    #expect(Self.readings(silence(seconds: 2), detector: &d).isEmpty)
    _ = Self.readings(Self.cleanA2(), detector: &d)
    d.reset()
    #expect(Self.readings(silence(seconds: 2), detector: &d).isEmpty)
  }

  @Test func holdLastsHoldSecondsThenNoSignal() throws {
    var d = Detector(sampleRate: 48_000)
    let rs = Self.readings(Self.cleanA2(duration: 1) + silence(seconds: 2), detector: &d)
    let firstNoSignal = try #require(rs.firstIndex { $0.reading.hz == nil })
    // The reading shown just before no signal is the held one: find when
    // it was first made.
    let held = rs[firstNoSignal - 1].reading
    let made = try #require(rs.first { $0.reading == held })
    let hop = C.hopSamples(sampleRate: 48_000)
    let hold = Int(C.holdSeconds * 48_000)
    let heldFor = rs[firstNoSignal].time - made.time
    #expect(heldFor >= hold)
    #expect(heldFor < hold + hop)
    // Every reading in between is the held one, unchanged.
    let madeIndex = try #require(rs.firstIndex { $0.reading == held })
    #expect(rs[madeIndex..<firstNoSignal].allSatisfy { $0.reading == held })
    #expect(rs.last?.reading.hz == nil)
  }

  // MARK: Settling

  @Test func roughThenSettled() throws {
    let rs = Self.readings(Self.cleanA2())
    let onset = 0.2 * 48_000
    let skip = C.settleSkipSeconds * 48_000
    for (time, r) in rs where r.hz != nil {
      let since = Double(time) - onset
      if since < skip { #expect(r.phase == .rough, "at \(since / 48_000) s") }
      if since > skip + 0.05 * 48_000 { #expect(r.phase == .settled, "at \(since / 48_000) s") }
    }
    // The first settled reading has settleMinFrames frames behind it: the
    // two hops before it were rough.
    let firstSettled = try #require(rs.firstIndex { $0.reading.phase == .settled })
    #expect(firstSettled >= C.settleMinFrames - 1)
    for i in (firstSettled - (C.settleMinFrames - 1))..<firstSettled {
      #expect(rs[i].reading.phase == .rough)
    }
  }

  @Test func ringingNoteAtResetSettlesAfterMinFrames() {
    var d = Detector(sampleRate: 48_000)
    let tone = sine(f0: Self.a2, duration: 2)
    _ = d.process(chunk: Array(tone[0..<48_000]))
    d.reset()
    let rs = Self.readings(Array(tone[48_000...]), detector: &d)
    let phases = rs.prefix(C.settleMinFrames + 1).map(\.reading.phase)
    #expect(
      Array(phases.prefix(C.settleMinFrames - 1))
        == Array(repeating: .rough, count: C.settleMinFrames - 1))
    #expect(phases[C.settleMinFrames - 1] == .settled)
  }

  @Test func settledMedianFollowsAPegTurn() throws {
    var p = Pluck.clean(f0: Self.a2)
    p.noiseDBFS = nil
    p.duration = 3
    p.decaySeconds = 20
    p.pitchRamp = [RampPoint(t: 1, cents: 0), RampPoint(t: 2, cents: 30)]
    let rs = Self.readings(silence(seconds: 0.2) + render(p))
    let at = { (seconds: Double) -> Double? in
      rs.last { Double($0.time) <= (0.2 + seconds) * 48_000 }?.reading.hz
    }
    let before = try #require(at(0.9))
    let after = try #require(at(2.9))
    #expect(abs(cents(before, relativeTo: Self.a2)) < 0.5)
    #expect(abs(cents(after, relativeTo: Self.a2) - 30) < 0.5)
  }

  // MARK: No known answer needed

  @Test func resamplingByTwoCentsReadsTwoCentsHigher() throws {
    func reading(_ f0: Double) throws -> Double {
      var p = Pluck.phoneLike(f0: f0)
      p.duration = 1.2
      return try #require(Self.lastSettledHz(Self.readings(silence(seconds: 0.2) + render(p))))
    }
    let base = try reading(Self.a2)
    let shifted = try reading(Self.a2 * Foundation.pow(2, 2.0 / 1200))
    #expect(abs(cents(shifted, relativeTo: base) - 2) <= 0.05)
  }

  // MARK: Difference methods

  /// The FFT and direct difference functions give the same readings.
  @Test(arguments: [0, 3, 5]) func bothDifferenceMethodsReadTheSame(string: Int) {
    var p = Pluck.phoneLike(f0: Tuning.standard[string].hz)
    p.duration = 1.5
    let audio = silence(seconds: 0.25) + render(p)
    var a = Detector(sampleRate: 48_000, differenceMethod: .fft)
    var b = Detector(sampleRate: 48_000, differenceMethod: .direct)
    var start = 0
    var compared = 0
    while start < audio.count {
      let chunk = Array(audio[start..<min(audio.count, start + 1024)])
      let ra = a.process(chunk: chunk)
      let rb = b.process(chunk: chunk)
      #expect((ra == nil) == (rb == nil))
      if let ra, let rb {
        #expect(ra.phase == rb.phase && ra.pluckID == rb.pluckID)
        #expect(ra.debug.lag == rb.debug.lag && ra.debug.subharmonicK == rb.debug.subharmonicK)
        #expect((ra.hz == nil) == (rb.hz == nil))
        if let ha = ra.hz, let hb = rb.hz {
          #expect(abs(cents(ha, relativeTo: hb)) < 0.01, "\(ha) vs \(hb)")
          compared += 1
        }
      }
      start += 1024
    }
    #expect(compared > 50)
  }

  // MARK: Speed (full tier)

  @Test(.fullTier, .tags(.performance)) func detectorPerformanceTenSecondsUnderOneSecond() {
    var p = Pluck.phoneLike(f0: Tuning.standard[0].hz)
    p.duration = 10
    let audio = render(p)
    var d = Detector(sampleRate: 48_000)
    let clock = ContinuousClock()
    let elapsed = clock.measure {
      var start = 0
      while start < audio.count {
        let end = min(audio.count, start + 1024)
        _ = d.process(chunk: Array(audio[start..<end]))
        start = end
      }
    }
    #expect(elapsed < .seconds(1), "10 s of audio took \(elapsed)")
  }
}
