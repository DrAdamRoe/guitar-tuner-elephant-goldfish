import Foundation
import Testing

extension Tag {
  /// Slow tests: the goal suites and scenarios. For Xcode's test navigator;
  /// the command line uses `.fullTier` instead.
  @Tag static var slow: Self
  /// Timing tests.
  @Tag static var performance: Self
}

extension Trait where Self == ConditionTrait {
  /// Runs only in the full tier. `scripts/test.sh --full` sets
  /// `TUNER_FULL=1`; without it these tests are skipped. Every `.slow` or
  /// `.performance` test or suite carries this trait.
  static var fullTier: Self {
    .enabled(
      if: ProcessInfo.processInfo.environment["TUNER_FULL"] == "1",
      "full tier only: run scripts/test.sh --full")
  }
}
