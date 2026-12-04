// swift-tools-version:6.4
import PackageDescription

// Every target treats warnings as errors.
let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
  name: "FreeAsInGuitar",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [
    // The only product the iOS app links.
    .library(name: "TunerCore", targets: ["TunerCore"]),
    // Used by the Xcode integration-test target.
    .library(name: "TunerTestSupport", targets: ["TunerTestSupport"]),
    .executable(name: "tuner-synth", targets: ["tuner-synth"]),
    .executable(name: "tuner-trace", targets: ["tuner-trace"]),
  ],
  targets: [
    .target(
      name: "TunerCore",
      swiftSettings: strict + [
        // Optimise the detector even in Debug builds, so the debug overlay
        // can run on the phone at full speed. Milestone 3 confirms Xcode
        // honours this; the fallback is Alternative 30 in the design doc.
        .unsafeFlags(["-O"], .when(configuration: .debug))
      ]
    ),
    .target(
      name: "TunerTestSupport",
      dependencies: ["TunerCore"],
      swiftSettings: strict
    ),
    .executableTarget(
      name: "tuner-synth",
      dependencies: ["TunerCore", "TunerTestSupport"],
      swiftSettings: strict
    ),
    .executableTarget(
      name: "tuner-trace",
      dependencies: ["TunerCore", "TunerTestSupport"],
      swiftSettings: strict
    ),
    .testTarget(
      name: "TunerCoreTests",
      dependencies: ["TunerCore", "TunerTestSupport"],
      path: "Tests/TunerCoreTests",
      swiftSettings: strict
    ),
  ],
  swiftLanguageModes: [.v6]
)
