#if DEBUG
  import AVFoundation
  import Darwin
  import TunerCore
  import os

  /// Plays WAV files through the real pipeline in place of the microphone:
  /// for the stream test and the UI tests.
  nonisolated final class FileAudioSource: AudioSource {
    enum Pace: Sendable {
      /// One chunk per chunk duration, like the microphone.
      case realTime
      /// No waiting; the stream buffers everything so nothing is lost.
      case asFastAsPossible
    }

    private struct State {
      /// Index of the file being played or to play next.
      var fileIndex = 0
      /// Sample position within that file.
      var position = 0
      var nextSeq = 0
      var skipAfter: Int?
      var task: Task<Void, Never>?
      /// With `stepThroughFiles`, how many more files may start.
      var filesAllowed = 1
      var isRunning = false
    }

    static let chunkSize = 1024

    let messages: AsyncStream<AudioMessage>
    /// Yields once when the last file has been played; `messages` ends then
    /// too.
    let finished: AsyncStream<Void>
    private let continuation: AsyncStream<AudioMessage>.Continuation
    private let finishedContinuation: AsyncStream<Void>.Continuation
    private let urls: [URL]
    private let pace: Pace
    private let stepThroughFiles: Bool
    private let state = OSAllocatedUnfairLock(initialState: State())
    // Kept for symmetry with `AudioInput`; files raise no system events.
    private let onSystemEvent: @MainActor @Sendable (Event) -> Void

    init(
      urls: [URL], pace: Pace, stepThroughFiles: Bool,
      onSystemEvent: @escaping @MainActor @Sendable (Event) -> Void
    ) {
      self.urls = urls
      self.pace = pace
      self.stepThroughFiles = stepThroughFiles
      self.onSystemEvent = onSystemEvent
      (messages, continuation) = AsyncStream.makeStream(
        of: AudioMessage.self,
        bufferingPolicy: pace == .realTime
          ? .bufferingNewest(TunerConstants.analysisQueueDepth) : .unbounded)
      (finished, finishedContinuation) = AsyncStream.makeStream(of: Void.self)
    }

    func requestPermission() async -> Bool { true }

    /// Starts, or continues from the current file and position.
    func start() {
      let shouldLaunch = state.withLock { s -> Bool in
        if s.isRunning { return false }
        s.isRunning = true
        return true
      }
      guard shouldLaunch else { return }
      let task = Task.detached { [self] in await self.play() }
      state.withLock { $0.task = task }
    }

    func stop() {
      let task = state.withLock { s -> Task<Void, Never>? in
        s.isRunning = false
        defer { s.task = nil }
        return s.task
      }
      task?.cancel()
    }

    /// UI-test mode: lets the next file start.
    func playNextFile() {
      state.withLock { $0.filesAllowed += 1 }
    }

    /// For tests: the chunk after the one numbered `n` is numbered `n + 2`.
    func skipSequenceNumber(after n: Int) {
      state.withLock { $0.skipAfter = n }
    }

    private func play() async {
      while !Task.isCancelled {
        let (index, allowed) = state.withLock { ($0.fileIndex, $0.filesAllowed) }
        if index >= urls.count {
          // Ending the stream lets a consumer's `for await` finish, so a
          // test never waits for chunks that will not come.
          continuation.finish()
          finishedContinuation.yield()
          finishedContinuation.finish()
          state.withLock { $0.isRunning = false }
          return
        }
        if stepThroughFiles && index >= allowed {
          // Wait for `playNextFile()`.
          try? await Task.sleep(for: .milliseconds(20))
          continue
        }
        guard let loaded = Self.load(urls[index]) else {
          state.withLock {
            $0.fileIndex += 1
            $0.position = 0
          }
          continue
        }
        let (samples, sampleRate) = loaded
        let chunkSeconds = Double(Self.chunkSize) / sampleRate
        while !Task.isCancelled {
          let start = state.withLock { $0.position }
          if start >= samples.count { break }
          let end = min(start + Self.chunkSize, samples.count)
          let seq = state.withLock { s -> Int in
            let n = s.nextSeq
            s.nextSeq += (s.skipAfter == n) ? 2 : 1
            if s.skipAfter == n { s.skipAfter = nil }
            s.position = end
            return n
          }
          continuation.yield(
            .chunk(
              seq: seq, samples: Array(samples[start..<end]), sampleRate: sampleRate,
              hostTime: mach_absolute_time()))
          if pace == .realTime {
            try? await Task.sleep(for: .seconds(chunkSeconds))
          } else {
            await Task.yield()
          }
        }
        if Task.isCancelled { return }
        state.withLock {
          $0.fileIndex += 1
          $0.position = 0
        }
      }
    }

    /// Reads a file as mono float32 (channel 0). Reads in a loop until the
    /// file's end: one `read(into:)` of the whole length came back short in
    /// the Simulator (95232 of 96000 frames, a multiple of 1024).
    private static func load(_ url: URL) -> ([Float], Double)? {
      do {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat  // deinterleaved float32
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8192) else {
          return nil
        }
        var samples: [Float] = []
        samples.reserveCapacity(Int(file.length))
        while file.framePosition < file.length {
          try file.read(into: buffer)
          if buffer.frameLength == 0 { break }
          guard let channel = buffer.floatChannelData?[0] else { return nil }
          samples.append(
            contentsOf: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        }
        if samples.count != Int(file.length) {
          print(
            "FileAudioSource: read \(samples.count) of \(file.length) frames of "
              + url.lastPathComponent)
        }
        return (samples, format.sampleRate)
      } catch {
        print("FileAudioSource: cannot read \(url.lastPathComponent): \(error)")
        return nil
      }
    }
  }
#endif
