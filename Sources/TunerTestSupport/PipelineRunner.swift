import TunerCore

/// The one place where Linux code drives `Detector` and `reduce` together,
/// the way `AnalysisActor` and `TunerModel` do in the app. Used by
/// `tuner-trace`, `ScenarioTests` and the goal suites.
public struct PipelineRunner {
  public private(set) var detector: Detector
  public private(set) var state: TunerState
  /// The epoch the detector's readings are tagged with.
  public private(set) var currentEpoch: Int
  /// The last reading the detector returned.
  public private(set) var lastReading: Reading?

  /// Starts listening in auto mode: sends `appLaunched` and
  /// `permissionGranted`, applying their effects.
  public init(sampleRate: Double) {
    detector = Detector(sampleRate: sampleRate)
    state = .initial
    currentEpoch = 0
    send(.appLaunched)
    send(.permissionGranted)
  }

  /// Runs `reduce` and applies the effects. `resetDetector` resets the
  /// detector and stores the epoch; the other effects need nothing here.
  public mutating func send(_ event: Event) {
    let (next, effects) = reduce(state, event)
    state = next
    for effect in effects {
      if case .resetDetector(let epoch) = effect {
        detector.reset()
        currentEpoch = epoch
      }
    }
  }

  /// Feeds one chunk to the detector, and sends its reading, if any, to
  /// `reduce`. Returns the reading.
  @discardableResult
  public mutating func feed(_ chunk: [Float]) -> Reading? {
    guard let reading = detector.process(chunk: chunk) else { return nil }
    lastReading = reading
    send(.reading(reading, epoch: currentEpoch))
    return reading
  }

  /// Runs `audio` in chunks, sending each event before the first chunk that
  /// starts at or after its offset. Returns the display at the start and
  /// every change of display, in order.
  public mutating func run(
    audio: [Float], events: [TimedEvent] = [], chunk: Int = 1024
  ) -> [Display] {
    var shown = [state.display]
    func record() {
      if state.display != shown.last { shown.append(state.display) }
    }
    let pending = events.sorted { $0.sampleOffset < $1.sampleOffset }
    var next = 0
    var start = 0
    while start < audio.count {
      while next < pending.count && pending[next].sampleOffset <= start {
        send(pending[next].event)
        record()
        next += 1
      }
      let end = min(audio.count, start + chunk)
      feed(Array(audio[start..<end]))
      record()
      start = end
    }
    while next < pending.count {
      send(pending[next].event)
      record()
      next += 1
    }
    return shown
  }
}
