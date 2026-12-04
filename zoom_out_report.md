# Stage 5: Initial Zoom Out Review

* **Target:** `docs/designs/freeasinguitar.md` (full file, 2182 lines)
* **Date:** 2026-12-04
* **Reviewers:** `egm-zoom-out` (standard: zoom-out-standard) and
  `egm-inventive-catalyst` (Mode: REVIEW), run in parallel in fresh contexts
* **Extra context given to reviewers:** none

## Summary

Neither reviewer found a Blocker. The zoom-out reviewer confirmed that the
design addresses the root problem stated in the README. It also found that
the core split, the `AudioSource` seam and hand-writing YIN are each
justified, not speculative.

The findings fall into two groups:

* **Detector correctness (inventive catalyst).** Three trade-offs were
  accepted without being examined. Two of them can show a wrong string as
  close to in tune.
* **Simplicity and consistency (zoom-out).** The Technical Plan and the
  Implementation Plan describe the same interfaces twice, and they already
  disagree in about nine places. There is also extra machinery: reading
  throttling, the committed scenario WAVs, and a drop counter outside the
  stream.

| Severity | Count |
|---|---|
| Blocker | 0 |
| Major | 7 |
| Nit | 7 |

The main agent checked IC-2 numerically. 3 × 82.4069 Hz = 247.22 Hz, which is
+1.96 cents from B3. That is inside the ±3-cent in-tune tolerance.

## Inventive Catalyst findings

No false compromise was found in:

* the split into auto and guided mode;
* the pure core with a thin iOS layer;
* the `AudioSource` file seam.

The reviewer found five accepted trade-offs worth challenging.

### IC-1 (Major): The lock is set on the least reliable reading and never revisited

* **Where:**
  * `reduce`, auto-mode locking rule;
  * Non-Functional Requirements, Latency ("matched on the first rough
    reading");
  * `AnalysisActor` throttling;
  * `IdentificationTests` (file 31), which calls `matchString` on the
    *settled* reading.
* **Issue:** The lock comes from the first reading of a pluck. That reading
  is always `.rough`, taken during the attack: the attack glide, the
  strongest upper harmonics, and the most likely octave error. Later readings
  of the same pluck are never matched again, so a wrong lock lasts the whole
  note.
* **Why it matters:** G3 and G4 test `matchString` on settled readings, but
  the shipped path locks on rough ones. The goal suites can pass while the
  app locks to the wrong string.
* **Suggestion:**
  * A two-phase lock. The rough-reading lock is provisional and drawn as
    provisional. On the first `.settled` reading of the same pluck, match
    once more, then fix the lock.
  * Run G3, G4 and `LockTests` through `Detector` → `reduce`, not
    `matchString` directly.
* **Cost:** the highlighted string can change once, about 250 ms after a
  pluck. `Lock` gains a provisional/final flag, and `ReduceTests` gains one
  more state.

### IC-2 (Major): The octave check only covers 2×, but the doc's own worst case is 3×

* **Where:**
  * Detector step 4;
  * `YIN.swift` `octaveCheck` (file 11), which returns only `2 × lag`;
  * `OctaveErrorTests` (file 32), which names the E2→B3 case.
* **Issue:** Problem 1 says the 3rd harmonic of low E can be stronger than
  the fundamental. 3 × E2 = 247.22 Hz is +1.96 cents from B3, which is inside
  the needle zone and inside the in-tune mark.
  * A 2× check from 247 Hz moves to 123.6 Hz. That is 202 cents above A2, so
    it reads `.unclear`, and it escapes the needle zone only by chance.
  * E2 read as E4 needs two halvings, and the doc doesn't say the check is
    repeated.
* **Suggestion:** Check every whole-number multiple of the lag, kL for
  k ≥ 2 with kL within the search range (k = 2, 3, 4 covers 65–400 Hz). Use
  the same "clearly deeper" rule, and pick the smallest k that qualifies. Add
  a YIN unit test where the 3rd harmonic is strongest.
* **Cost:** more chances of a false downward switch, for example a clean B3
  with a low E ringing along. `octaveCheckMargin` needs tuning against more
  cases. The debug flag becomes "subharmonic k" instead of true/false.

### IC-3 (Major): One constant serves two unrelated limits, so slack strings in guided mode get no direction

* **Where:**
  * `classify` ("…are one constant");
  * CUJ 3 ("'not this string' until it is within ±190 cents of G3");
  * `limitCents`.
* **Issue:** The two modes need different limits:
  * Auto mode needs a limit below 200 cents because of the 400-cent gap
    between G and B. This is a real geometric limit.
  * Guided mode never compares against a neighbouring string. Its limit only
    decides when to stop giving direction.

  Because they share one constant, a newly fitted string, often far more
  than 190 cents slack, shows "not this string" while the author is plucking
  the very string they selected. This is the case guided mode exists for.
* **Suggestion:**
  * Split the constant into `matchLimitCents` (auto mode, below 200) and
    `guidedDirectionLimitCents` (tuned separately).
  * Beyond the guided limit, still show direction, for example "far below G"
    or "Not this string ↑".
* **Cost:**
  * One more constant to tune.
  * G5 has to be restated so that a direction hint isn't counted as "tune
    up" or "tune down".
  * A wider guided limit could give misleading direction when a neighbouring
    string is itself badly detuned towards the target.

### IC-4 (Nit): The Mac stage is triggered and reported by hand

* **Where:**
  * Problem 4;
  * the Linux → Mac → iPhone workflow, Stage 2;
  * `mac-check.sh` step 6.
* **Issue:** Everything in the Mac stage is scripted except starting it and
  reporting the result. Committing `mac-check.log` also puts test output into
  the code history, on a branch both machines push to.
* **Suggestion:**
  * Run `mac-check.sh` automatically on a push, with a self-hosted runner or
    a launchd job that polls.
  * Publish the result outside the code history, for example as a commit
    status or on a results branch.
* **Cost:** the Mac must be on. Code the agent pushes would run on the
  author's Mac with no person in between, which is a security consideration.
  The runner needs maintenance.

### IC-5 (Nit): `pluckID` can restart without `reduce` knowing

* **Where:**
  * Detector (does `reset()` keep `pluckID`?);
  * `AnalysisActor`, which recreates the detector on a sample-rate change;
  * the locking rule, keyed on `(string, pluckID)`.
* **Issue:** If a reset or a recreation restarts the counter, a later pluck
  can reuse the locked ID. It would then be classified against the old string
  instead of being matched again.
* **Suggestion:** Make `pluckID` keep increasing across resets and
  recreation, or have any reset send an event that releases the lock. Add a
  `PipelineTests` case: lock, force a drop, then pluck again.

## Zoom-out findings

The context-sufficiency check passed. No existing code is being reinvented,
because the repository has none yet.

### ZO-1 (Major): The Technical Plan and the Implementation Plan duplicate interfaces, and already disagree

* **Where:** the Technical Plan's sections on the Detector, `Reading`,
  `classify`, the SystemEvent mapping, Expiry, `AnalysisActor`, the diagram
  and Constants, against files 12, 13, 15, 18, 19, 44 and 47.
* **Contradictions found:**
  * `Reading.hz: Double` vs `hz: Double?`. The Technical Plan can't represent
    "no signal".
  * `classify(hz:target:)` vs `classify(hz:target:settled:)`.
  * `daysRemaining(expiration:now:)` vs
    `daysRemaining(expirationEpochSeconds:nowEpochSeconds:)`.
  * The route-change mapping takes the new rate vs
    `newSampleRate:oldSampleRate: -> Event?`.
  * `AnalysisActor.capture() -> CaptureFile`, which writes the WAV, vs
    `captureSnapshot()`, with the writing done in `CaptureExporter`.
  * The diagram sends system events through the stream; the text and file 44
    send them through a callback.
  * `.chunk(samples, sampleRate)` vs `.chunk(samples, sampleRate, hostTime)`.
  * `.waiting` is missing from the Technical Plan.
  * The Constants list appears twice.
* **Why it matters:** the agent implements from this document. Two sources
  of truth will drift further with every retuning.
* **Suggestion:** keep the Technical Plan at the level of components, data
  flow and behaviour. Move exact signatures and constant values to the
  Implementation Plan only, then fix each contradiction in one place.

### ZO-2 (Major): Reading throttling is a premature optimisation

* **Where:** `AnalysisActor` throttling (file 47) and its `PipelineTests`
  case.
* **Issue:** `Detector.process` already returns one reading per chunk.
  At 1024 samples or more per chunk, that is at most about 47 readings per
  second, which is under the 60 per second cap. The throttle adds a second
  merging rule with an exception (never drop a new `pluckID`) that interacts
  with the lock.
* **Suggestion:** remove the throttle and its test. Add it back only if the
  overlay shows the main thread under pressure.

### ZO-3 (Major): The dropped-chunk counter travels outside the ordered stream

* **Where:** the AudioMessage stream section, and files 44, 45, 47 and 57.
* **Issue:** the counter lives in `AudioInput`, `AnalysisActor` reads it,
  and the `AudioSource` protocol doesn't expose it. `FileAudioSource` and the
  tests can't cause or observe a drop through the seam, and the actor can see
  a gap out of order with the chunks.
* **Suggestion:** carry the gap in the stream itself, as an
  `AudioMessage.gap` sent after a dropped chunk, or as a flag on the next
  chunk. Derive the overlay's drop count from those messages.

### ZO-4 (Major): The committed scenario-WAV pipeline is heavier than the integration tests need

* **Where:** files 23, 24, 38, 40 and 41 (step 7), and files 56 and 57.
* **Issue:** `FreeAsInGuitarTests` already links `TunerTestSupport`. So
  `PipelineTests` could render scenarios in memory and drop several things:
  * the WAVs;
  * `scenarios.json`;
  * the `Codable` requirement. This one doesn't work as specified anyway:
    tuples and core `Event` values can't be encoded as written;
  * the drift check and `make-test-audio.sh`.

  Only the UI tests, which run in a separate process, need files in the app
  bundle. The test-audio folder also ships in Release builds.
* **Suggestion:**
  * Render scenarios in memory for `PipelineTests`.
  * Commit WAVs only for the few UI-test scenarios, with their expected
    labels written into `CUJUITests`.
  * Leave the folder out of Release builds, or accept that it ships.

### ZO-5 (Nit): Committing from the Mac adds churn and merge risk

* **Where:** committing `mac-check.log`; `tag-device-build.sh` committing
  `BuildInfo.swift`.
* **Suggestion:**
  * Gitignore the log and paste its end into the chat, or use a separate
    results branch.
  * Generate `BuildInfo` into a gitignored file instead of committing it.

### ZO-6 (Nit): The `RingBuffer` "never allocates" claim isn't met elsewhere

* **Where:** files 10, 11 and 47.
* **Issue:** the YIN functions allocate new arrays on every hop. The 5 s
  capture buffer is a second ring buffer, because `RingBuffer` is internal to
  the core.
* **Suggestion:** drop the no-allocation requirement, since the performance
  test is the real guard, or apply it everywhere. Make `RingBuffer` public and
  reuse it for the capture buffer.

### ZO-7 (Nit): The SystemEvent mirror enums contain almost no logic

* **Where:** the SystemEvent mapping section and file 18.
* **Issue:** the mapping for interruptions is one-to-one. Only the check for
  whether the sample rate really changed carries any logic.
* **Suggestion:** build the interruption events directly in `AudioInput`.
  Keep one small pure function, or `reduce`, for the sample-rate decision.

### ZO-8 (Nit): The pre-commit hook runs the release-build tier on frequent commits

* **Where:** the test strategy and `pre-commit` (file 40).
* **Issue:** detector files are where most of the work in milestones 2 and 4
  happens. A release build on each of those commits slows the main loop, and
  the list of trigger file names has to be kept in sync with the code.
* **Suggestion:**
  * The hook runs the import check and the fast tier only.
  * Run `--full` at the end of each milestone and before pushing detector
    work.
  * If the conditional hook is kept, trigger on the `Sources/TunerCore/`
    directory instead of a list of file names.

### ZO-9 (Nit): Document upkeep

* "Status: Proposed".
* File 60 is this document and is listed as "Create, at finalisation".
* The alternatives are lettered out of order (Q, W, X, R, S, T2, T, U, V).
* "No file contains code in this document" sits next to pseudocode. Reword
  it to "no implementation code; signatures and pseudocode only".

## Checked, no finding

* Focus on the root problem and fit with the README: one screen, fixed
  tuning, no settings.
* A framework-free `TunerCore`, justified by the Linux agent (Problem 4).
* The `AudioSource` seam, which has two real users: the microphone and the
  tests.
* The pitch-detection alternatives, and the choice of hand-written YIN.
* The level of detail in the Implementation Plan. The problem is the
  duplication in the Technical Plan (ZO-1).
* The weekly reinstall, deferring recordings, `.bufferingNewest(16)` with
  drop-and-reset, and the fixed 500 ms settle median. The doc records each of
  these as a decision.
