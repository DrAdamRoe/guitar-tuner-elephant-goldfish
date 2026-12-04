# Personal iPhone Guitar Tuner

* **Author:** Adam Roe
* **Date:** 2026-12-04

## Overview

A native SwiftUI iPhone app that tunes one acoustic guitar in standard tuning,
using the phone's built-in microphone in a quiet room. It is for one user (the
author) and is also a project for learning to build software with coding
agents. The reason for building it: existing tuner apps are more complicated
than this use needs.

How it behaves:

* The app opens and starts listening right away, assuming the low E string.
* Swiping moves to the next string. After the high E it wraps back to the low E
  for a second pass, because tightening the high strings can pull the low ones
  flat again.
* Tapping a string jumps straight to it.
* If the pitch is far from the string the app expects, it shows "not this
  string" instead of a large, misleading cents offset. It does not try to say
  which string was actually plucked.

How it is built:

* The pitch-detection code is a plain Swift package with no Apple-only
  imports. That way it can be built and unit-tested on the Linux cloud VM
  where agent development happens.
* A thin SwiftUI and microphone layer is built by the author on an Apple
  Silicon Mac. It is installed on the iPhone using Xcode's free personal
  signing.

Success means:

* Readings agree with a reference tuner to within ±2 cents on all six strings,
  on the author's iPhone in their room, measured after the note has settled.
* The author uses the app instead of their old tuner app.

A cent is 1/100 of a semitone. It is a frequency ratio, so ±2 cents is the
same relative accuracy on every string: ±0.10 Hz at low E (82.41 Hz) and
±0.38 Hz at high E (329.63 Hz).

## Analysis

Seven independent reviewers looked at the concept. None found anything that
makes it unworkable. They found one structural blocker and one serious
correctness risk that the author had not listed. Both are covered below.

### 1. Wrong-string false "in tune" (the main new risk)

The open strings in standard tuning are close to whole-number multiples of each
other:

* 4 × E2 = 329.64 Hz, about 0.05 cents from E4.
* 3 × E2 ≈ B3, about 2 cents apart.
* 3 × A2 ≈ E4, about 1.9 cents apart.

A repeating signal also repeats at whole multiples of its period. So a detector
that only searches near the expected string's period can find a strong match at
four periods of high E when it expects low E. The app starts out expecting low
E. If you pluck the high E at that point, it can read about 0 cents and show
"in tune" for the wrong string. Nothing on screen would show the error.

**Proposed fix: check first, then measure.**

1. **Check.** Run a full-range detection over about 70–400 Hz and take the
   *shortest* period that clearly matches. If that pitch is not within about
   1–2 semitones of the expected string, report "not this string".
2. **Measure.** Only if the check passes, measure precisely near the expected
   pitch and work out the cents offset.

Write the tests for this before writing the detector. There should be a
synthetic test for every (expected string, plucked string) pair, with a weak
fundamental and strong 2nd–4th harmonics. A wrong string must never read as in
tune.

### 2. The precision risk was stated for the wrong method

The earlier note said that measuring ±0.1 Hz at 82 Hz needs a long analysis
window. That limit applies to FFT, which sorts sound into fixed-width
frequency bins. At 48 kHz a 4096-sample FFT has bins about 11.7 Hz wide.

Time-domain methods (YIN, McLeod/MPM) work differently. They measure the
*period* of the wave, in samples. They then interpolate between samples with
a parabola fitted through the neighbouring values, so they need only a few
periods of audio, about 25–40 ms for low E.

With these methods the risks are different from what the concept assumed:

* **Low E:** the risk is octave errors, because the fundamental is weak on a
  phone mic. Resolution is not the problem.
* **High strings:** one sample of period is worth about 3 cents on E2 but about
  12 cents on E4. Interpolation between samples carries most of the accuracy
  there.

The concept also listed a trade-off between accuracy and responsiveness. With
this method it mostly goes away:

* A short window gives a rough reading within about 60 ms.
* Once the note has settled, taking the median over a short span gives the
  precise reading.
* A new pluck resets it.

### 3. The core/app boundary must be explicit (blocker)

Testing on Linux only works while the core imports nothing Apple-only: no
AVFoundation, SwiftUI, Combine, or Accelerate/vDSP. One convenient import
would silently end Linux testing. The boundary:

* **Input:** mono `[Float]` samples plus a sample rate passed in at run time.
  iPhones usually run at 48 kHz, so never hard-code 44.1 kHz. Accept chunks of
  any size; the microphone tap does not deliver the buffer size you ask for.
* **Output:** a plain value (frequency and confidence, or nothing), plus a pure
  function that turns (frequency, target string) into a display state.
* **Enforcement:** run `swift build` and `swift test` on Linux before every
  commit. Test at both 44.1 and 48 kHz with random chunk sizes.

Logic that would otherwise sit in the untestable SwiftUI layer should move into
the core as a pure state function, `(state, event) -> state`. That covers
string order, swipe and tap, wrap-around, silence, and settle detection. The
SwiftUI layer then only draws the state and sends events. Each manual Mac build
is a slow round trip, so the less logic lives there, the fewer of them you
need.

### 4. Synthetic test signals are not enough on their own

Generated test tones miss what the real phone microphone does:

* weak response below about 100 Hz,
* room sound,
* slightly out-of-tune overtones from string stiffness,
* the pitch drop just after the pluck,
* other strings ringing along.

Tests can pass on Linux while the phone fails. To close that gap:

* Add a debug button that saves the last 3 seconds of microphone audio to a
  WAV file, with the sample rate and the reference tuner's reading.
* Commit short recordings as test fixtures: each string in tune, sharp, flat,
  badly detuned, plucked when another string was expected, and silence.
* A small Linux command prints a frame-by-frame trace of a recording, so
  failures seen on the phone can be reproduced without it.
* Keep a small, realistic synthetic set alongside the recordings, and don't
  let it grow into its own project.

### 5. Display states and thresholds are undefined

"Far from the expected string" has no number. A new or slack string can be 1–3
semitones off, which is exactly when a tuner matters. A bare "not this string"
gives no hint which way to turn the peg. Reviewers proposed three zones:

* **Needle with cents:** near the target (somewhere between ±50 and ±100
  cents).
* **Direction only** ("tune up" / "tune down"): out to about ±200 cents. That
  is half of the smallest gap between strings, G3 to B3 at 400 cents.
* **Not this string:** beyond that.

Plus:

* A separate **no signal** state, when the input is quiet or unclear.
* A short hold of the last reading after the note fades.
* A separate **in tune** tolerance for the indicator. This is not the same
  number as the ±2-cent accuracy target.

### 6. The success test cannot yet be repeated

Several things are not pinned down:

* **The reference tuner.** Clip-ons are often off by 1–3 cents, which uses up
  the whole ±2-cent budget.
* **"Settled."** It has no numeric definition.
* **A4.** A4 = 440 Hz is not stated.
* **Precision on screen.** The normal display may not show enough to check ±2
  cents.

Proposed:

* A reference that is accurate to 0.5 cents or better and reads the same pluck
  at the same time.
* "Settled" defined as: ignore the first 200–300 ms after the pluck, then take
  the median over the next ~500 ms.
* Several trials per string.
* A debug readout showing Hz and cents to 0.1.
* A lab test: recorded and synthetic fixtures within ±0.5 cents.
* A latency target: a settled reading within 300–500 ms of the pluck.

### 7. iOS microphone setup is more than "measurement mode"

The app also needs:

* A microphone usage description in its settings file. Without it, iOS
  terminates the app the first time it touches the mic.
* A permission request, and a screen for when permission is denied.
* Handling for interruptions (calls, Siri) and a restart afterwards.
* Handling for route changes. Connecting AirPods switches to a low-quality
  headset mic with voice processing.
* Stopping in the background, and keeping the screen awake while tuning.

All of this belongs in one adapter that turns these conditions into events for
the core state function.

### 8. Toolchain and project file

* **Swift versions.** The Linux Swift version must match the Mac's Xcode closely
  enough. Swift 6 strict concurrency rejects passing raw audio buffers between
  threads, so the mic tap should copy samples into a plain array.
* **Toolchain on this VM.** The VM runs Debian 13. Check that an official Swift
  toolchain (swiftly or the Docker image) runs here before committing to the
  plan.
* **The Xcode project file.** It can't be edited safely from Linux. Create the
  app project once on the Mac, reference the core as a local package, and use
  folder-synchronized groups so new files don't require project-file edits.

### 9. Free signing works against the adoption goal

Apps signed this way stop launching after 7 days, so you need the Mac and Xcode
about once a week. That works against "use it instead of the old app".

* Accept this for v1 and keep the old app installed until the new one has
  passed the accuracy test through at least one 7-day cycle.
* Fix the bundle ID before the first device install.
* Tag each commit you install, so a known-good build can be rebuilt.
* If expiry becomes the reason you stop using the app, the fallback is the
  paid account, with 1-year signing.

### Ideal Final Result

The app already knows which string it expects. So the core never has to answer
"what note is this?", only "is this sound clearly at about the expected pitch,
and how far off?" That is one small plain-Swift function, tested on Linux, with
no library:

`verify(expected, samples, sampleRate) -> inTune(cents) | notThisString | noSignal`

The rest of the design supports that function:

* the check-then-measure detector,
* recorded fixtures, so detector work rarely needs the phone,
* a state function that keeps the UI layer thin.

### Author decisions after review (round 1)

* **Findings 1 and 2 accepted.** Detection checks first, then measures. The
  display has three zones (needle, direction only, not this string) plus a
  no-signal state. The exact thresholds are still open.
* **Pitch detector: written from scratch, not taken from a library.** The
  author may later publish the app on the App Store under a permissive open
  source licence (for example MIT or Apache-2.0). That rules out GPL code:
  aubio, TarsosDSP, and anything ported from them. The detector is written
  from the YIN paper. MIT-licensed code (Beethoven's Swift YIN,
  sevagh/pitch-detection) may be read for reference, with attribution if
  any code is adapted.
* **Answer to "why trust hand-written YIN?"** Use aubio as an outside
  *test oracle*, never as a dependency. A dev-only script runs Debian's
  `aubiopitch -p yin` command over the same synthetic and recorded fixtures,
  and the tests compare our readings with its readings. Running a GPL program
  as a tool doesn't make our code GPL, because none of its code is linked or
  shipped. The script and its outputs stay out of the app target.
* **The Mac can run tests, so add a Mac-run test target for the app layer:**
  the microphone adapter (permission, interruptions, route changes), plus one
  end-to-end test that feeds recorded WAV files through the iOS audio path.
  The detector and state logic stay in the Linux-tested core, so the agent can
  run those tests itself.
* **Possible later App Store release.** This isn't a v1 goal, but it shapes
  some v1 choices:
  * choose the licence now;
  * keep third-party code permissively licensed;
  * fix the bundle ID before the first device install.

  Publishing later needs the paid developer account, App Store privacy labels
  (the app collects no data), review, and basic accessibility (VoiceOver
  labels for the string row and readout).

## Goals vs. Non-Goals

* **In-Scope Goals:**
  * Standard tuning (E2 A2 D3 G3 B3 E4), A4 = 440 Hz, stored as one fixed
    ordered list of (name, frequency).
  * Acoustic guitar, iPhone built-in microphone, quiet room.
  * Opens listening on low E; swipe for next and previous string; wraps after
    high E for a second pass; tap any string to jump to it.
  * "Not this string" when the pitch is far from the expected string, plus
    needle and direction zones and a no-signal state.
  * Hand-written time-domain pitch detector (YIN or McLeod/MPM) in a plain Swift
    package, unit-tested on Linux.
  * A single SwiftUI screen; the mic layer handles permission, interruptions,
    route changes, and backgrounding.
  * Debug tools: capture to WAV, raw Hz/cents overlay.
  * Install with Xcode free personal signing.
  * Accuracy: within ±2 cents of a reference tuner after the note settles.
* **Out-of-Scope Non-Goals:**
  * Other tunings, tuning picker, A4 calibration setting.
  * Electric guitar, audio interfaces, clip-on input, noisy rooms.
  * Naming which string was actually plucked; following the player
    automatically.
  * Bass, 7-string, other instruments, chromatic mode.
  * Saving any state between launches.
  * TestFlight, App Store, paid developer account, AltStore/SideStore (for v1;
    App Store release is a possible later goal, see above).
  * Any GPL code in the app or ported into it.
  * Android, web, other users.
  * Mac or Simulator readings as evidence of accuracy.

## Alternatives Weighed

* **AudioKit pitch tap.** Rejected in review: the framework is large and
  Apple-only, so it can't be tested on Linux. It is an FFT-based tracker with
  no demonstrated ±2-cent accuracy at 82 Hz. It would move the most important
  logic into the layer the agent can't test.
* **Smaller Swift pitch libraries (e.g. Beethoven, Pitchy).** Rejected in
  review: probably unmaintained and tied to AVFoundation/Accelerate.
  Beethoven is MIT-licensed, so it's fine to read its YIN estimator and
  note/cents math for reference.
* **sevagh/pitch-detection (C++, MIT, YIN and MPM).** Not used as a
  dependency: its author supports only Linux, and calling C++ from Swift adds
  setup. Fine to read for reference.
* **aubio (C) as a linked dependency via a SwiftPM C target.** Considered
  after review. It is mature, has three YIN variants, and builds on Linux,
  macOS and iOS. Rejected by author: it is GPL-3.0, and the author may publish
  on the App Store under a permissive licence. Its code must not be ported
  either. It is kept only as an outside test oracle (the `aubiopitch`
  command, dev-only).
* **TarsosDSP (Java).** Rejected: GPL-3.0, and a Java library.
* **Apple SoundAnalysis or AVAudioUnitTimePitch.** Rejected in review: neither
  measures the fundamental frequency.
* **FFT peak picking or zero-padded FFT.** Rejected in review: can't reach
  ±2 cents at a usable response time, and tends to make octave errors when the
  fundamental is weak.
* **Searching only near the expected pitch, with a fallback.** Rejected in
  review: when a harmonic match is strong, the fallback never triggers, so
  wrong strings read as in tune (see Analysis 1).
* **Accelerate/vDSP in the core.** Rejected in review: it does not exist on
  Linux.
* **Chromatic tuner with automatic string detection.** Rejected by author: the
  fixed low-to-high order matches how they tune and avoids guessing which
  string was meant.
* **Standard-tuning-only with automatic string detection.** Rejected by author
  in favour of the fixed sequence with swipe and tap.
* **Automatic advance to the next string once in tune.** Rejected by author for
  v1 in favour of swipe. Review noted it as a possible later addition.
* **Naming the wrong string ("that's D, not A").** Rejected by author for v1:
  it needs reliable string identification. A vague "not this string" is
  cheaper.
* **TestFlight / paid Apple Developer account.** Rejected by author for v1 to
  avoid the $99/year cost; Xcode free signing instead.
* **AltStore/SideStore.** Deferred by author until after the app is refined.
* **Running the app in a macOS VM to tune.** Rejected: the VM's virtual sound
  device can resample and delay the audio, which skews readings. macOS on
  non-Apple hardware also breaks Apple's licence terms. The real iPhone is the
  only device whose readings count.
* **±2 percent accuracy.** Rejected by author after discussion: ±2% is about
  ±34 cents, which you can clearly hear. ±2 cents was kept.
* **Tuning model, settings screen, swappable detector framework.** Rejected in
  review as unneeded for v1.

## Key Decisions & Staging for Next Steps

**Decided:**

* Native Swift/SwiftUI; hand-written time-domain detector in a plain Swift core
  package, tested on Linux; thin iOS layer built on the author's Apple Silicon
  Mac.
* Detection checks first and then measures, so a wrong string can never read
  as in tune.
* The app opens on low E; swipe and tap control which string; wraps for a
  second pass.
* Installation via Xcode free signing; the old app stays installed until one
  full 7-day cycle passes.
* Three display zones plus no-signal (thresholds still open).
* No GPL code; permissive open source licence to be chosen before the first
  public commit. aubio's command-line tool is used only as a dev-time test
  oracle.
* A Mac-run test target covers the iOS audio adapter and an end-to-end WAV
  test; core tests run on Linux.
* Accuracy target: ±2 cents, measured after the note settles.

**Suggested milestones:**

1. Confirm a Swift toolchain on this Debian 13 VM; set up the core package and
   the Linux test loop.
2. Detector passes the synthetic and wrong-string tests on Linux.
3. Minimal iOS app on the iPhone showing raw Hz and cents, with WAV capture;
   record a fixture set.
4. Detector passes the recorded fixtures on Linux.
5. Interaction: string row, swipe, tap, zones, states.
6. Accuracy test against the reference tuner; daily use.

**Open questions for the author before `/egm-draft`:**

1. Zone thresholds: needle range, direction-only range, "not this string"
   boundary, and the "in tune" tolerance.
2. YIN or McLeod/MPM; window size (2048 or 4096 samples at 48 kHz) and hop.
3. Numeric definition of "settled"; latency target.
4. Which reference tuner, its accuracy, and how many trials per string.
5. Swipe directions; does back from low E wrap to high E; does a tap reset the
   pass; show the pass number?
6. Do WAV capture and the debug overlay go into the first iOS milestone?
7. Core shape: a state function plus detector, or only two pure functions?
8. UI work through SwiftUI Previews only, or also Mac/Simulator runs?
9. A macOS CI runner to compile the iOS target? It costs metered minutes on a
   private repo.
10. Pinned versions: Swift toolchain, Xcode, minimum iOS (17 suggested), and a
    permanent bundle ID.
11. Which built-in mic (bottom, front, back), or the system default?
12. Which licence: MIT or Apache-2.0? (Apache-2.0 adds an explicit patent
    grant; MIT is shorter.)
13. How closely must our detector agree with the `aubiopitch` oracle on the
    fixtures for a test to pass (e.g. ±0.5 cents on settled frames)?
