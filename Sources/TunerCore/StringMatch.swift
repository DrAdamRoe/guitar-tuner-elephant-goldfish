/// Auto mode's string identification: the string whose target is closest
/// to `hz` in cents, and the offset in cents. `nil` if even the closest
/// string is more than `limit` cents away ("unclear").
public func matchString(
  hz: Double,
  in tuning: [GuitarString] = Tuning.standard,
  limit: Double = TunerConstants.matchLimitCents
) -> (string: GuitarString, cents: Double)? {
  var best: (string: GuitarString, cents: Double)?
  for string in tuning {
    let c = cents(hz, relativeTo: string.hz)
    if best == nil || abs(c) < abs(best!.cents) { best = (string, c) }
  }
  guard let best, abs(best.cents) <= limit else { return nil }
  return best
}
