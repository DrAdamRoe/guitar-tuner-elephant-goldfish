# Goldfish Annotated Review Report (Stage 9, round 2)

**Status: resolved (2026-12-04).** Every PROPOSE FIX item (T1–T29 and the nits) is applied to `docs/designs/freeasinguitar.md`. The CD-N7 contest stands: `UIActivityViewController` is kept. The review is concluded; the re-audit cap was reached.

The author reviewed five items, with these decisions:

1.  **T13, G3 accuracy:** (a) split the test. Identification uses `Pluck.phoneLike`; accuracy uses `Pluck.clean` at ±0.5 cents. Realistic accuracy is left to G2 on the phone.
2.  **T2, milestone 3:** (b) a minimal screen instead of the proposed fix. `TunerView` is plain text plus the overlay; the real screen (entries 49–51, 55) stays in milestone 5. The `stream-test` clip and `make-test-audio.sh` move to milestone 3.
3.  **Texts:** the broken-string button's VoiceOver label is "Manual mode". The no-mic message is "Mic permissions needed". The readout texts are as proposed.
4.  **Hooks:** (a) `scripts/hooks/`, with `core.hooksPath`.
5.  **T28, speed check:** 30 s instead of 60 s; still 0 dropped chunks, ±10 % chunk interval, and `-O` in the build log.

The author also renamed "guided mode" to **"manual mode"** throughout the design doc, code names included (`toggleManual`, `.manual(index:)`, `manualFarLimitCents`, `manualButton`, `ManualWrongStringTests`). The review reports keep the old name.

New entries: 75 (`PipelineRunner.swift`) and 76 (`scripts/swift-env.sh`).

**Target:** `docs/designs/freeasinguitar.md`, DetailedRange (lines 1498–2965). Where the Technical Plan must agree, it changes too.

**Findings from:** `implementation_readiness_report.md`, round 2 (S2-M1 to S2-M29 and the grouped nits).

The round 1 resolution is in git history, at commit e2290d5.

**Summary:**

| Category | Count | Items |
|---|---|---|
| PROPOSE FIX | 29 Majors and most nits | T1–T29, TN |
| PROPOSE FIX, author choice needed | 0 | none: each Major has one defensible fix |
| CONTEST | 1 nit | CD-N7 (`ShareLink`) |
| DECLINE | 0 | |

The re-audit cap is reached. These fixes are applied without another review round.

## Proposed fixes

### Build phasing

**T1 (S2-M1).** In milestone 1, entries 24 and 25 each get a stub `main.swift` that prints usage and exits 1. Their real bodies come in milestone 2.

**T2 (S2-M2).**
*   Milestone 3 gets entries 49, 50, 51 and 55 in full. Milestone 5 finishes guided-mode behaviour, VoiceOver and tuning.
*   Milestone 3 also gets entries 56 and 66, with one clip: `stream-test.wav`, a 2 s A2 `phoneLike`.
*   Remove the phrase "only the needle states wired".

### Concurrency and determinism

**T3 (S2-M3).** `AnalysisActor.reset(epoch:)` acts only if `epoch > self.epoch`; otherwise it does nothing. Add a `PipelineTests` case that applies `reset(epoch: 2)` and then `reset(epoch: 1)`.

**T4 (S2-M4).**
*   `consume` calls `await deliver(d)` inline.
*   `TunerModel` keeps the `Task`s its effects start, and offers `waitForEffects() async`, which awaits and clears them.
*   `PipelineTests` awaits it after each `send`. Then "exact and repeatable" holds.

**T5 (S2-M5).** Add entry 75: `Sources/TunerTestSupport/PipelineRunner.swift`, a public `struct PipelineRunner`.
*   It starts with `appLaunched` and `permissionGranted`.
*   It applies `resetDetector(epoch)` by calling `detector.reset()` and storing the epoch. Other effects do nothing.
*   It sends `.reading(r, epoch: current)`.
*   It applies each `TimedEvent` before the first chunk that starts at or after its offset.
*   It records each change of `display`.

Entries 25, 31–34 and 38 use it.

**T6 (S2-M6).**
*   The `nonisolated` list adds:
    *   `AnalysisActor.Delivered`;
    *   `FileAudioSource.Pace`;
    *   every nested type of a `nonisolated` class;
    *   the `PipelineTests` stub source.
*   Step 8 sets `SWIFT_APPROACHABLE_CONCURRENCY = YES` on all targets.
*   The UI test target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated`, with `@MainActor` on each test method.

**T7 (S2-M7).**
*   `seq` lives in its own `OSAllocatedUnfairLock<Int>`.
*   The engine and observer tokens sit in an `OSAllocatedUnfairLock(uncheckedState:)` and are accessed with `withLockUnchecked`.
*   The lock is held only to read or swap references, never across AVFoundation calls.
*   `import os`.

**T8 (S2-M8).**
*   Observers on the main queue call `MainActor.assumeIsolated { onSystemEvent(e) }`.
*   `audioStartFailed` goes through `Task { @MainActor in onSystemEvent(.audioStartFailed) }`, so it never re-enters `send`.
*   The configuration observer is registered after `engine.start()`.

**T9 (S2-M9).**
*   `@MainActor final class EventForwarder { weak var model: TunerModel? }`.
*   The callback calls `forwarder.model?.send(e)`, and the App sets `forwarder.model` after building the model.
*   The App holds the model in `@State`.
*   The Technical Plan's "Lifecycle" paragraph says the App's scene sends the events, matching entry 42.

### Detector and test specs

**T10 (S2-M10).**
*   `now: Int` is in samples.
*   `onsetClock: Int?`, where `nil` means "long ago".
*   Every constant given in seconds is converted once in `init`, to samples or to a count of hops.
*   No onset is possible while `rmsHistory` is empty.
*   Nothing runs until the ring buffer is full: no hops, no loudness, no onsets.
*   Line 1799 becomes "counts as past `settleSkipSeconds`".

**T11 (S2-M11).** G4 and G5 assert forbidden states instead of allowed ones:
*   G4: never `.needle`, `.tuneUp` or `.tuneDown` for a string other than the plucked one.
*   G5: never `.needle`, `.tuneUp` or `.tuneDown`.

**T12 (S2-M12).**
*   G4 runs the six harmonic profiles × offsets from −180 to +180 cents in 30-cent steps.
*   G5 renders `phoneLike` audio through `PipelineRunner` (Detector → `reduce`), with the same offsets and the default profile.
*   `phoneLike` defaults: h4–h8 at −20 dB, 48 kHz, 2.5 s, −20 dBFS, noise at −70 dBFS.

**T13 (S2-M13).** G3 has two parts:
*   **Identification:** `phoneLike` as now, which must lock the right string.
*   **Accuracy:** the same pluck with `inharmonicityB = 0` and no glide. Every settled reading from 0.75 s onward is within ±0.5 cents.

The ±0.5 goal is unchanged. Inharmonic accuracy is checked on the phone in G2.

**T14 (S2-M14).** In the last G4 row, h5–h8 are −30.

**T15 (S2-M15).** On a clean E4 sine at 48 kHz, the error after interpolation is below 0.1 cents and below the whole-lag error.

**T16 (S2-M16).** `extension Trait where Self == ConditionTrait { static var fullTier: Self }`, with `import Foundation` in `Tags.swift`.

**T17 (S2-M17).** Every `TunerTestSupport` API used outside the module is `public`. This includes the WAV functions, `render`, `sine`, `pegNoise`, `SplitMix64`, the `Scenario` members, `RenderedScenario`, `TimedEvent` and `PipelineRunner`.

### Xcode project and iOS layer

**T18 (S2-M18).**
*   **Bundling:** in Xcode 27, a dragged folder becomes a synchronized folder, and its WAVs land flat in the bundle root.
    *   Lookup: `Bundle.main.url(forResource: name, withExtension: "wav")`.
    *   Release: `EXCLUDED_SOURCE_FILE_NAMES = *.wav`. Milestone 5 confirms it by inspecting the Release `.app`.
*   **Clip table**, with names as lowercase slugs:
    *   `silence-2s`;
    *   `cuj2-low-e-then-a`;
    *   `cuj3-slack-g-auto`;
    *   `cuj3-slack-g-guided`;
    *   `cuj5-high-e`;
    *   `stream-test`.
*   **Each clip:**
    *   starts with 1 s of silence;
    *   holds each expected state for at least 2 s.
*   **Which test uses which clips:**
    *   CUJ 1 and CUJ 5 start with `silence-2s`.
    *   CUJ 3 uses its two clips in order.
*   **After `stop()`:** `start()` continues from the current file.

**T19 (S2-M19).**
*   **Accessibility label:** the state text, unthrottled. UI tests read it. Its forms are:
    *   "G string, 4 cents flat";
    *   "G string, 1 cent sharp";
    *   "G string, in tune".

    Cents are rounded to whole numbers, and 0 reads "in tune".
*   **Accessibility value:** not used.
*   **Throttling:** VoiceOver announcements go through `AccessibilityNotification.Announcement`, throttled as now.
*   **Technical Plan:** lines 937–940 change to match.
*   **CUJ 2 test:** checks the label.

**T20 (S2-M20).**
*   `FreeAsInGuitarTests` links only `TunerTestSupport`, and gets `TunerCore` through it.
*   `PipelineTests` uses `@testable import FreeAsInGuitar`.
*   If `mac-check.log` shows duplicate-class warnings, the `TunerCore` product becomes `type: .dynamic`, and this document records it.

**T21 (S2-M21).** The session order is:
1.  category and mode;
2.  `setActive(true)`;
3.  `setPreferredInput` with the built-in mic port, from `availableInputs`.

**T22 (S2-M22).** Set the microphone text with the build setting `INFOPLIST_KEY_NSMicrophoneUsageDescription` ("Privacy - Microphone Usage Description"), not the Info tab.

**T23 (S2-M23).**
*   Step 41 adds: Product → Scheme → Manage Schemes → "Shared" for `FreeAsInGuitar`.
*   Entry 69 lists the Xcode-generated files:
    *   `project.pbxproj`;
    *   `project.xcworkspace/contents.xcworkspacedata`;
    *   `xcshareddata/xcschemes/FreeAsInGuitar.xcscheme`;
    *   the template's `Assets.xcassets` (`Contents.json`, `AppIcon`, `AccentColor`);
    *   any `Package.resolved`.

**T24 (S2-M24).** `TunerView(state: TunerState, send: @escaping (Event) -> Void)`, plus `TunerScreen`, which reads the model. Previews pass fixed states and a no-op `send`. The App also skips wiring when `XCODE_RUNNING_FOR_PREVIEWS == "1"`.

**T25 (S2-M25).** `debugNextAudio` is a 1×1 pt button with `.opacity(0.01)` and `.accessibilityIdentifier("debugNextAudio")`. It calls `(source as? FileAudioSource)?.playNextFile()`, under `#if DEBUG`.

### Scripts and workflow

**T26 (S2-M26).** `pre-push` reads `<local ref> <local sha> <remote ref> <remote sha>` lines from stdin. For each line, it diffs `remote..local`, or `origin/main...local` when the remote sha is all zeros. It triggers on:
*   `Sources/TunerCore/`;
*   `Sources/TunerTestSupport/`;
*   `Tests/`;
*   `Package.swift`.

**T27 (S2-M27).** Add entry 76: `scripts/swift-env.sh`. It exports `SWIFT` using `test.sh`'s rule. `test.sh`, `pre-commit`, `pre-push` and `make-test-audio.sh` source it.

**T28 (S2-M28).**
*   "`Package.swift` requests `-O` for `TunerCore` in Debug. Milestone 3 confirms it."
*   On Linux, `test.sh --full` also runs the performance test in a debug build, which checks the flag early.
*   **Milestone 3 pass:**
    *   60 s of ringing;
    *   0 dropped chunks;
    *   chunk interval within ±10 % of its median;
    *   `-O` in `TunerCore`'s compile line in the Xcode build log.
*   The NFR line changes to "a 60 s run on the phone (Debug build, `TunerCore` optimised)".

**T29 (S2-M29).**
*   Workflow: "Every change passes Stage 1 before it is pushed and Stage 2 before it is installed. Stage 3 runs for each tagged install."
*   Coverage: "every CUJ step that changes `TunerState` is a row in `ReduceTests`; expiry is covered by `ExpiryTests`, and the audio session by the device checklist."

### Nits (TN, all PROPOSE FIX except one)

*   **Core:**
    *   Use `.rounded(.down/.up)` instead of `floor`/`ceil`.
    *   Give the constants explicit types: all `Double`, except `settleMinFrames`, `analysisQueueDepth` and `tapBufferSize`, which are `Int`.
    *   `copyLatest` has a precondition `n <= count` and replaces the contents of `into`.
    *   `process` splits chunks at hop boundaries.
    *   A `tap(index)` on the current string, or out of range, is ignored.
    *   Tolerance 1e-9 for −500.
    *   "goal-G4 case".
    *   Drop `Scenario.mode`; scenarios use explicit steps.
    *   Rewrite the settle wording, the SIMD "Why" and the RingBuffer "Why".
*   **App:**
    *   The broken-string button's label is "Guided mode for new or badly detuned strings", everywhere.
    *   The capture buffer is recreated on a sample-rate change.
    *   `FileAudioSource` uses `mach_absolute_time()` for `hostTime`.
    *   `any AudioSource`.
    *   "Build expires today".
    *   Remove the repeated `audioStartFailed` text.
    *   "the seam" becomes "the interface".
    *   "small" goes.
    *   The Linux sentence is fixed.
    *   The denied-permission text: "Microphone access is off. The tuner needs it to hear your guitar."
*   **Xcode and scripts:**
    *   "Swift Language Version → Swift 6".
    *   `jq` for `simctl`, plus a check that a runtime is installed.
    *   `install-hooks.sh` runs `git config core.hooksPath scripts/hooks`, and the hooks move to `scripts/hooks/`.
    *   swift-format uses its defaults; the agent runs `swift format format -i -r Sources Tests` before committing.
    *   `git push origin HEAD refs/tags/<tag>`.
    *   `mac-check.log` keeps the header, the summary and the last 500 lines.
    *   `make-test-audio.sh` fails above 3 MB.
    *   "target: under one minute".
    *   Remove the repeated `pre-push` sentence.
*   **Checklist and docs:**
    *   Date the toolchain install.
    *   Remove the trailing whitespace.
    *   Wording fixes.
    *   The Wi-Fi note moves to "First install".
    *   "Entries 31–34 (suites G3, G4, G5, lock)".
    *   Speakers at 100 % volume; G2 needs the right string.
    *   Record the chunk interval in the install notes.
    *   Add a pointer on the numbering.
    *   Fix entry 70's reference.
    *   Record the last settled reading of each trial.
    *   `debug-captures/` under 50 MB in total (the brief's cap).
*   **CONTEST, CD-N7 (`ShareLink`):** keep `UIActivityViewController`. The files are written only when Capture is tapped. `ShareLink` needs its items ready when the view is drawn, so it would capture on every redraw or need an extra state.
