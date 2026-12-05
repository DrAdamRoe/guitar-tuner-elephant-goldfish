/// Which mode the tuner is in.
public enum Mode: Equatable, Sendable {
  /// Pluck any string; the tuner identifies it. `locked` holds the string
  /// shown for the current pluck.
  case auto(locked: Lock?)
  /// String by string; `index` into `Tuning.standard`.
  case manual(index: Int)
}

/// The string auto mode shows for one pluck.
public struct Lock: Equatable, Sendable {
  public var string: GuitarString
  public var pluckID: Int

  public init(string: GuitarString, pluckID: Int) {
    self.string = string
    self.pluckID = pluckID
  }
}

/// Whether the microphone is in use, and why not.
public enum Listening: Equatable, Sendable {
  case permissionUnknown
  case listening
  case paused
  case permissionDenied
}

/// Everything that can happen to the tuner.
public enum Event: Equatable, Sendable {
  case appLaunched
  /// A reading from the detector, tagged with the epoch it was made in.
  case reading(Reading, epoch: Int)
  /// The broken-string button.
  case toggleManual
  case swipeNext
  case swipePrevious
  case tap(Int)
  case permissionGranted
  case permissionDenied
  case interruptionBegan
  case interruptionEnded(shouldResume: Bool)
  case backgrounded
  case foregrounded
  case engineConfigurationChanged
  case mediaServicesReset
  case audioStartFailed
  case resumeTapped
  case openSettingsTapped
}

/// What the iOS layer must do after an event.
public enum Effect: Equatable, Sendable {
  case startAudio
  case stopAudio
  /// Reset the detector, and tag later readings with this epoch.
  case resetDetector(epoch: Int)
  case requestPermission
  case openSettings
}

/// The whole state the screen is drawn from.
public struct TunerState: Equatable, Sendable {
  public var mode: Mode
  public var listening: Listening
  public var inForeground: Bool
  /// Counts detector resets. Readings from an older epoch are ignored.
  public var epoch: Int
  public var display: Display

  public init(
    mode: Mode, listening: Listening, inForeground: Bool, epoch: Int,
    display: Display
  ) {
    self.mode = mode
    self.listening = listening
    self.inForeground = inForeground
    self.epoch = epoch
    self.display = display
  }

  /// At launch: auto mode, nothing locked, permission not yet known.
  public static let initial = TunerState(
    mode: .auto(locked: nil), listening: .permissionUnknown, inForeground: true,
    epoch: 0, display: .waiting)
}
