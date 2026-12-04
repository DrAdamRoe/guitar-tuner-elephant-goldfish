# Stage 6: Comprehension Test

* **Target:** `docs/designs/freeasinguitar.md`
  * FeatureRange: lines 1–1120.
  * DetailedRange: lines 1121–end.
* **Date:** 2026-12-04
* **Reviewer:** `egm-comprehension`, run directly in a fresh context.
* **Document standard:** none. The test checks whether the document is
  self-contained.
* **Extra context given to the reviewer:** none.

The two paraphrase sections below are the reviewer's own wording, as they
read the document. Where a paraphrase differs from what the design intends,
the document is unclear at that point.

## Paraphrase: Feature Specification (FeatureRange)

The document proposes FreeAsInGuitar, a one-screen iPhone tuner for the
author's own acoustic guitar, in standard tuning (A4 = 440 Hz) and a quiet
room. The app opens in auto mode. The author plucks any string, the app picks
the nearest of the six open strings, and that choice stays locked for the
whole note. Within ±50 cents of the string it shows a needle, with an in-tune
mark at ±3 cents. Between 50 and 190 cents it shows "tune up" or "tune down".
If the pitch is further than 190 cents from every string, it shows "unclear".
A broken-string button switches to guided mode, a walkthrough from low E to
high E. The author swipes or taps to choose a string, a pitch more than 190
cents from that string shows "not this string", and swiping left on high E
returns to auto mode. Guided mode exists because a badly detuned string (more
than about 190 cents off) gets matched to its neighbour in auto mode and can
tell the author to tune the wrong way.

Architecture: all logic (a hand-written YIN detector with an octave check,
string matching, classification, a pure `reduce` state machine, system-event
mapping and the expiry calculation) lives in `TunerCore`. This is a Swift
package with no framework imports, so a coding agent can build and test it on
a Linux VM. A thin iOS layer passes microphone chunks through an AsyncStream
to an `AnalysisActor`, which owns the detector, and on to a main-actor
`TunerModel` that runs `reduce` and carries out effects. An `AudioSource`
protocol lets a file-based source replace the microphone for Simulator
integration and UI tests. Accuracy is shown with synthetic signals on Linux
and with generated test tones played to the phone (G2). The final acceptance
test is the author's ear over 7 days (G1). The app uses free 7-day signing
and shows a countdown read from `embedded.mobileprovision`. As for the
existing system, the document describes almost nothing: there is a README
with a motivation paragraph, a `concepts_brief.md` from an earlier
brainstorm, and a Swift 6.4.2 toolchain already installed on the VM.
Everything else is new.

## Paraphrase: Detailed Implementation (DetailedRange)

The work is split into six milestones: toolchain, core on synthetic signals,
first iPhone build, detector tuning on the phone, interaction, and
acceptance. Every change moves through three stages:

* **Linux.** The agent writes code and runs `scripts/test.sh`, a fast tier
  plus a full tier tagged `.slow` or `.performance`. A pre-commit hook runs
  the tests and blocks any import in `TunerCore` other than the C math
  library.
* **Mac.** The author runs `scripts/mac-check.sh`. It runs the package tests
  through the Darwin math path, compiles the iOS app without signing, runs
  Simulator integration tests, and with `--ui` also runs UI tests. It writes
  `mac-check.log`, which is committed so the agent can read it.
* **iPhone.** The author tags the build, installs it, works through a manual
  device checklist, and AirDrops debug captures back for replay with
  `tuner-trace`.

The plan lists 61 files: the SwiftPM manifest, the core source files,
test-support code (WAV I/O, a signal generator, scripted scenarios), two CLI
tools (`tuner-synth`, `tuner-trace`), the Linux test suites mapped to goals
G3, G4, G5 and the lock behaviour, the scripts, a hand-made Xcode project,
the SwiftUI and audio files, the Simulator `PipelineTests` and `CUJUITests`,
the generated test audio, and a device checklist. Most of it hangs together.
The problems are a few contradictions between the Technical Plan and the
detailed plan, some undefined references ("option A/B", EGM), and gaps in how
the file-driven tests stay in step with UI events and throttling.

## Findings

| Severity | Count |
|---|---|
| Blocker | 0 |
| Major | 10 |
| Nit | 8 |

### 1. Major: the octave-check unit test contradicts the octave-check logic

* **Where:** lines 1643–1645 against 372–380.
* **Issue:**
  * Line 374 says a sound that truly repeats every L samples should keep L.
  * The YIN test expects the lag to double "for an E2 with its fundamental
    and odd harmonics removed".
  * With the fundamental and all odd harmonics gone, only harmonics 2, 4, 6
    and so on remain. That signal really does repeat at E3's period, so by
    the document's own rule the check should keep L (E3).
  * The reader can't tell whether the test is wrong or the rule is.
* **Fix:** make the test signal "fundamental removed, odd harmonics kept (for
  example the 3rd)", or "fundamental 20 dB down". Or explain why a signal
  with only even harmonics should still be read as E2.

### 2. Major: the goal tests check settled readings, but auto mode locks on the first rough reading

* **Where:**
  * Line 1075 says the string is matched on the first rough reading.
    Lines 495–502 say the lock then holds for the whole note.
  * `IdentificationTests` (line 1669) and `OctaveErrorTests` (line 1676)
    check the *settled* reading through `matchString`.
* **Issue:** an octave or string error during the attack would lock the
  wrong string for the whole note, and the G3 and G4 suites wouldn't catch
  it. The scenario tests only partly cover this.
* **Fix:** state that G3 and G4 are checked through the lock path, meaning
  the first reading of each `pluckID` through `reduce`. Or state why matching
  on the settled reading is enough.

### 3. Major: "settled" timing is contradictory

* **Where:**
  * Line 1077 says a settled reading appears about 750 ms after a pluck,
    which is `settleSkip` plus a full `settleSpan`.
  * Line 395 says the detector "collects frame frequencies for settleSpan".
  * The pseudocode at line 1400 marks a reading `.settled` straight after
    250 ms, using the median of a window that is still filling.
* **Issue:** the three disagree. It is also unclear whether the window keeps
  sliding while the peg is turned, or freezes after 500 ms. Line 1401
  implies sliding; line 395 is ambiguous.
* **Fix:** pick one definition, for example "settled once the window holds
  settleSpan of frames; the median slides after that". Then make the latency
  figure, the Detector step 6 text and the pseudocode agree.

### 4. Major: the meaning of a nil `Reading` versus no signal is muddled

* **Where:**
  * Line 413 says the detector returns `nil` when no hop finished.
  * The `Event` is `reading(Reading?)` (line 482), and line 460 says "No
    reading at all gives `.noSignal`".
  * The detailed plan adds `Reading.hz: Double?`, where nil means no signal
    (line 1415), plus `Reading.noSignal(pluckID:)`. Line 406 of the
    Technical Plan says `hz: Double`.
* **Issue:** a reader can't tell whether nil means "nothing new, ignore it"
  or "silence".
* **Fix:** say that "no hop finished" never reaches `reduce`. Make the event
  `reading(Reading)`, and make no-signal a `Reading` with `hz == nil` in both
  sections.

### 5. Major: "option A" and "option B" are never defined

* **Where:**
  * Line 1297: "the author's decision (option A)", for `Math.swift`.
  * Line 1948: "the author's option B (a dedicated actor)".
  * Lines 2079 and 2101: "the integration half of option B" and "the UI half
    of option B", which seem to mean a *different* option B (integration
    plus UI tests).
* **Issue:** these refer to a list of decisions that isn't in this
  document.
* **Fix:** replace each with the alternative letter it means (for example
  "Alternatives N and O rejected" or "Alternative W rejected"), or describe
  the choice where it is mentioned.

### 6. Major: where system events travel is inconsistent

* **Where and issue:**
  * The diagram (lines 311–313) says `AudioInput` emits "Chunk or
    SystemEvent" on the `AsyncStream<AudioMessage>`.
  * Lines 630–631, 1900–1902 and 1910 send system events through a callback
    (`onSystemEvent`) straight to `TunerModel`, bypassing the stream.
  * `AudioMessage` is never fully defined. Its cases are given as
    `.chunk(samples, sampleRate)` at line 625 and `.chunk(samples,
    sampleRate, hostTime)` at line 1896.
  * `hostTime` is never explained, though it seems to be how the chunk
    interval in the overlay is measured.
  * Lifecycle is handled twice: `AudioInput` "observes the app's lifecycle"
    (line 629), and the App file also watches `scenePhase` (line 1858).
* **Fix:** define the `AudioMessage` enum once, fix the diagram, state what
  `hostTime` is for, and give lifecycle handling to one owner.

### 7. Major: how a dropped chunk resets the detector is unclear

* **Where:**
  * Lines 645–647 say a drop resets the detector.
  * `AudioInput` keeps the drop counter (line 1897), and `AnalysisActor`
    "resets the detector when the drop counter has gone up" (line 1941).
  * Line 2075 says the test expects "`resetDetector` fire[s]" on overflow.
* **Issue:** the document never says how the actor sees a counter owned by
  `AudioInput`, or how `FileAudioSource` provides one. Also, `resetDetector`
  is an `Effect` from `reduce`, and no event for a drop exists.
* **Fix:** say whether a drop is signalled in the stream (for example a
  `.gap` message) or through a shared counter on `AudioSource`. Reword the
  test to say what is actually observed.

### 8. Major: the file-driven tests' timing with UI events and throttling is underspecified

* **Where and issue:**
  * `PipelineTests` plays audio `.asFastAsPossible` and sends UI events "at
    their sample offsets" (line 2068). It doesn't say how the test knows
    which sample offset the pipeline has reached.
  * Throttling works on wall-clock time ("at most once every 16 ms", line
    1943). Faster than real time, many readings are discarded, so short
    display states could be missed. "Record every distinct state.display"
    could then fail at random.
  * The UI tests (lines 2091–2092) launch a real-time file source but tap
    buttons themselves. Nothing says how the taps line up with the audio,
    for example tapping G while the slack-G audio is still playing.
* **Fix:** describe the synchronisation. Options:
  * counting the samples the source has delivered;
  * a launch argument per scenario that holds the audio until a UI marker;
  * splitting scenarios into separate WAVs.

  Also say whether throttling is turned off in tests, or works on sample
  time.

### 9. Major: resuming after an interruption with shouldResume = false is unspecified

* **Where:** line 488 lists `interruptionEnded(shouldResume)`, and line 1723
  tests both values.
* **Issue:** neither the Technical Plan nor CUJ 6 says what happens when
  shouldResume is false. Does the app stay paused until it is next
  foregrounded? Is there a tap to resume?
* **Fix:** add the rule to `reduce`'s "Both modes" list and to CUJ 6.

### 10. Major: permission state on launch is confusing

* **Where:** `.appLaunched` returns `requestPermission` "if unknown" or
  `startAudio` "if it has been granted" (lines 1479–1480).
* **Issue:**
  * `TunerState.initial` is always `permissionUnknown`, nothing is saved
    between launches, and the `Listening` enum has no "granted" value.
  * `ReduceTests` covers "launch with permission … granted and denied" (line
    1716), and it isn't clear how that state could arise at launch.
* **Fix:** state that every launch asks the system, which answers
  immediately after the first time, and that granted maps to `.listening`.
  Or add an explicit granted or denied input to `appLaunched`.

### 11. Nit: "half the gap" is not 190

* **Where:** line 239: "more than about half the gap to its neighbour (190
  cents)".
* **Issue:** half of a 500-cent gap is 250, and half of the G–B gap is 200.
* **Fix:** "more than the match limit (190 cents), a little under half the
  gap to its neighbour".

### 12. Nit: the `Display` cases differ between sections

* **Where:** `.waiting` ("play a string") appears only at line 1440, never in
  the Technical Plan. "Paused" and "permission denied" are shown on the
  readout (lines 700–701, 1990–1991) but aren't `Display` cases. Presumably
  they come from `listening`.
* **Fix:** list the full `Display` enum in the Technical Plan, and say which
  readouts come from `listening` rather than `display`.

### 13. Nit: the overlay's "rule that fired" has no data path

* **Where:** lines 722 and 2015.
* **Issue:** neither `ReadingDebug` nor `Display` carries it.
* **Fix:** say where it comes from, or drop it.

### 14. Nit: some reset rules are left implicit

* **Issue:** it isn't stated whether `toggleGuided` from guided to auto, and
  `swipeNext` on high E, return `resetDetector`. Line 355 implies they should
  ("when the mode … changes").
* **Fix:** state it in the guided-mode rules.

### 15. Nit: the Mac package-test step is inconsistent

* **Where:**
  * Line 1172 says Stage 2 runs `swift test`, "the same suite as Linux". Run
    that way it includes the slow tests.
  * Line 1787 runs `scripts/test.sh`, which is the fast tier only.
  * Line 1183 says "both results" but lists three or four steps.
* **Fix:** make these agree.

### 16. Nit: the free signing period is assumed knowledge

* **Where:** CUJ 7 and G8.
* **Issue:** both assume the reader knows that free personal-team signing
  expires after 7 days. The document only says "weekly reinstall".
* **Fix:** state the 7-day limit once in G8.

### 17. Nit: some names are undefined or out of place

* "EGM" (line 2139, "Drafted with EGM") is never defined.
* Item 60 says to "Create, at finalisation" the very file being read, while
  the header says "Status: Proposed".
* `concepts_brief.md` has no path. The "round 1" and "round 2" review
  references depend on it.
* **Fix:** define or link EGM, mark item 60 as done or remove it, and give
  the brief's path.

### 18. Nit: wording and ordering

* Alternative A's reason, "Rejected by author: the brief chose this.", reads
  as if the brief's choice were the reason for rejection. Suggested
  rewording: "The brief chose this; the author reversed it during drafting
  because…".
* The alternative letters run A–Q, W, X, R, S, T2, T, U, V, which is hard to
  follow. Re-letter them in order.
* The `daysRemaining` signature differs between line 541 (`expiration:now:`)
  and line 1503 (epoch seconds). Use the same signature in both places.
* The VoiceOver examples differ: "A string, 4 cents flat" (line 713) and "G,
  4 cents flat" (line 1993). Use one format.
* Line 1123, "No file contains code in this document", is awkward.
  Suggested rewording: "This document contains signatures and pseudocode
  only, not code."

## Overlap with Stage 5

Some findings repeat Stage 5. Each will be fixed once:

* Finding 2 = IC-1.
* Findings 4, 6, 12 and part of 18 = ZO-1.
* Finding 7 = ZO-3.
* Finding 8's throttling part = ZO-2.
* Finding 17's ordering part = ZO-9.

New in this stage:

* finding 1, a wrong test signal;
* finding 3, the settled timing;
* finding 5, undefined "option" labels;
* finding 8, the test synchronisation;
* finding 9, shouldResume = false;
* finding 10, permission on launch;
* findings 11, 13, 14, 15 and 16.
