/// The tuner's state machine: a pure function from a state and an event to
/// the next state and the effects the iOS layer must carry out. See the
/// design doc, Technical Plan → reduce.
public func reduce(_ state: TunerState, _ event: Event) -> (TunerState, [Effect]) {
  var s = state
  var effects: [Effect] = []

  /// Every detector reset adds one to the epoch, clears the auto-mode lock
  /// and shows "waiting".
  func resetDetector() {
    s.epoch += 1
    if case .auto = s.mode { s.mode = .auto(locked: nil) }
    s.display = .waiting
    effects.append(.resetDetector(epoch: s.epoch))
  }

  func resume() {
    s.listening = .listening
    effects.append(.startAudio)
    resetDetector()
  }

  let lastIndex = Tuning.standard.count - 1

  switch event {
  // MARK: Listening and permission

  case .appLaunched:
    effects.append(.requestPermission)

  case .foregrounded:
    s.inForeground = true
    effects.append(.requestPermission)

  case .permissionGranted:
    if s.inForeground && s.listening != .listening { resume() }

  case .permissionDenied:
    if s.listening == .listening { effects.append(.stopAudio) }
    s.listening = .permissionDenied

  case .backgrounded:
    s.inForeground = false
    if s.listening == .listening {
      s.listening = .paused
      effects.append(.stopAudio)
    }

  case .interruptionBegan:
    if s.listening == .listening {
      s.listening = .paused
      effects.append(.stopAudio)
    }

  case .interruptionEnded(shouldResume: true), .resumeTapped:
    if s.listening == .paused && s.inForeground { resume() }

  case .interruptionEnded(shouldResume: false):
    break

  case .audioStartFailed:
    if s.listening == .listening { s.listening = .paused }

  case .engineConfigurationChanged, .mediaServicesReset:
    if s.listening == .listening {
      effects.append(.stopAudio)
      effects.append(.startAudio)
      resetDetector()
    }

  case .openSettingsTapped:
    if s.listening == .permissionDenied { effects.append(.openSettings) }

  // MARK: Mode and string changes (act in every listening state)

  case .toggleManual:
    switch s.mode {
    case .auto: s.mode = .manual(index: 0)
    case .manual: s.mode = .auto(locked: nil)
    }
    resetDetector()

  case .swipeNext:
    guard case .manual(let i) = s.mode else { break }
    s.mode = i >= lastIndex ? .auto(locked: nil) : .manual(index: i + 1)
    resetDetector()

  case .swipePrevious:
    guard case .manual(let i) = s.mode, i > 0 else { break }
    s.mode = .manual(index: i - 1)
    resetDetector()

  case .tap(let i):
    guard case .manual(let current) = s.mode, i != current, (0...lastIndex).contains(i)
    else { break }
    s.mode = .manual(index: i)
    resetDetector()

  // MARK: Readings

  case .reading(let reading, let epoch):
    guard s.listening == .listening, epoch == s.epoch else { break }
    switch s.mode {
    case .manual(let index):
      s.display = displayManual(reading, target: Tuning.standard[index])
    case .auto(let lock):
      let (newLock, display) = displayAuto(reading, lock: lock)
      s.mode = .auto(locked: newLock)
      s.display = display
    }
  }
  return (s, effects)
}

/// Manual mode: every reading, rough or settled, against the chosen string.
private func displayManual(_ reading: Reading, target: GuitarString) -> Display {
  guard let hz = reading.hz else { return .noSignal }
  return classify(hz: hz, target: target, settled: reading.phase == .settled)
}

/// Auto mode's locking rule.
private func displayAuto(_ reading: Reading, lock: Lock?) -> (Lock?, Display) {
  // 4. No signal releases the lock.
  guard let hz = reading.hz else { return (nil, .noSignal) }
  let settled = reading.phase == .settled

  // 2. The locked pluck is classified against its string, until it leaves
  // the match limit.
  if let lock, lock.pluckID == reading.pluckID,
    abs(cents(hz, relativeTo: lock.string.hz)) <= TunerConstants.matchLimitCents
  {
    return (lock, classify(hz: hz, target: lock.string, settled: settled))
  }

  // 1 and 3. Nothing locked (or the lock was just released): rough
  // readings never decide the string.
  guard settled else { return (nil, .settling) }
  guard let match = matchString(hz: hz) else { return (nil, .unclear) }
  return (
    Lock(string: match.string, pluckID: reading.pluckID),
    classify(hz: hz, target: match.string, settled: true)
  )
}
