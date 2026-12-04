# Goldfish Annotated Review Report (Stage 9)

**Status: resolved (2026-12-04).** All PROPOSE FIX items (R1, R2, R4–R38) are applied to `docs/designs/freeasinguitar.md`. Author decisions:

*   **R3 → (b):** `TunerCore` is optimised in Debug builds with `unsafeFlags(["-O"], .when(configuration: .debug))`. The developer tools stay under `#if DEBUG`. Option (a) is recorded as Alternative 30, the fallback if Xcode refuses the flag. Milestone 3 checks it on the phone.
*   **R8 → (b):** slow tests carry a `.fullTier` trait, enabled when `TUNER_FULL=1`. `scripts/test.sh --full` sets it. Option (a) is recorded as Alternative 31.
*   The author's reason for both: "scales better and is cleaner".

R39 is recorded as an accepted trade-off. R40 is declined. R41 is a device-checklist line, not a design change.

New file entries are numbered 62–74: the per-script entries (62–68), `project.pbxproj`, the deleted template files, `mac-check.log`, `debug-captures/` and `RingBufferTests.swift`.

**Target:** `docs/designs/freeasinguitar.md`. The main scope is the DetailedRange, lines 1416–2560. Some fixes also touch the Technical Plan where the plan and the spec must agree.

**Findings from:**

*   `implementation_readiness_report.md` (Stage 9, round 1);
*   the Stage 8 re-audit items NM1, NM2 and NN1–NN8;
*   the deferred Stage 5 items IC-4, ZO-4, ZO-5, ZO-6 and ZO-8.

The Stage 7 version of this file is in git history, at commit 2850bf2.

**Summary:**

| Category | Count | Items |
|---|---|---|
| PROPOSE FIX | 36 | R1, R2, R4–R7, R9–R38 |
| PROPOSE FIX, **author choice needed** | 2 | R3, R8 |
| CONTEST (partly) | 1 | R39 (ZO-5) |
| DECLINE | 2 | R40 (IC-4), R41 (CD-N13, verify instead) |

Similar findings are merged; each item lists its sources.

## Author choices needed

**R3: how the detector stays fast enough while the developer tools are in the build (S9-B1).**

The problem has three parts:

*   The overlay, the Capture button and the file audio source exist only in Debug builds.
*   Xcode compiles everything in a Debug build without optimisation, which makes the detector 10–50× slower. It would fall behind on the phone and in the Simulator UI tests.
*   The plan also says tagged installs are Release builds, which have no overlay.

The two options:

*   **(a) Developer tools in every build.** The tools are switched on by a custom flag (`DEVTOOLS`) instead of Debug, and the flag is set in both configurations. Installs on the phone and the UI tests use Release, so everything runs optimised.
    *   **Cost:** one extra Xcode setting, and the Run scheme switched to Release.
    *   **Failure mode:** Release builds are harder to step through in the debugger; the overlay remains available.
*   **(b) Optimise only the core in Debug.** `Package.swift` compiles `TunerCore` with `-O` even in Debug, using `unsafeFlags`. Xcode allows this for a local package, and milestone 3 checks it. Everything else stays a normal Debug build.
    *   **Cost:** one flag, so the app layer stays easy to debug.
    *   **Failure mode:** if Xcode rejects the flag for this package, we fall back to (a).

**R8: how the slow tests are kept out of the fast tier (S9-M13).**

Swift 6.4.2 can't select tests by tag from the command line; it can only filter by name. The two options:

*   **(a) A separate test target, `TunerCoreSlowTests`.** The fast tier runs `swift test --skip TunerCoreSlowTests`, and `--full` runs everything.
    *   It is clear where each test lives.
    *   Moving a test between tiers means moving its file.
*   **(b) A switch in the environment.** Slow tests carry `.enabled(if: TUNER_FULL == "1")`, which `test.sh --full` sets. The tags stay for Xcode.
    *   One target.
    *   A slow test that forgets the trait silently runs in the fast tier.

---

## Proposed fixes

Severity is shown after each item. Each fix states what changes; the applied edit follows it exactly.

### Build and test configuration

**R1. Xcode project layout (S9-B3, Blocker).**
*   Replace step 41.1 with:
    1.  Save the project into the repository root, with "Create Git repository" unchecked.
    2.  In Finder, rename the generated `FreeAsInGuitar/` folder to `App/` before the first commit.
    3.  Reopen `App/FreeAsInGuitar.xcodeproj`.
*   List the resulting paths: `App/FreeAsInGuitar.xcodeproj`, `App/FreeAsInGuitar/`, `App/FreeAsInGuitarTests/` and `App/FreeAsInGuitarUITests/`.
*   Use today's dialog names: Testing System "Swift Testing with XCTest UI Tests", and Storage "None" (S9-M17).

**R2. Deterministic Mac pipeline tests (S9-B2, Blocker; also ZO-4 and Stage 6 #8).**
*   `AnalysisActor` gets `consume(_ message: AudioMessage) async`. This is the body of its loop: the `run` loop calls it, and tests call it directly.
*   `PipelineTests` render each scenario **in memory** with `TunerTestSupport`, with no WAVs. They call `consume` one chunk at a time with `await`. Between chunks, at the scripted sample offsets, they call `TunerModel.send` for UI events. The result is exact and repeatable.
*   A separate test checks the stream: `FileAudioSource` with `.unbounded` buffering keeps the order under a slow consumer. Another checks that a skipped `seq` resets the detector.
*   `FileAudioSource` uses `.unbounded` buffering in `.asFastAsPossible` mode. At real-time pace it uses the normal 16-chunk buffer.
*   WAVs are committed only for the UI tests (R12). `scenarios.json` and the drift check are dropped. The test-audio folder is excluded from Release builds with `EXCLUDED_SOURCE_FILE_NAMES` (ZO-4).

**R3. Developer tools in a fast build (S9-B1, Blocker).** Author choice; see above. Line 2531 and the device checklist change to match.

**R4. Hosted unit tests don't start the real app (S9-M7).** In `FreeAsInGuitarApp`, when `XCTestConfigurationFilePath` is set, show an empty view and skip all wiring and `appLaunched`.

**R5. Swift 6 settings in the app (S9-M2).**
*   Step 41.8 changes to: set `SWIFT_VERSION = 6` and `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` on all three targets, explicitly.
*   Mark `AudioMessage`, `AudioSource`, `FileAudioSource`, `AudioInput` and `makeAudioSource` `nonisolated`.
*   `onSystemEvent` is a `@MainActor @Sendable (Event) -> Void`. It is passed to the source's initialiser by the composition root, not set afterwards.

**R6. Sendable and Equatable in the core (S9-M1).** Every public value type in TunerCore declares `Equatable, Sendable`: Phase, ReadingDebug, Mode, Lock, Listening, Event, Effect, TunerState and Display.

**R7. Warnings as errors (S9-M20).** `Package.swift` adds `swiftSettings: [.treatAllWarnings(as: .error)]` to every target.

**R8. Fast and full tiers (S9-M13).** Author choice; see above. Item 39, `test.sh` and the hook are updated to match.

**R9. Pre-commit hook (ZO-8).**
*   `pre-commit` runs only the import check and the fast tier.
*   A new `pre-push` hook runs `test.sh --full` when anything under `Sources/TunerCore/` or `Sources/TunerTestSupport/` changed since the remote branch. This is a directory trigger, not a list of file names.
*   The Technical Plan's test-strategy table is updated to match.

**R10. Milestones mapped to files (S9-M19).**
*   Add a column to the build-order table listing the file entries in each milestone.
*   Milestone 3's view is the full `TunerView` with only the needle states wired.
*   The goal suites are committed in milestone 1 with `.disabled("until the detector exists")`, and enabled in milestone 2.

**R11. Exact file list (S9-M18).**
*   Item 40 is split into one entry per script, each marked executable: `test.sh`, `check-core-imports.sh`, `pre-commit`, `pre-push`, `install-hooks.sh`, `make-test-audio.sh`, `tag-device-build.sh` and `mac-check.sh`.
*   Test files get their full `Tests/TunerCoreTests/...` paths.
*   Item 42 becomes Modify, because Xcode generates the file.
*   Add entries:
    *   `project.pbxproj` (Create, by Xcode);
    *   the deleted `ContentView.swift` and the placeholder tests (Delete);
    *   `mac-check.log` (Create, generated);
    *   `debug-captures/` (see R31).

    To keep the existing numbers stable, new entries are numbered 62 onwards.

### Core and detector

**R12. UI tests: identifiers, texts and timing (S9-M16).**
*   Add one table: display state → visible text → accessibility label → identifier. The identifiers are `readout`, `string-0`…`string-5`, `guidedButton` and `resumeButton`.
*   UI tests query labels and identifiers, not values.
*   Each UI test names its WAVs. In UI-test mode the file source plays the first file, then waits; a debug-only, invisible `debugNextAudio` button starts the next file. This lets CUJ 3 tap the broken-string button and G between clips.
*   The broken-string button's label and active style are added to items 48 and 50.

**R13. Stale readings, using an epoch (S9-M3; also Stage 8 NN2).**
*   `TunerState` gets an `epoch`. Every `reduce` result that contains `resetDetector` increments it, clears the auto-mode lock, and returns `resetDetector(epoch)`.
*   `AnalysisActor.reset(epoch:)` tags every later reading with that epoch.
*   `reduce` ignores readings from an older epoch.
*   This is pure and tested on Linux. `send` stays synchronous and starts one `Task` per reset.

**R14. "Waiting" against "no signal" (S9-M11).** The detector returns nothing (`nil`) until it has made a pitched reading since `init` or `reset()`. So silence after a launch, a mode change or a resume stays on "play a string". Add `DetectorTests` and `ReduceTests` rows for this.

**R15. Detector details (S9-M10; also NN6).**
*   `analyze` returns `(rmsDBFS, frame?)`. Loudness is measured over the latest hop for every frame, with or without a pitch.
*   `onsetClock` starts at "long ago", so a note already ringing at `reset()` counts as settled.
*   The ring buffer capacity is window plus `maxLag`, and `process` returns `nil` until it is full.
*   `reset()` clears the ring buffer, the hop counter, the loudness history, the settle window, the last reading and the hold; it keeps `pluckID`.
*   `minLag = floor(sr / maxHz)` and `maxLag = ceil(sr / minHz)`. The ±2-sample search and `lag + 1` are clamped to `maxLag`.
*   Add `public private(set) var pluckID`.
*   Change the pseudocode names to the declared ones (ST-N6).

**R16. Performance (S9-M12).** The difference function's inner loop uses `withUnsafeBufferPointer` with `SIMD8<Float>` accumulators. Unsafe buffer pointers are allowed in TunerCore inside this one function. The performance test is the guard.

**R17. Math wrappers (S9-M5; CD-N1).**
*   Rename the wrappers to `log2d`, `exp2d` and `log10d`. They call `Glibc.` or `Darwin.` by full name.
*   Rename `hz(_:offsetCents:)` to `frequency(from:offsetCents:)`.

**R18. Subharmonic margin (Stage 8 NM1, Major).**
*   Step 4 states that the check can only fire while the dip at L is above `octaveCheckMargin`. So the margin must stay well below `yinThreshold`. Starting values: 0.05 and 0.15.
*   `ConstantsTests` asserts `octaveCheckMargin < yinThreshold / 2`.
*   G4 adds a case with a 4th harmonic 30 dB above the rest. If it fails in milestone 2, the margin becomes relative: the dip at k·L must be below 0.5 × the dip at L. That change would be recorded here.

**R19. Signal generator (S9-M14).**
*   `Pluck` gets:
    *   `pitchRamp: [RampPoint(t, cents)]`, piecewise linear;
    *   `transient: (ms, dB)`, a noise burst at onset;
    *   `harmonics: [Double?]`, with 8 harmonics by default, `nil` meaning absent, and phases from the seed;
    *   `background: [BackgroundString]`, a struct.
*   A separate `pegNoise(duration, levelDB)` generator.
*   The glide decays exponentially from the offset to 0. `decaySeconds` is an amplitude time constant.
*   A table gives the harmonic levels for each G4 case.
*   All of these types are `Codable` and contain no tuples or infinities (S9-M15).

**R20. Scenario matching (S9-M15).**
*   `expected: [ExpectedDisplay]`, a Codable enum carrying cents ranges.
*   The rule is **subsequence**: the expected states appear in order, and other states may appear between them.
*   No JSON comparison is needed after R2.
*   WAVs for UI tests are float32. `writeWAV` takes `format: .pcm16 | .float32`.

**R21. Tests that need a listening state (IR nit).** `ScenarioTests`, the G suites and `tuner-trace` start with `appLaunched` and `permissionGranted`.

**R22. Literal numbers rule (S9-M23).** Change the rule to: "Thresholds and targets come from `TunerConstants` and `Tuning.standard`. Physical facts, such as interval sizes, may be literals." Express the unclear bands through `matchLimitCents`.

**R23. Direct tests (S9-M24; ZO-6).**
*   Add `RingBufferTests.swift`, and direct tests for `difference` and `cumulativeMeanNormalized`.
*   Make `RingBuffer` public, and have `AnalysisActor`'s capture buffer reuse it.
*   Drop the "never allocates" claim; the performance test is the guard.
*   Change the coverage rule to "every public function and every YIN step".

### iOS layer

**R24. AudioInput start order and safety (S9-M6).**
*   The order is:
    1.  session category and mode;
    2.  preferred input;
    3.  activate the session;
    4.  create a new engine;
    5.  `inputNode.outputFormat(forBus: 0)`;
    6.  guard: the sample rate and channel count must be above 0, otherwise `audioStartFailed`;
    7.  install the tap;
    8.  `prepare()`;
    9.  `start()`.
*   On any failure it tears down whatever started.
*   The configuration-change observer is registered with `object: engine`, re-registered for each engine, and delivered on the main queue.

**R25. Lock type (S9-M4).** `OSAllocatedUnfairLock` (iOS 16+) in `AudioInput` and `FileAudioSource`.

**R26. Composition wiring (S9-M8).**
*   `TunerModel.init(source:analysis:)`. `TunerModel.start()` launches the analysis loop in one `Task`.
*   `deliver` passes `Delivered { reading, epoch, droppedChunks, sampleRate, chunkIntervalMs }`.
*   The chunk interval is the last delta between `hostTime`s, converted with `AVAudioTime.seconds(forHostTime:)`.

**R27. Open Settings (S9-M9).** Add an `openSettingsTapped` event. It acts in `.permissionDenied` and returns `openSettings`, which `TunerModel` carries out with `UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)`.

**R28. `scenePhase` mapping (Stage 8 NN1; CD-N6).**
*   `.active` sends `foregrounded`, `.background` sends `backgrounded`, and `.inactive` is ignored.
*   The first `.active` at launch is not sent, because `appLaunched` covers it.

**R29. Mode events while not listening (IR nit).** `toggleGuided`, swipes and taps still change the mode while paused or denied, and their `resetDetector` is harmless. Say so in the Technical Plan.

### Workflow, G2 and accuracy of claims

**R30. G2 level check (Stage 8 NM2, Major).**
*   The check passes if any of the first three harmonics of the target is at least 20 dB above the noise floor.
*   The noise bins sit above the target only: +15 to +105 Hz in 10 Hz steps, skipping ±5 Hz around each harmonic, taking the median.
*   A tone that fails is "not tested". G2 is not passed while any tone is untested.

**R31. Captures and the log (IR-M16).**
*   Captures go to a committed `debug-captures/` folder, which is removed from `.gitignore`.
*   `mac-check.log` is listed as a generated file.

**R32. Workflow text (S9-M22; S9-M21; ST nits).**
*   Make Stage 2 step 1 match `mac-check.sh`: the import check, the fast tier through the Darwin path, the unsigned iOS compile, the integration tests, and the UI tests with `--ui`.
*   The network sentence becomes: "The app makes no network connections. Installing and trusting the build may need Wi-Fi (wireless debugging, developer-certificate trust)."
*   "Push message" becomes "commit message".
*   "Every change" becomes "every change to the app or core".

**R33. iOS version (S9-M25).** Record "the author's iPhone runs iOS 27.2.1, and Xcode 27.2 supports it (confirmed 2026-12-04)" in the workflow section. The checklist refers to it.

**R34. Verification plan (ST-M6, ST nits).**
*   Line 2531 follows from R3.
*   Swap the "no separate linter" line for `swift format lint` in `pre-commit`, using the toolchain's swift-format (CD-N12).
*   Fix "fast tier on every commit" to match R9.

### Remaining nits (all PROPOSE FIX)

**R35. Tool and test details:**
*   The resampling test re-renders at f0 × 2^(2/1200).
*   The tag script adds `-2`, `-3` for a second build on the same day, and pushes the tag.
*   `mac-check.sh` picks the simulator from `simctl list -j`, choosing the highest iOS runtime, and passes `-destination id=`.
*   CaptureExporter uses `UIActivityViewController` and the `utsname` machine ID, and releases the `AVAudioFile` before sharing (no `close()` on iOS 17).
*   `@testable import TunerCore` in the tests.
*   ExpiryLabel recomputes on `foregrounded`; N = 0 shows "expires today".
*   `tuner-trace --chunk` defaults to 1024; `tuner-synth pluck` writes `./pluck.wav` by default.
*   One "unclear" text: "unclear — use guided mode".

**R36. Stage 8 leftovers:**
*   **NN3:** step 3 says "the local minimum of the first dip below the threshold".
*   **NN4:** add a con to the chosen rule: a re-pluck shows "listening…" for 250–350 ms, plus the cheap variant if it bothers the author.
*   **NN5:**
    *   Alternative 8's reason becomes "the attack frames are the least reliable".
    *   The first match needs at least 3 frames, about 16 ms, in the settle window.
*   **NN7:** fix lines 1984 and 101.
*   **NN8:** file 9's "only place" claim goes.

**R37. Style nits:**
*   "No file contains code" becomes "This plan gives signatures and pseudocode, not full implementations".
*   "Head start" is replaced with the facts.
*   "Only entry point" becomes "the entry point".
*   The A4/E4 example becomes `cents(E4, relativeTo: A4) == −500`.
*   Drop "really".
*   "No correct answer" becomes "no known true frequency".
*   "No logic" becomes "only wires components and forwards events".
*   Wrap long lines.
*   Split the needle sentence.
*   "Preserve Vector Data is enabled".

**R38. File 18 stub (ST-N8, Stage 8 NN8).** The stub stays, but reads only "(Unused number, kept so later item numbers stay stable.)". Renumbering 43 files would break every "file N" reference for no gain.

### CONTEST and DECLINE

**R39. ZO-5, the Mac commits `mac-check.log` and `BuildInfo.swift`.** CONTEST (partly).
*   The log is the only channel from the Mac back to the agent. The workflow section says the agent "can't compile the iOS layer", and git is the shared channel. A results branch adds a second branch to manage for no gain.
*   `BuildInfo.swift` must exist in every checkout for the app to compile, so it can't be gitignored.
*   The tag commit is one small file per install.
*   **Fix kept:** none. The finding is recorded as an accepted trade-off.

**R40. IC-4, automating the Mac stage.** DECLINE. A runner on the Mac would run agent-pushed code with no person in between. The Stage 5 reviewer flagged this as a security consideration, and the author runs the Mac by hand by choice.

**R41. CD-N13, TunerCore possibly linked twice.** DECLINE as a design change. Add one line to the device checklist: check the first `mac-check.sh` log for duplicate-symbol warnings.
