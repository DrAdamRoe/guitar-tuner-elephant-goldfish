import Observation
import TunerCore
import UIKit

/// The only bridge between the UI and the core state: runs `reduce` and
/// carries out its effects.
@MainActor @Observable final class TunerModel {
  private(set) var state: TunerState = .initial
  /// The last pitched reading's frequency, for the minimal screen.
  private(set) var lastHz: Double?
  /// Readable so the debug button can reach a `FileAudioSource`.
  let source: any AudioSource
  @ObservationIgnored private let analysis: AnalysisActor
  @ObservationIgnored private var pendingEffects: [Task<Void, Never>] = []
  @ObservationIgnored private var analysisTask: Task<Void, Never>?

  #if DEBUG
    /// The last delivered reading, for the overlay.
    private(set) var lastDelivered: AnalysisActor.Delivered?
    /// The detector's difference method, switched from the overlay.
    private(set) var differenceMethod: DifferenceMethod = .fft

    /// Switches between the FFT and direct difference functions, to compare
    /// their speed during the speed check.
    func toggleDifferenceMethod() {
      differenceMethod = differenceMethod == .fft ? .direct : .fft
      let analysis = self.analysis
      let method = differenceMethod
      pendingEffects.append(Task { await analysis.setDifferenceMethod(method) })
    }
  #endif

  init(source: any AudioSource, analysis: AnalysisActor) {
    self.source = source
    self.analysis = analysis
  }

  /// Starts consuming the source's chunks.
  func start() {
    guard analysisTask == nil else { return }
    let analysis = self.analysis
    let messages = source.messages
    // The model lives as long as the app, so the strong capture is fine.
    analysisTask = Task {
      await analysis.run(messages: messages) { delivered in
        self.receive(delivered)
      }
    }
  }

  func send(_ event: Event) {
    let (next, effects) = reduce(state, event)
    state = next
    UIApplication.shared.isIdleTimerDisabled = state.listening == .listening
    for effect in effects {
      perform(effect)
    }
  }

  /// Awaits and clears the tasks started by effects. Tests call it after
  /// each `send`, so resets happen at a known point between chunks.
  func waitForEffects() async {
    while !pendingEffects.isEmpty {
      let tasks = pendingEffects
      pendingEffects = []
      for task in tasks { await task.value }
    }
  }

  func receive(_ delivered: AnalysisActor.Delivered) {
    #if DEBUG
      lastDelivered = delivered
    #endif
    if let hz = delivered.reading.hz { lastHz = hz }
    send(.reading(delivered.reading, epoch: delivered.epoch))
  }

  /// The audio captured for the debug exporter.
  func captureSnapshot() async -> ([Float], Double) {
    await analysis.captureSnapshot()
  }

  private func perform(_ effect: Effect) {
    switch effect {
    case .startAudio:
      source.start()
    case .stopAudio:
      source.stop()
    case .resetDetector(let epoch):
      let analysis = self.analysis
      pendingEffects.append(Task { await analysis.reset(epoch: epoch) })
    case .requestPermission:
      let source = self.source
      pendingEffects.append(
        Task { [weak self] in
          let granted = await source.requestPermission()
          self?.send(granted ? .permissionGranted : .permissionDenied)
        })
    case .openSettings:
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
    }
  }
}
