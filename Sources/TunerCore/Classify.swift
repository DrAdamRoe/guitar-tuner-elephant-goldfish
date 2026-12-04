/// What the readout shows.
public enum Display: Equatable, Sendable {
  /// Within `needleZoneCents` of the target. `inTune` only for settled
  /// readings within `inTuneCents`. A rough reading (manual mode) is drawn
  /// greyed.
  case needle(string: GuitarString, cents: Double, inTune: Bool, settled: Bool)
  /// Flat, beyond the needle zone, within the match limit.
  case tuneUp(GuitarString)
  /// Sharp, beyond the needle zone, within the match limit.
  case tuneDown(GuitarString)
  /// Manual mode: flat, beyond the match limit, within the far limit.
  case farBelow(expected: GuitarString)
  /// Manual mode: sharp, beyond the match limit, within the far limit.
  case farAbove(expected: GuitarString)
  /// Manual mode: beyond the far limit.
  case notThisString(expected: GuitarString)
  /// Auto mode: a settled pitch that matches no string.
  case unclear
  /// Auto mode: a pluck was heard and no string is shown until its first
  /// settled reading ("listening…").
  case settling
  /// Nothing heard since the last mode change or resume ("play a string").
  case waiting
  /// A note was heard and has faded.
  case noSignal
}

/// The display for a pitch against a target string, shared by both modes.
public func classify(hz: Double, target: GuitarString, settled: Bool) -> Display {
  typealias C = TunerConstants
  let c = cents(hz, relativeTo: target.hz)
  let distance = abs(c)
  if distance <= C.needleZoneCents {
    return .needle(
      string: target, cents: c, inTune: settled && distance <= C.inTuneCents,
      settled: settled)
  }
  if distance <= C.matchLimitCents {
    return c < 0 ? .tuneUp(target) : .tuneDown(target)
  }
  if distance <= C.manualFarLimitCents {
    return c < 0 ? .farBelow(expected: target) : .farAbove(expected: target)
  }
  return .notThisString(expected: target)
}
