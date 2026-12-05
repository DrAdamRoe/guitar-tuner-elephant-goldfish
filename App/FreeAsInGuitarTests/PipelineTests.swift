import AVFoundation
import Foundation
import Testing
import TunerCore
import TunerTestSupport
import os

@testable import FreeAsInGuitar

/// An audio source that plays nothing and counts `start` and `stop`.
nonisolated final class StubSource: AudioSource {
  let messages: AsyncStream<AudioMessage>
  private let counts = OSAllocatedUnfairLock(initialState: (starts: 0, stops: 0))

  init() {
    (messages, _) = AsyncStream.makeStream(of: AudioMessage.self)
  }

  var starts: Int { counts.withLock { $0.starts } }
  var stops: Int { counts.withLock { $0.stops } }
  func start() { counts.withLock { $0.starts += 1 } }
  func stop() { counts.withLock { $0.stops += 1 } }
  func requestPermission() async -> Bool { true }
}

/// The real pipeline (`AnalysisActor` → `TunerModel` → `reduce`) in the
/// Simulator, driven chunk by chunk so every result is exact. The time limit
/// turns a hang into a failure.
@MainActor @Suite(.timeLimit(.minutes(1))) struct PipelineTests {
  static let chunk = 1024
  static let sampleRate = 48_000.0

  /// A model and actor, listening in auto mode, readings wired to the model.
  func makePipeline(source: any AudioSource = StubSource()) async -> (TunerModel, AnalysisActor) {
    let analysis = AnalysisActor()
    let model = TunerModel(source: source, analysis: analysis)
    await analysis.setDeliver { model.receive($0) }
    model.send(.appLaunched)
    await model.waitForEffects()
    model.send(.permissionGranted)
    await model.waitForEffects()
    return (model, analysis)
  }

  /// Feeds `audio` in chunks numbered from `firstSeq`, sending each event
  /// before the first chunk at or after its offset. Returns every distinct
  /// display, starting with the current one.
  func drive(
    _ audio: [Float], events: [TimedEvent] = [], model: TunerModel, analysis: AnalysisActor,
    firstSeq: Int = 0
  ) async -> [Display] {
    var shown = [model.state.display]
    func record() {
      if model.state.display != shown.last { shown.append(model.state.display) }
    }
    var pending = events.sorted { $0.sampleOffset < $1.sampleOffset }[...]
    var start = 0
    var seq = firstSeq
    while start < audio.count {
      while let next = pending.first, next.sampleOffset <= start {
        model.send(next.event)
        await model.waitForEffects()
        record()
        pending = pending.dropFirst()
      }
      let end = min(start + Self.chunk, audio.count)
      await analysis.consume(
        .chunk(
          seq: seq, samples: Array(audio[start..<end]), sampleRate: Self.sampleRate,
          hostTime: 0))
      await model.waitForEffects()
      record()
      seq += 1
      start = end
    }
    return shown
  }

  @Test(arguments: Scenario.all.map(\.name))
  func scenario(name: String) async {
    let scenario = Scenario.all.first { $0.name == name }!
    let rendered = render(scenario, sampleRate: Self.sampleRate)
    let (model, analysis) = await makePipeline()
    let shown = await drive(
      rendered.audio, events: rendered.events, model: model, analysis: analysis)
    #expect(scenario.matches(shown), "\(name): shown \(shown)")
  }

  /// The direct difference method, switched on as the overlay does, gives
  /// the same end-to-end result.
  @Test func scenarioWithDirectDifferenceMethod() async {
    let scenario = Scenario.all.first { $0.name == "auto-low-e-then-a-sharp" }!
    let rendered = render(scenario, sampleRate: Self.sampleRate)
    let (model, analysis) = await makePipeline()
    model.toggleDifferenceMethod()
    await model.waitForEffects()
    #expect(await analysis.differenceMethod == .direct)
    let shown = await drive(
      rendered.audio, events: rendered.events, model: model, analysis: analysis)
    #expect(scenario.matches(shown), "shown \(shown)")
  }

  /// At full speed with a slow consumer, every chunk of the bundled
  /// `stream-test.wav` arrives, in order.
  @Test func fileSourceDeliversEveryChunkInOrder() async throws {
    let url = try #require(Bundle.main.url(forResource: "stream-test", withExtension: "wav"))
    let frames = try AVAudioFile(forReading: url).length
    let expected = Int((frames + Int64(Self.chunk) - 1) / Int64(Self.chunk))
    let source = FileAudioSource(
      urls: [url], pace: .asFastAsPossible, stepThroughFiles: false, onSystemEvent: { _ in })
    source.start()
    var seqs: [Int] = []
    // The stream ends after the last file.
    for await message in source.messages {
      guard case .chunk(let seq, _, _, _) = message else { continue }
      seqs.append(seq)
      try await Task.sleep(for: .milliseconds(2))  // the slow consumer
    }
    source.stop()
    #expect(
      seqs == Array(0..<expected),
      "got \(seqs.count) of \(expected) chunks (\(frames) frames); first: \(seqs.prefix(3)), last: \(seqs.suffix(3))"
    )
  }

  /// A skipped sequence number resets the detector and counts one dropped
  /// chunk; pluck IDs keep increasing.
  @Test func skippedChunkResetsDetector() async throws {
    let url = try #require(Bundle.main.url(forResource: "stream-test", withExtension: "wav"))
    let source = FileAudioSource(
      urls: [url], pace: .asFastAsPossible, stepThroughFiles: false, onSystemEvent: { _ in })
    let analysis = AnalysisActor()
    await analysis.setDeliver { _ in }
    source.skipSequenceNumber(after: 40)
    source.start()
    var count = 0
    var pluckBefore: Int?
    for await message in source.messages {
      if case .chunk(let seq, _, _, _) = message, seq == 42 {
        pluckBefore = await analysis.currentPluckID
      }
      await analysis.consume(message)
      count += 1
      if count == 60 { break }
    }
    source.stop()
    #expect(await analysis.currentDroppedChunks == 1)
    let after = try #require(await analysis.currentPluckID)
    #expect(after >= (pluckBefore ?? 0))
  }

  /// One pluck of A2, `phoneLike`, 1.5 s.
  func pluckA2() -> [Float] {
    var p = Pluck.phoneLike(f0: Tuning.standard[1].hz)
    p.duration = 1.5
    p.sampleRate = Self.sampleRate
    return render(p)
  }

  /// A reading delivered after `reset(epoch:)` carries the new epoch.
  @Test func readingAfterResetCarriesNewEpoch() async {
    let analysis = AnalysisActor()
    let epochs = OSAllocatedUnfairLock<[Int]>(initialState: [])
    await analysis.setDeliver { d in epochs.withLock { $0.append(d.epoch) } }
    await analysis.reset(epoch: 3)
    let audio = pluckA2()
    var seq = 0
    var start = 0
    while start < audio.count {
      let end = min(start + Self.chunk, audio.count)
      await analysis.consume(
        .chunk(
          seq: seq, samples: Array(audio[start..<end]), sampleRate: Self.sampleRate, hostTime: 0))
      seq += 1
      start = end
    }
    let seen = epochs.withLock { $0 }
    #expect(!seen.isEmpty)
    #expect(seen.allSatisfy { $0 == 3 })
  }

  /// Resets arriving out of order keep the newest epoch, and readings still
  /// reach the display.
  @Test func outOfOrderResetsKeepNewestEpoch() async {
    let (model, analysis) = await makePipeline()
    let current = model.state.epoch
    await analysis.reset(epoch: current + 2)
    await analysis.reset(epoch: current + 1)
    #expect(await analysis.currentEpoch == current + 2)
    // The model's epoch must match for readings to count: bring it to the
    // same value with two resets of its own (each toggle resets once).
    model.send(.toggleManual)
    await model.waitForEffects()
    model.send(.toggleManual)
    await model.waitForEffects()
    #expect(model.state.epoch == current + 2)
    let shown = await drive(pluckA2(), model: model, analysis: analysis, firstSeq: 1000)
    #expect(
      shown.contains {
        if case .needle(let s, _, _, _) = $0 { return s.name == "A2" }
        return false
      }, "shown \(shown)")
  }

  /// Backgrounding stops the source; foregrounding starts it again.
  @Test func backgroundAndForegroundStopAndRestart() async {
    let source = StubSource()
    let (model, _) = await makePipeline(source: source)
    let startsBefore = source.starts
    model.send(.backgrounded)
    await model.waitForEffects()
    #expect(source.stops >= 1)
    model.send(.foregrounded)
    await model.waitForEffects()
    #expect(source.starts == startsBefore + 1)
  }
}
