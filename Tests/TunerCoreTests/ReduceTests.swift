import Testing

@testable import TunerCore

@Suite struct ReduceTests {
  static let s = Tuning.standard
  static let last = s.count - 1

  static func state(
    _ mode: Mode = .auto(locked: nil), _ listening: Listening = .listening,
    foreground: Bool = true, epoch: Int = 3, display: Display = .waiting
  ) -> TunerState {
    TunerState(
      mode: mode, listening: listening, inForeground: foreground, epoch: epoch, display: display)
  }

  static func reading(
    _ string: Int, cents c: Double = 0, settled: Bool = true, pluck: Int = 1
  ) -> Reading {
    Reading(
      hz: frequency(from: s[string].hz, offsetCents: c), confidence: 0.99,
      phase: settled ? .settled : .rough, pluckID: pluck,
      debug: ReadingDebug(lag: 0, subharmonicK: 1, rmsDBFS: -20))
  }

  static func hz(_ string: Int, _ c: Double) -> Reading {
    reading(string, cents: c)
  }

  // MARK: Launch and permission

  @Test func launchAsksForPermission() {
    let (next, effects) = reduce(.initial, .appLaunched)
    #expect(next == .initial)
    #expect(effects == [.requestPermission])
  }

  @Test func grantedStartsListeningAndWaits() {
    let (next, effects) = reduce(.initial, .permissionGranted)
    #expect(next.listening == .listening)
    #expect(next.display == .waiting)
    #expect(next.epoch == 1)
    #expect(effects == [.startAudio, .resetDetector(epoch: 1)])
  }

  @Test func deniedShowsPermissionScreen() {
    let (next, effects) = reduce(.initial, .permissionDenied)
    #expect(next.listening == .permissionDenied)
    #expect(effects == [])
    let (fromListening, stop) = reduce(Self.state(), .permissionDenied)
    #expect(fromListening.listening == .permissionDenied)
    #expect(stop == [.stopAudio])
  }

  /// No reading arrives during silence, so "waiting" stays.
  @Test func waitingStaysUntilTheFirstReading() {
    let (granted, _) = reduce(.initial, .permissionGranted)
    #expect(granted.display == .waiting)
    let (after, _) = reduce(granted, .reading(Self.reading(1), epoch: granted.epoch))
    #expect(after.display != .waiting)
  }

  @Test func deniedThenSettingsThenBackWithoutGranting() {
    var st = Self.state(.auto(locked: nil), .permissionDenied)
    var effects: [Effect]
    (st, effects) = reduce(st, .openSettingsTapped)
    #expect(effects == [.openSettings])
    (st, _) = reduce(st, .backgrounded)
    (st, effects) = reduce(st, .foregrounded)
    #expect(effects == [.requestPermission])
    (st, effects) = reduce(st, .permissionDenied)
    #expect(st.listening == .permissionDenied)
    #expect(!effects.contains(.startAudio))
  }

  @Test func deniedThenGrantedInSettings() {
    var st = Self.state(.auto(locked: nil), .permissionDenied)
    var effects: [Effect]
    (st, _) = reduce(st, .backgrounded)
    (st, _) = reduce(st, .foregrounded)
    (st, effects) = reduce(st, .permissionGranted)
    #expect(st.listening == .listening)
    #expect(effects.contains(.startAudio))
  }

  @Test func openSettingsOnlyWhenDenied() {
    for listening in [Listening.permissionUnknown, .listening, .paused] {
      #expect(reduce(Self.state(.auto(locked: nil), listening), .openSettingsTapped).1 == [])
    }
  }

  // MARK: Listening table

  @Test func backgroundAndForeground() {
    var st = Self.state()
    var effects: [Effect]
    (st, effects) = reduce(st, .backgrounded)
    #expect(st.listening == .paused && !st.inForeground)
    #expect(effects == [.stopAudio])
    (st, effects) = reduce(st, .foregrounded)
    #expect(st.inForeground)
    #expect(effects == [.requestPermission])
    (st, effects) = reduce(st, .permissionGranted)
    #expect(st.listening == .listening)
    #expect(effects.first == .startAudio)
  }

  @Test func grantedInBackgroundDoesNothing() {
    let st = Self.state(.auto(locked: nil), .paused, foreground: false)
    #expect(reduce(st, .permissionGranted) == (st, []))
  }

  @Test func grantedWhileListeningDoesNothing() {
    let st = Self.state()
    #expect(reduce(st, .permissionGranted) == (st, []))
  }

  @Test func interruptionPausesAndResumes() {
    var st = Self.state(.manual(index: 2))
    var effects: [Effect]
    (st, effects) = reduce(st, .interruptionBegan)
    #expect(st.listening == .paused)
    #expect(effects == [.stopAudio])
    (st, effects) = reduce(st, .interruptionEnded(shouldResume: true))
    #expect(st.listening == .listening)
    #expect(st.mode == .manual(index: 2))
    #expect(st.display == .waiting)
    #expect(effects == [.startAudio, .resetDetector(epoch: 4)])
  }

  @Test func interruptionEndedWithoutResumeStaysPaused() {
    let st = Self.state(.auto(locked: nil), .paused)
    #expect(reduce(st, .interruptionEnded(shouldResume: false)) == (st, []))
    let (resumed, effects) = reduce(st, .resumeTapped)
    #expect(resumed.listening == .listening)
    #expect(effects.contains(.startAudio))
  }

  @Test func interruptionEndedInBackgroundDoesNotStart() {
    let st = Self.state(.auto(locked: nil), .paused, foreground: false)
    #expect(reduce(st, .interruptionEnded(shouldResume: true)) == (st, []))
    #expect(reduce(st, .resumeTapped) == (st, []))
  }

  @Test func audioStartFailedPausesThenResumeWorks() {
    var st = Self.state()
    var effects: [Effect]
    (st, effects) = reduce(st, .audioStartFailed)
    #expect(st.listening == .paused)
    #expect(effects == [])
    (st, effects) = reduce(st, .resumeTapped)
    #expect(st.listening == .listening)
    #expect(effects.contains(.startAudio))
  }

  @Test func engineRestartOnlyWhileListening() {
    for event in [Event.engineConfigurationChanged, .mediaServicesReset] {
      let (next, effects) = reduce(Self.state(), event)
      #expect(effects == [.stopAudio, .startAudio, .resetDetector(epoch: 4)])
      #expect(next.display == .waiting)
      let paused = Self.state(.auto(locked: nil), .paused)
      #expect(reduce(paused, event) == (paused, []))
    }
  }

  /// Every listening event that must change nothing outside its states.
  @Test func listeningEventsIgnoredOutsideTheirStates() {
    let cases: [(Event, [Listening])] = [
      (.interruptionBegan, [.permissionUnknown, .paused, .permissionDenied]),
      (
        .interruptionEnded(shouldResume: true), [.permissionUnknown, .listening, .permissionDenied]
      ),
      (.resumeTapped, [.permissionUnknown, .listening, .permissionDenied]),
      (.audioStartFailed, [.permissionUnknown, .paused, .permissionDenied]),
      (.engineConfigurationChanged, [.permissionUnknown, .paused, .permissionDenied]),
      (.mediaServicesReset, [.permissionUnknown, .paused, .permissionDenied]),
      (.openSettingsTapped, [.permissionUnknown, .listening, .paused]),
      (.reading(Self.reading(1), epoch: 3), [.permissionUnknown, .paused, .permissionDenied]),
    ]
    for (event, states) in cases {
      for listening in states {
        let st = Self.state(.auto(locked: nil), listening)
        #expect(reduce(st, event) == (st, []), "\(event) in \(listening)")
      }
    }
  }

  // MARK: Epochs

  @Test func everyResetRaisesTheEpochAndClearsTheLock() {
    let lock = Lock(string: Self.s[1], pluckID: 5)
    let (next, effects) = reduce(Self.state(.auto(locked: lock)), .engineConfigurationChanged)
    #expect(next.epoch == 4)
    #expect(next.mode == .auto(locked: nil))
    #expect(effects.last == .resetDetector(epoch: 4))
  }

  @Test(arguments: [Mode.auto(locked: nil), .manual(index: 1)])
  func staleReadingsAreIgnored(mode: Mode) {
    let st = Self.state(mode, epoch: 3)
    #expect(reduce(st, .reading(Self.reading(1), epoch: 2)) == (st, []))
    #expect(reduce(st, .reading(Self.reading(1), epoch: 3)).0 != st)
  }

  // MARK: Auto mode locking

  @Test func roughReadingsShowSettlingAndNeverLock() {
    let (next, _) = reduce(Self.state(), .reading(Self.reading(1, settled: false), epoch: 3))
    #expect(next.display == .settling)
    #expect(next.mode == .auto(locked: nil))
  }

  @Test func firstSettledMatchLocks() {
    let (next, _) = reduce(Self.state(), .reading(Self.reading(1, cents: 4), epoch: 3))
    #expect(next.mode == .auto(locked: Lock(string: Self.s[1], pluckID: 1)))
    guard case .needle(let string, let c, false, true) = next.display else {
      Issue.record("\(next.display)")
      return
    }
    #expect(string == Self.s[1])
    #expect(abs(c - 4) < 1e-9)
  }

  @Test func noMatchShowsUnclearThenNextSettledIsMatched() {
    var st = Self.state()
    (st, _) = reduce(st, .reading(Self.hz(0, 250), epoch: 3))
    #expect(st.display == .unclear)
    #expect(st.mode == .auto(locked: nil))
    (st, _) = reduce(st, .reading(Self.hz(1, 0), epoch: 3))
    #expect(st.mode == .auto(locked: Lock(string: Self.s[1], pluckID: 1)))
  }

  /// The locked pluck is classified against its string, even where another
  /// string would be nearer.
  @Test func lockHoldsForTheSamePluck() {
    let lock = Lock(string: Self.s[3], pluckID: 1)
    let (next, _) = reduce(
      Self.state(.auto(locked: lock)), .reading(Self.hz(3, -150), epoch: 3))
    #expect(next.mode == .auto(locked: lock))
    #expect(next.display == .tuneUp(Self.s[3]))
  }

  @Test func lockReleasedPastTheMatchLimit() {
    let lock = Lock(string: Self.s[3], pluckID: 1)
    let (next, _) = reduce(
      Self.state(.auto(locked: lock)),
      .reading(Self.hz(3, -TunerConstants.matchLimitCents - 10), epoch: 3))
    // Handled as unlocked: G −200 is D +300... matched to nothing.
    #expect(next.mode != .auto(locked: lock))
  }

  @Test func newPluckReleasesTheLock() {
    let lock = Lock(string: Self.s[0], pluckID: 1)
    var st = Self.state(.auto(locked: lock))
    (st, _) = reduce(st, .reading(Self.reading(1, settled: false, pluck: 2), epoch: 3))
    #expect(st.mode == .auto(locked: nil))
    #expect(st.display == .settling)
    (st, _) = reduce(st, .reading(Self.reading(1, pluck: 2), epoch: 3))
    #expect(st.mode == .auto(locked: Lock(string: Self.s[1], pluckID: 2)))
  }

  @Test func noSignalReleasesTheLock() {
    let lock = Lock(string: Self.s[0], pluckID: 1)
    let (next, _) = reduce(
      Self.state(.auto(locked: lock)), .reading(.noSignal(pluckID: 1), epoch: 3))
    #expect(next.mode == .auto(locked: nil))
    #expect(next.display == .noSignal)
  }

  // MARK: Modes and navigation

  @Test func toggleEntersManualOnLowEAndBack() {
    var st = Self.state(.auto(locked: Lock(string: Self.s[2], pluckID: 1)))
    var effects: [Effect]
    (st, effects) = reduce(st, .toggleManual)
    #expect(st.mode == .manual(index: 0))
    #expect(st.display == .waiting)
    #expect(effects == [.resetDetector(epoch: 4)])
    (st, effects) = reduce(st, .toggleManual)
    #expect(st.mode == .auto(locked: nil))
    #expect(effects == [.resetDetector(epoch: 5)])
  }

  @Test func swipesAtBothEnds() {
    var st = Self.state(.manual(index: 0))
    var effects: [Effect]
    (st, effects) = reduce(st, .swipePrevious)
    #expect(st.mode == .manual(index: 0))
    #expect(effects == [])
    (st, _) = reduce(st, .swipeNext)
    #expect(st.mode == .manual(index: 1))
    (st, _) = reduce(st, .swipePrevious)
    #expect(st.mode == .manual(index: 0))
  }

  @Test func swipeNextOnHighEReturnsToAuto() {
    let (next, effects) = reduce(Self.state(.manual(index: Self.last)), .swipeNext)
    #expect(next.mode == .auto(locked: nil))
    #expect(next.display == .waiting)
    #expect(effects == [.resetDetector(epoch: 4)])
  }

  @Test func tapsChangeTheString() {
    let (next, effects) = reduce(Self.state(.manual(index: 0)), .tap(3))
    #expect(next.mode == .manual(index: 3))
    #expect(effects == [.resetDetector(epoch: 4)])
  }

  @Test(arguments: [2, -1, 6]) func tapOnCurrentOrOutOfRangeDoesNothing(index: Int) {
    let st = Self.state(.manual(index: 2), display: .noSignal)
    #expect(reduce(st, .tap(index)) == (st, []))
  }

  @Test(arguments: [Event.swipeNext, .swipePrevious, .tap(3)])
  func navigationIgnoredInAutoMode(event: Event) {
    let st = Self.state(.auto(locked: nil), display: .noSignal)
    #expect(reduce(st, event) == (st, []))
  }

  /// Mode events act in every listening state; their reset is harmless.
  @Test(arguments: [Listening.paused, .permissionDenied, .permissionUnknown])
  func modeEventsActWhileNotListening(listening: Listening) {
    let (next, _) = reduce(Self.state(.auto(locked: nil), listening), .toggleManual)
    #expect(next.mode == .manual(index: 0))
    #expect(next.listening == listening)
  }

  // MARK: Manual mode readings

  @Test func manualClassifiesRoughAndSettledAgainstTheChosenString() {
    let st = Self.state(.manual(index: 3))
    let rough = reduce(st, .reading(Self.reading(3, cents: -10, settled: false), epoch: 3)).0
    guard case .needle(_, _, false, false) = rough.display else {
      Issue.record("\(rough.display)")
      return
    }
    #expect(
      reduce(st, .reading(Self.hz(3, -400), epoch: 3)).0.display == .farBelow(expected: Self.s[3]))
    #expect(
      reduce(st, .reading(Self.hz(5, 0), epoch: 3)).0.display == .notThisString(expected: Self.s[3])
    )
    #expect(reduce(st, .reading(.noSignal(pluckID: 1), epoch: 3)).0.display == .noSignal)
  }
}
