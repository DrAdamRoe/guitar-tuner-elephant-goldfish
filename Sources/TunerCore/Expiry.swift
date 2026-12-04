/// Whole days until the build's signing expires, rounded up and never below
/// 0. A build expiring in 6 days and some hours shows 7; one expiring later
/// today shows 1; an expired build shows 0.
///
/// Times are seconds since 1970, because `Date` is a Foundation type.
public func daysRemaining(
  expirationEpochSeconds: Double, nowEpochSeconds: Double
) -> Int {
  let days = (expirationEpochSeconds - nowEpochSeconds) / 86_400
  return max(0, Int(days.rounded(.up)))
}
