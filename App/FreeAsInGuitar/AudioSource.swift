import Foundation
import TunerCore

/// A message from an audio source to `AnalysisActor`.
nonisolated enum AudioMessage: Sendable {
  /// A block of mono samples. `seq` increases by one per chunk and never
  /// restarts; a gap means chunks were dropped. `hostTime` is used only for
  /// the overlay's chunk interval.
  case chunk(seq: Int, samples: [Float], sampleRate: Double, hostTime: UInt64)
}

/// Where the audio comes from: the microphone, or WAV files in debug builds.
/// The system-event callback is passed to each source's initialiser.
nonisolated protocol AudioSource: Sendable {
  var messages: AsyncStream<AudioMessage> { get }
  func start()
  func stop()
  func requestPermission() async -> Bool
}

/// The microphone, or under `#if DEBUG` with `-audioSource file:<a>,<b>,…`,
/// a `FileAudioSource` playing the named bundled WAVs in real time, one file
/// per `playNextFile()`.
nonisolated func makeAudioSource(
  arguments: [String], onSystemEvent: @escaping @MainActor @Sendable (Event) -> Void
) -> any AudioSource {
  #if DEBUG
    if let index = arguments.firstIndex(of: "-audioSource"), index + 1 < arguments.count {
      let value = arguments[index + 1]
      let prefix = "file:"
      if value.hasPrefix(prefix) {
        let names = value.dropFirst(prefix.count).split(separator: ",").map(String.init)
        let urls = names.compactMap { Bundle.main.url(forResource: $0, withExtension: "wav") }
        if urls.count == names.count, !urls.isEmpty {
          return FileAudioSource(
            urls: urls, pace: .realTime, stepThroughFiles: true, onSystemEvent: onSystemEvent)
        }
        print("makeAudioSource: missing test audio in \(names); using the microphone")
      }
    }
  #endif
  return AudioInput(onSystemEvent: onSystemEvent)
}
