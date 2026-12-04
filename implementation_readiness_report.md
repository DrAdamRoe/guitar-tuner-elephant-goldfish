# Stage 9: Implementation Readiness Test, round 1

*   **Target:** `docs/designs/freeasinguitar.md`, DetailedRange lines 1416–2560 (`## Detailed Implementation Plan` to the end).
*   **Reviewers:**
    *   `egm-implementation-readiness` (implementation-readiness-standard);
    *   `egm-codebase-details` (implementation-readiness-standard);
    *   `egm-style` (persona only).
*   **Context:** `concepts_brief.md`. All three reviewers completed, and none failed.
*   **Raw totals:**

    | Reviewer | Blocker | Major | Nit |
    |---|---|---|---|
    | readiness | 2 | 17 | 15 |
    | codebase | 2 | 14 | 13 |
    | style | 0 | 9 | 15 |

*   **Verdict:** two reviewers say **not ready**.
    *   The TunerCore part (entries 7–19) is close.
    *   The iOS layer, the Mac test harness and the signal/scenario tooling still leave behaviour-changing decisions to the implementer.
    *   Several Swift 6 compile errors are predictable now.

The two technical reviewers agree on most issues, so duplicates are merged below. Each item lists every source ID:

*   `IR-` for implementation readiness;
*   `CD-` for codebase details;
*   `ST-` for style.

The 10 open items from the Stage 8 re-audit (NM1, NM2, NN1–NN8) and the deferred Stage 5 items (IC-4, ZO-4, ZO-5, ZO-6, ZO-8) are listed at the end. They will be resolved in the same pass.

---

## 🔴 Blockers

### S9-B1: Debug-only tools against a slow Debug detector

*   **Sources:** IR-B1, CD-B2 (part), ST-M6.
*   **Where:** 2377, 2392, 2531, 2489–2506; spec 1364–1366.
*   **Problem:**
    *   The overlay, the capture and `FileAudioSource` exist only under `#if DEBUG`.
    *   The device checklist, the G2 pre-check, Q1 and the "no dropped chunks" budget all need them on the phone.
    *   The Verification Plan says tagged installs are Release builds, which have none of them.
    *   In Debug, Xcode builds TunerCore at -Onone, which is 10–50× slower. The detector would fall behind, drop chunks and never settle, on the phone and in the Simulator UI tests.
*   **Fix options:**
    *   **(a)** A custom compilation condition (for example `DEVTOOLS`) set in both configurations, with tagged installs and UI tests in Release.
    *   **(b)** TunerCore optimised in every configuration, for example `.unsafeFlags(["-O"], .when(configuration: .debug))` for the local package. Verify this in milestone 3.

    Fix line 2531 to match whichever option is chosen.

### S9-B2: The Mac pipeline tests can't be deterministic

*   **Sources:** IR-B2, CD-B2, CD-M10.
*   **Where:** 2235–2236, 2278–2287, 2433–2439, 2467–2468.
*   **Problem:**
    *   `AsyncStream` has no backpressure. `FileAudioSource` running as fast as possible into `.bufferingNewest(16)` overwrites chunks, and the `seq` gaps then reset the detector again and again.
    *   "Send UI events at their sample offsets" has no mechanism.
    *   The async `resetDetector` lets readings already in flight land after a mode change.
*   **Fix:**
    *   Give the file source backpressure: either `.unbounded` buffering, or wait on `yield`'s `.enqueued(remaining:)` result.
    *   Make the source stop at each event offset and expose an awaitable "reached offset" signal.
    *   For stale readings, see S9-M3.

### S9-B3: The Xcode project won't be at the paths the plan uses

*   **Sources:** CD-B1, IR-M11.
*   **Where:** 2153–2163, 1470, 2127, 2149–2151, 2188–2454.
*   **Problem:** saving a new project "in `App/`" creates `App/FreeAsInGuitar/FreeAsInGuitar.xcodeproj`, with sources in `App/FreeAsInGuitar/FreeAsInGuitar/`. Every App path and script would then be wrong.
*   **Fix:** exact steps:
    1. Save into the repository root with "Create Git repository" off.
    2. Rename the generated folder to `App/`.
    3. List the resulting paths.

    (CD rated this a Blocker and IR a Major; kept as a Blocker.)

---

## 🟡 Majors

### Swift 6 and concurrency

*   **S9-M1** (CD-M3): public core value types need explicit `Equatable, Sendable`: Phase, ReadingDebug, Mode, Lock, Listening, Event, Effect and TunerState. Otherwise Swift 6 builds fail on Linux.
*   **S9-M2** (IR-M1, CD-M7): default main-actor isolation in the app target would isolate `AudioSource`, `AudioMessage`, `FileAudioSource` and `makeAudioSource`, which breaks conformance.
    *   **Fix:** set `SWIFT_VERSION = 6` and `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` explicitly, and mark the audio types `nonisolated`.
    *   Give the exact type of `onSystemEvent` and who sets it.
*   **S9-M3** (IR-M3, CD-M9): stale readings after `resetDetector`.
    *   **Fix:** an epoch. `reset(epoch:)` tags each delivered reading, and `reduce` or the model drops readings from older epochs. `send` stays synchronous and spawns one `Task` per reset.
*   **S9-M4** (IR-M1, CD-M6): name the lock. `Mutex` needs iOS 18, so use `OSAllocatedUnfairLock` for `AudioInput` and `FileAudioSource`.
*   **S9-M5** (CD-M4, IR nit): the math wrappers named `log2` and `exp2` call themselves, and `log10` is missing.
    *   **Fix:** call `Glibc.log2` or `Darwin.log2` by full name, or rename the wrappers, and add `log10`.

### Audio layer

*   **S9-M6** (IR-M14, CD-M5, CD-N3, CD-N4): the `AudioInput.start()` order is wrong, and an invalid input format crashes with an uncatchable Objective-C exception.
    *   **Fix:** use this order: session → preferred input → activate → new engine → `inputNode.outputFormat(forBus: 0)` → guard on the format → tap → `prepare` → `start`.
    *   Observe the configuration-change notification with `object: engine` and re-register it for each new engine.
    *   `audioStartFailed` tears down a half-started engine.
*   **S9-M7** (IR-M12, CD-M8): the hosted unit tests launch the real app and microphone.
    *   **Fix:** when `XCTestConfigurationFilePath` is set, show an inert view and skip the wiring.
*   **S9-M8** (IR-M13): the composition wiring is unspecified:
    *   the `TunerModel` initialiser;
    *   who starts `AnalysisActor.run`;
    *   how `droppedChunks`, the sample rate and the chunk interval reach the overlay;
    *   how the chunk interval is computed.
*   **S9-M9** (IR-M17, CD-N5): no event produces `openSettings`.
    *   **Fix:** add `openSettingsTapped`, and open the URL properly.

### Detector and core

*   **S9-M10** (IR-M4, Stage 8 NN6, ST-N6): gaps in the detector pseudocode:
    *   RMS must come back even when there is no pitch, and the span it covers is undefined;
    *   the initial value of `onsetClock` is not given;
    *   the ring buffer capacity is not given, nor what `process` returns before the buffer is full;
    *   what `reset()` clears is not listed;
    *   the `minLag`/`maxLag` rounding is not given;
    *   there is no public `pluckID` accessor;
    *   the pseudocode names don't match the declared names.
*   **S9-M11** (IR-M2): "waiting" and "no signal" contradict each other. Silence after launch would replace "play a string" with "No signal" within one hop.
    *   **Fix:** the detector returns no reading until it has produced a pitched one since `init` or `reset()`.
*   **S9-M12** (IR-M9): the performance budget (about 2.8 G multiply-adds in under 1 s) is unlikely to be met by a naive scalar loop.
    *   **Fix:** specify the inner loop, for example `SIMD8<Float>` accumulators over unsafe buffer pointers.

### Tests and tooling

*   **S9-M13** (IR-M8, CD-M1, ST-M9): swift-testing in this toolchain has no tag filter on the command line, only `--filter` and `--skip` on names.
    *   **Fix:** a separate `TunerCoreSlowTests` target, or an environment-gated trait (`TUNER_FULL=1`).
*   **S9-M14** (IR-M5): the signal generator can't express:
    *   pitch ramps;
    *   attack transients;
    *   peg-turning noise;
    *   a missed onset.

    The glide and decay definitions, the harmonic count and levels, and the harmonic phases are also left open.
*   **S9-M15** (IR-M6, CD-M11, CD-M12): the scenario types aren't Codable:
    *   tuples, −∞ and `Display` can't be encoded;
    *   the matching rule is subsequence in one place and exact in another;
    *   the JSON comparison is undefined;
    *   the WAV format contradicts the writer.

    Overlaps Stage 5 ZO-4.
*   **S9-M16** (IR-M7, CD-N10): the UI tests have no accessibility identifiers, no exact strings, and no mapping from scenario to WAV or timing for CUJ 3. The broken-string button's label is missing from entries 48 and 50.
*   **S9-M17** (CD-M13, ST-M8): the Xcode dialog steps are outdated:
    *   the testing system is now a pop-up ("Swift Testing with XCTest UI Tests");
    *   "Storage: None" replaces the Core Data option;
    *   folder references now go through synchronized folders.

    The resource lookup call is also not stated.
*   **S9-M18** (CD-M14, IR nit, IR-M16): the file boundary isn't exact:
    *   `scripts/` should list each script;
    *   `mac-check.log`, `project.pbxproj` and the deleted template files are missing;
    *   item 42 should be Modify;
    *   the test files need full paths;
    *   captures can't be pushed while `.gitignore` excludes them.
*   **S9-M19** (IR-M10): milestones aren't mapped to file entries, the milestone-3 interim view is undefined, and goal suites written before the detector conflict with the pre-commit hook.
    *   **Fix:** use `.disabled(...)` until milestone 2.
*   **S9-M20** (CD-M2, ST-M5, IR nit): "Warnings as errors" isn't configured.
    *   **Fix:** add `.treatAllWarnings(as: .error)` to each target.

### Accuracy of claims (style)

*   **S9-M21** (ST-M1): "No network is needed on the phone" is wrong: wireless debugging and trusting the developer certificate need one.
*   **S9-M22** (ST-M2, Stage 6 #15): the Stage 2 workflow steps don't match `mac-check.sh`.
*   **S9-M23** (ST-M3, IR nit): "never literal numbers" is contradicted by the tests' literal bands and gaps.
    *   **Fix:** narrow the rule, and express the bands through the constants.
*   **S9-M24** (ST-M4, IR nit): "every function has a direct test" doesn't hold, because there are no `RingBuffer` tests.
*   **S9-M25** (ST-M7): "Xcode 27.2 with iOS 27.2.1" needs to be recorded in the design as the author's answer, with the date.

---

## 🟢 Nits (summary)

**Readiness reviewer:**

*   Readings are ignored before `.listening`, so tests must send launch and permission events first.
*   The resampling-test method is not specified.
*   The tag script doesn't handle a second build on the same day.
*   Simulator selection is not specified.
*   CaptureExporter: choose between ShareLink and UIActivityViewController, and specify the device identifier.
*   The "unclear" text differs between sections.
*   When ExpiryLabel recomputes is not specified.
*   It is not stated whether mode changes act while paused.
*   Quantisation of the scenario audio is not addressed.
*   Tool defaults are not specified.

**Codebase reviewer:**

*   The `hz(_:offsetCents:)` name clashes with existing properties and parameters.
*   `@testable import` is not stated.
*   The `scenePhase` mapping is not given (also Stage 8 NN1).
*   `AVAudioFile.close()` needs iOS 18.
*   The simulator should be picked from `simctl` JSON with an exact destination.
*   The ring buffer capacity is not given; `#filePath` should be used for the JSON.
*   `swift-format` exists and could be the linter.
*   TunerCore may be linked twice into the test process.

**Style reviewer:**

*   "No file contains code" wording.
*   "Head start" wording.
*   "Every change goes through three stages" is too broad.
*   "Push message" should be "commit message".
*   An awkward sentence in the k explanation.
*   "Exact" timing claims need qualifying.
*   The file 18 stub.
*   "Only entry point" overstates.
*   The direction of the A4 ↔ E4 arrow is unclear.
*   Filler words ("really").
*   "No correct answer" is vague.
*   It is not stated whether the test-audio folder ships in Release.
*   "No logic" is overstated.
*   Formatting.

---

## Carried over from Stage 8 (re-audit) and Stage 5

| ID | Summary |
|---|---|
| NM1 (Major) | The subharmonic check can fire only when the dip at L lies between 0.1 and 0.15. State the trade-off, test `octaveCheckMargin < yinThreshold`, and add a strongly-dominant-harmonic G4 case. |
| NM2 (Major) | The G2 level check discards the harmonic-rich low E, and the outcome of a failure is undefined. Noise bins fall below 0 Hz (also IR-M15). |
| NN1 | The `scenePhase` mapping: only `.background ↔ .active` should send events, and `.inactive` should be ignored. |
| NN2 | A resume keeps the auto-mode lock. Any `resetDetector` should also clear the lock. |
| NN3 | The Technical Plan's step 3 should say "local minimum of the first dip below the threshold". |
| NN4 | Record that a re-pluck shows "listening…" for about 250–350 ms. |
| NN5 | Alternative 8's reason also applies to the chosen rule. Reword it, or require a minimum number of frames before the first match. |
| NN6 | RMS should be independent of the pitch result (merged into S9-M10). |
| NN7 | Leftover lock wording at 1984 and 101. |
| NN8 | The file 18 stub, and file 9's "only place" claim. |
| IC-4 | The Mac stage is triggered and reported by hand. |
| ZO-4 | The scenario-WAV pipeline (overlaps S9-M15). |
| ZO-5 | The Mac commits `mac-check.log` and `BuildInfo`. |
| ZO-6 | The `RingBuffer` "never allocates" claim; the capture buffer is a second ring buffer. |
| ZO-8 | The pre-commit hook runs the release tier, triggered by a list of file names. |

## Checked and found correct (codebase reviewer)

*   `AVAudioApplication.requestRecordPermission`, the session category and mode, and `setPreferredInput`.
*   The interruption, engine-configuration and media-reset notifications.
*   `AsyncStream` `.bufferingNewest`.
*   `isIdleTimerDisabled`.
*   Reading `embedded.mobileprovision` through `PropertyListSerialization`.
*   `DragGesture`, `#Preview` and `waitForExistence`.
*   The `xcodebuild` flags.
*   `swiftLanguageModes: [.v6]`.
*   The semitone offsets.
