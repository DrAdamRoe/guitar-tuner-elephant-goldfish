# Stage 9: Implementation Readiness Test, round 2 (re-audit)

*   **Target:** `docs/designs/freeasinguitar.md`, DetailedRange lines 1498–2965 (`## Detailed Implementation Plan` to the end), after the round 1 resolution (commit e2290d5).
*   **Reviewers** (fresh, no knowledge of round 1):
    *   `egm-implementation-readiness` (implementation-readiness-standard);
    *   `egm-codebase-details` (implementation-readiness-standard);
    *   `egm-style` (persona only).
*   **Context:** `concepts_brief.md`. All three reviewers completed; none failed.
*   **Re-audit cap:** this is the one allowed Stage 9 re-audit. There will be no round 3.
*   **Raw totals:**

    | Reviewer | Blocker | Major | Nit | Verdict |
    |---|---|---|---|---|
    | readiness (IR) | 0 | 13 | 20 | ready with fixes |
    | codebase (CD) | 0 | 20 | 14 | not ready (needs revision) |
    | style (ST) | 0 | 8 | 16 | — |

*   **Consolidated:** 0 Blockers, 29 Majors (S2-M1 to S2-M29), nits grouped below.
*   **Compared with round 1:** round 1 had 3 Blockers and 25 Majors. All three Blockers are gone. Most round 2 Majors are a level deeper than in round 1:
    *   build order between milestones;
    *   Swift 6 isolation details;
    *   exact Xcode steps;
    *   test-harness determinism.

    No reviewer asks for a new design direction. Every item is a local edit to the plan.

## Blockers

None.

## Major

### Build phasing

**S2-M1. Milestone 1 can't build** (CD-M1, IR-M1; lines 1508, 1611–1615).
*   `Package.swift` declares the `tuner-trace` and `tuner-synth` targets in milestone 1, but their `main.swift` files arrive in milestone 2.
*   SwiftPM rejects a target with no sources.
*   **Fix:** stub `main.swift` files in milestone 1, or add the targets in milestone 2.

**S2-M2. Milestone 3 needs files assigned to milestone 5** (CD-M2, IR-M2).
*   `TunerView` uses `StringRow`, `Readout`, `ExpiryLabel` and the `BrokenString` asset.
*   Entry 41 step 7 adds a test-audio folder that doesn't exist yet.
*   The stream test in `PipelineTests` needs a WAV.
*   "Only the needle states wired" is undefined.
*   **Fix:** move entries 49–51, 55, 56 and 66 into milestone 3 (milestone 5 then finishes behaviour and tuning), or list each stub exactly. Name the stream test's input.

### Concurrency and determinism

**S2-M3. Detector resets can arrive out of order** (CD-M11, IR-M3).
*   Each `resetDetector` starts an unstructured `Task`. If epoch 1 lands after epoch 2, every later reading is stale and the screen sticks on "Play a string".
*   **Fix:** `reset(epoch:)` ignores an epoch no greater than the current one. Add a test that applies resets out of order.

**S2-M4. `PipelineTests` is not deterministic as written** (IR-M4, ST-M1).
*   The plan doesn't say whether `consume` awaits `deliver`.
*   The reset that `send` starts runs at an arbitrary point between chunks.
*   **Fix:**
    *   `consume` awaits `deliver` inline.
    *   `TunerModel` keeps its effect tasks and offers `waitForEffects() async`.
    *   Tests await it after each `send`.

**S2-M5. No shared Detector → `reduce` harness** (CD-M5, IR-M5).
*   Five places re-implement the loop: `tuner-trace`, `ScenarioTests`, G3, G4/G5/lock and `PipelineTests`.
*   None of them says how to apply `resetDetector(epoch)`. Without that, every reading is stale.
*   None says whether an event inside a chunk applies before or after that chunk.
*   **Fix:** add a public `PipelineRunner` to `TunerTestSupport` that does the following:
    *   sends `appLaunched` and `permissionGranted`;
    *   applies `resetDetector`;
    *   tags readings with the current epoch;
    *   applies each event before the first chunk starting at or after its offset;
    *   returns the displays.

    Every Linux suite and `tuner-trace` use it.

**S2-M6. The `nonisolated` list is incomplete, and approachable-concurrency settings aren't pinned** (CD-M12, IR-M6, IR-N12).
*   The list leaves out `Delivered`, the pace enum and the test stub source.
*   `SWIFT_APPROACHABLE_CONCURRENCY` isn't fixed.
*   The UI test target under main-actor default isolation may clash with `XCTestCase`.
*   **Fix:**
    *   extend the list;
    *   pin `SWIFT_APPROACHABLE_CONCURRENCY` on all targets;
    *   give the UI test target nonisolated default isolation, with `@MainActor` on each test.

**S2-M7. Locking in `AudioInput` can deadlock and won't compile as stated** (CD-M7).
*   The engine and observer tokens aren't `Sendable`.
*   Holding the lock across AVFoundation calls can deadlock with the tap thread.
*   **Fix:**
    *   keep `seq` in its own `OSAllocatedUnfairLock<Int>`;
    *   hold the state lock only to swap references;
    *   use `init(uncheckedState:)` and `withLockUnchecked`;
    *   `import os`.

**S2-M8. Calling the main-actor `onSystemEvent` from nonisolated code is left open** (CD-M9, IR-N10).
*   **Fix:**
    *   Observers use `MainActor.assumeIsolated`.
    *   `audioStartFailed` is sent with `Task { @MainActor in … }`, so it doesn't re-enter `send`.
    *   Register the configuration observer after `engine.start()`.

**S2-M9. Circular construction at the composition root** (CD-M10, IR-N9).
*   The source needs the callback at init, and the model needs the source.
*   **Fix:**
    *   an `EventForwarder` with a weak `model`, set after construction;
    *   objects held in `@State` in the App;
    *   put the lifecycle wiring in the same place as the Technical Plan does.

### Detector and test specs

**S2-M10. Detector time units and edge cases** (CD-M6, IR-M12, ST-N10).
*   "Minus infinity" doesn't fit an `Int` sample clock.
*   Times in seconds are compared with sample counts.
*   `min(rmsHistory)` is undefined when the history is empty.
*   It isn't said whether loudness is tracked while the buffer fills.
*   **Fix:**
    *   `onsetClock: Int?`, where `nil` means "long ago";
    *   convert the constants to samples in `init`;
    *   no onset while the history is empty;
    *   no hops until the buffer is full;
    *   "counts as past `settleSkipSeconds`".

**S2-M11. G4 and G5 allowed-state lists leave out `.waiting` and `.settling`** (IR-M9). A literal implementation fails every case. **Fix:** state forbidden states instead.

**S2-M12. G4 and G5 inputs are underspecified** (IR-M10).
*   **Fix:**
    *   G4 offset grid × the six harmonic profiles;
    *   G5 through `Detector` → `reduce`, with its profile;
    *   `phoneLike` defaults: h4–h8 at −20 dB, 48 kHz, 2.5 s, −20 dBFS, noise −70 dBFS.

**S2-M13. G3's ±0.5-cent check conflicts with its signal** (IR-M11).
*   Inharmonicity and the leftover glide make a correct detector read 0.3–0.6 cents sharp.
*   **Fix:** check accuracy with B = 0 and no glide, or loosen the check to ±1 cent. Check every settled reading from 0.75 s onward.

**S2-M14. The G4 table's "4th 30 dB above the rest" row contradicts "the rest are −20"** (ST-M7). **Fix:** h5–h8 are −30 in that row.

**S2-M15. "The parabola beats whole-lag precision" is not measurable** (ST-M8). **Fix:** error below 0.1 cents and below the whole-lag error.

**S2-M16. `.fullTier` won't compile on suites or with dot syntax** (CD-M3, IR-N1). **Fix:** `extension Trait where Self == ConditionTrait { static var fullTier: Self … }`, with `import Foundation` in `Tags.swift`.

**S2-M17. `TunerTestSupport` APIs aren't `public`** (CD-M4). Other modules can't see them. **Fix:** mark every API used outside the module `public`.

### Xcode project and iOS layer

**S2-M18. UI-test clips are undefined; bundling uses outdated Xcode wording** (IR-M13, CD-M13, IR-N13, ST-N16).
*   Clip names, contents and leading silence aren't given.
*   Expected states have no minimum hold time.
*   "Create folder references" is old dialog wording, and a synchronized folder flattens files into the bundle.
*   **Fix:**
    *   add a clip table;
    *   one bundling mechanism, with a stated lookup;
    *   `EXCLUDED_SOURCE_FILE_NAMES = *.wav` for Release, checked by inspecting a Release `.app`.

**S2-M19. Readout accessibility label and value contradict each other** (ST-M6, IR-M7). **Fix:**
*   The label is the state text. UI tests read it.
*   The value is the throttled spoken update.
*   Give the exact strings (singular "1 cent", "in tune").
*   Change the Technical Plan to match.

**S2-M20. No remedy if `TunerCore` is linked twice** (CD-M16, IR-M8).
*   **Fix:**
    *   link only `TunerTestSupport` to the test target, with `@testable import FreeAsInGuitar`;
    *   if duplicate warnings remain, make the `TunerCore` product `.dynamic`.

**S2-M21. `AVAudioSession` order** (CD-M8). Apple documents `setPreferredInput` after activation. **Fix:** category and mode → `setActive(true)` → `setPreferredInput(builtInMic)`.

**S2-M22. The microphone key may create a conflicting `Info.plist`** (CD-M14). **Fix:** use the build setting `INFOPLIST_KEY_NSMicrophoneUsageDescription`.

**S2-M23. Scheme not shared; template files missing from the file list** (CD-M15, IR-N14). **Fix:**
*   share the scheme;
*   list `xcshareddata/xcschemes/FreeAsInGuitar.xcscheme`, the workspace data, and the template's asset catalogue files as Create (by Xcode).

**S2-M24. Previews can't be built as described** (CD-M19). **Fix:** `TunerView(state:send:)`, plus a thin wrapper that reads the model. Previews pass fixed states and a no-op `send`.

**S2-M25. `debugNextAudio` may be unreachable from UI tests** (CD-M20, IR-N11). **Fix:**
*   `.opacity(0.01)` at 1×1 pt, with `.accessibilityIdentifier`;
*   reached through `(source as? FileAudioSource)?.playNextFile()` under `#if DEBUG`.

### Scripts and workflow

**S2-M26. `pre-push` ignores the refs git passes it and misses some triggers** (CD-M17, IR-N16). **Fix:**
*   read `<local sha> <remote sha>` from stdin;
*   when the remote sha is zero, diff against `origin/main`;
*   also trigger on `Tests/` and `Package.swift`.

**S2-M27. The toolchain lookup exists only in `test.sh`** (CD-M18, IR-N15). **Fix:** a shared `scripts/swift-env.sh` (a new entry), sourced by every script that calls `swift`.

**S2-M28. The `-O` flag and the milestone 3 check are stated as fact, with no pass condition** (ST-M2, ST-M3, CD-N11, CD-N12).
*   **Fix:**
    *   say "requests `-O`; milestone 3 confirms";
    *   pass condition: 60 s of ringing, 0 dropped chunks, interval within ±10 % of the median, and `-O` in the Xcode build log;
    *   also check on Linux with the performance test in debug;
    *   align the NFR text "60 s release-build run" with Debug installs.

**S2-M29. Two overclaims** (ST-M4, ST-M5).
*   "Every change goes through three stages": Stage 3 runs only for tagged installs.
*   "Every CUJ step is a row in `ReduceTests`": expiry and the audio session are tested elsewhere.
*   **Fix:** reword both as the style reviewer proposes.

## Nits (grouped)

*   **Core:**
    *   `floor`/`ceil` aren't visible in `YIN.swift`; use `.rounded(.down/.up)` (CD-N1).
    *   Constants need explicit types: `Double`, except a few `Int`s (IR-N2).
    *   `copyLatest` when `n > count`, and replace or append (CD-N10, IR-N7).
    *   `process` splits large chunks at hop boundaries (IR-N6).
    *   `tap(index)` on the current string, or out of range, is ignored (IR-N4).
    *   `MathTests` tolerance of 1e-9 (CD-N13, IR-N8).
    *   "A goal-G4 case" (IR-N17).
    *   `Scenario.mode` duplicates the explicit steps (IR-N18).
    *   Settle wording (ST-N9).
    *   "Its correctness is tested in YINTests; its speed by the performance test" (ST-N8).
*   **App:**
    *   The broken-string button's label differs from the Technical Plan (IR-N3).
    *   Clear the capture buffer on a sample-rate change, and `FileAudioSource` `hostTime` (CD-N9, IR-N5).
    *   `ShareLink` instead of `UIActivityViewController` (CD-N7).
    *   Skip wiring under `XCODE_RUNNING_FOR_PREVIEWS` (CD-N8).
    *   `any AudioSource` (CD-N14).
    *   "Build expires today" in both places (ST-N12).
    *   Repeated `audioStartFailed` text (ST-N16).
    *   "the seam" (ST-N16).
    *   "small JSON note" (ST-N16).
    *   "none of which can run on Linux" (ST-N16).
*   **Xcode and scripts:**
    *   `SWIFT_VERSION` shows as "Swift 6" in the UI (CD-N2).
    *   `jq` for `simctl -j`, and check the runtime is downloaded (CD-N3, IR-N14).
    *   Exact hook install, or `core.hooksPath` (CD-N4).
    *   swift-format config and a format-before-lint step (CD-N5).
    *   `git push origin HEAD refs/tags/<tag>` (CD-N6).
    *   Cap `mac-check.log` (IR-N14).
    *   Fail `make-test-audio.sh` above 3 MB (ST-N13).
    *   "Target: under one minute" (ST-N14).
    *   Drop a repeated sentence in `pre-push` (ST-N15).
*   **Checklist and docs:**
    *   Date the toolchain install (ST-N2).
    *   Trailing whitespace in the diagram (ST-N3).
    *   Wording (ST-N4, ST-N5, ST-N11).
    *   Move the Wi-Fi note to First install (ST-N6).
    *   RingBuffer "Why" (ST-N7).
    *   "Entries 31–34 (suites G3, G4, G5, lock)" (ST-N1).
    *   Speaker volume at 100 %, and the right string in G2 (ST-N16).
    *   Record the chunk interval in the install notes (ST-N16).
    *   A numbering pointer under Target Files (ST-N16).
    *   Entry 70's reference (ST-N16).
    *   Per-trial reading and the denied-permission text (IR-N19).
    *   A 50 MB cap on `debug-captures/` (IR-N20).

## Verdict

**Ready with fixes.**
*   There are no Blockers and no design-direction changes.
*   The 29 Majors are local edits. Without them, an implementer would hit compile failures (S2-M1, M2, M7, M16, M17), flaky or failing tests (S2-M3, M4, M5, M11, M13), or choices left open.
*   The re-audit cap is reached, so these fixes would be applied without another review round.
