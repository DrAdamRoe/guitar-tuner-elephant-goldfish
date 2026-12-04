# Personal iPhone Guitar Tuner

* **Author:** Adam Roe
* **Date:** 2026-12-04

## Overview

A native SwiftUI iPhone app that tunes one acoustic guitar to standard tuning,
using the phone's built-in microphone in a quiet room. It is for one user, the
author. It is also a project for learning to build software with coding
agents. The reason to build it: existing tuner apps are more complicated than
this needs. The app may later go on the App Store under the MIT licence.

What the app does:

* It opens on the low E string and starts listening right away.
* Swipe left for the next string, swipe right for the previous one. Both
  directions wrap around: after the high E comes the low E again, which allows
  a second pass, since tightening the high strings can pull the low ones flat.
* Tap a string to jump straight to it.
* If the note is near the expected string, the app shows a needle with the
  offset in cents. A cent is 1/100 of a semitone.
* If the note is further off, the app shows "tune up" or "tune down".
* If the note is far from the expected string, the app shows "not this
  string". It doesn't try to say which string was plucked.
* When nothing clear is heard, the app shows "no signal".

How the app is built:

* The pitch detector and all the app's logic live in a plain Swift package that
  imports nothing from Apple. The coding agent builds and tests that package on
  a Linux cloud VM.
* A thin SwiftUI and microphone layer is built on the author's Apple Silicon
  Mac. It is installed on the iPhone with Xcode's free personal signing.

Success criteria: see "Goals" below.

## Analysis

Two rounds of review by seven independent reviewers found nothing that makes
the concept unworkable. The main technical points follow.

### 1. A wrong string can read as "in tune" unless the detector checks first

Open strings in standard tuning are near-whole-number multiples of each other:

* E4 is exactly 4 × E2 in equal temperament.
* 3 × E2 is about 2 cents from B3.
* 3 × A2 is about 2 cents from E4.

A repeating wave also matches itself at 2, 3 and 4 times its period. So a
detector that searches only near the expected pitch can lock onto the wrong
string. Expecting low E and plucking high E would show "in tune". The reverse
can happen too: expecting high E and plucking A or low E, the detector can
lock onto their overtone.

**Design:** check first, then measure.

1. **Check:** run detection across the whole range, about 65–400 Hz. 65 Hz
   leaves room for a low E tuned three semitones flat. Take the *shortest*
   period that clearly matches.
2. **Decide the zone:** if that pitch is outside the "not this string" limit,
   report "not this string".
3. **Measure:** otherwise, measure precisely and compute cents.

The detector can't guarantee the wrong string never reads "in tune". The test
suite makes it a requirement instead. There is one test for every (expected
string, plucked string) pair, 36 in all, using synthetic signals with a weak
fundamental and strong 2nd–4th harmonics. The overtone-lock cases above get
their own tests. A wrong string must never land in the needle zone. These
tests are written before the detector.

### 2. Why YIN

YIN (de Cheveigné & Kawahara, 2002) measures the *period* of the wave. It
compares the signal with a shifted copy of itself and finds the shift where
they match. Pitch is then the sample rate divided by that shift.

* Its rule of taking the *first* match below a threshold is the "shortest
  period" check from section 1.
* Interpolating between samples makes ±2 cents possible on the high strings. At
  48 kHz, one whole sample is worth about 3 cents on E2 and about 12 cents on
  E4.
* It needs only a few periods of audio (25–40 ms for low E). A rough reading
  can appear quickly, and a precise reading comes once the note has settled.
* It's plain arithmetic, so it runs on Linux.
* The paper is clear enough to write it from scratch in about 150 lines.

An FFT-based detector, which sorts sound into fixed frequency bins, would
need seconds of audio to reach this precision. It also makes octave errors
more often on a weak low E.

The McLeod Pitch Method (MPM) is a close alternative. YIN was chosen because
its threshold rule matches the check in section 1.

### 3. Hand-written YIN, no GPL code

The app may go on the App Store under MIT, so no GPL code can be in it or be
ported into it. That rules out aubio and TarsosDSP as dependencies or sources.

* The detector is written from the YIN paper.
* MIT-licensed code may be read for reference: Beethoven's Swift YIN and
  sevagh/pitch-detection. If any code is adapted from them, it is credited in
  `THIRD_PARTY_NOTICES`.
* **Clean-room rule:** aubio's source code must not be read. Only its
  command-line tool and its documentation may be used. See section 6.

### 4. The core/app boundary

Linux testing only works if the core never imports Apple-only frameworks. One
convenient import would quietly break it.

* The core library imports nothing, not even Foundation. Test-support and
  command-line targets may import Foundation for file reading and writing.
* Input: mono `[Float]` samples in chunks of any size, plus a sample rate given
  at run time. iPhones usually run at 48 kHz, so 44.1 kHz is never assumed.
* A git pre-commit hook on both machines runs the Linux tests and blocks
  disallowed imports in the core: AVFoundation, AVFAudio, SwiftUI, UIKit,
  Combine, Accelerate, os, Foundation.

**Core API, in three pieces:**

1. `Detector(sampleRate:)`, a streaming detector:
   `process(chunk:expected:) -> Reading?`. It keeps its own buffer, tracks
   settling, and resets on a new pluck.
2. `classify(reading, target) -> needle(cents) | tuneUp | tuneDown |
   notThisString | noSignal`, a pure function.
3. `reduce(State, Event) -> State`, a pure function. Its events are
   `swipeNext`, `swipePrevious`, `tap(string)`, `reading`, `silence`,
   `interruptionBegan`, `interruptionEnded(shouldResume)`,
   `sampleRateChanged`, `permissionDenied`, `backgrounded`, `foregrounded`.

The only navigation state is the index of the current string. The SwiftUI
layer draws the state and sends events, and nothing else. Every manual Mac
build is a slow round trip, so as much logic as possible stays in the core.

### 5. Ground truth: what each kind of test file can prove

A real pluck recorded on the phone has no known true pitch, so test files are
grouped by where their truth comes from:

| Kind | Truth | What the tests check |
|---|---|---|
| **A. Synthetic**, generated in code | Exact frequency | Within ±0.5 cents of truth |
| **B. Generated tones captured on the iPhone** (from the criterion-1 runs) | The frequency the tone was generated at | Within ±1 cent of truth |
| **C. Real guitar plucks captured on the iPhone** | Labelled by category only: in tune, sharp, flat, badly off, wrong string, silence | Correct zone and state, not cents |

**Further checks that need no truth at all:**

* Resample a real pluck by an exact ratio. Speeding it up by 1.001156 raises it
  by 2.00 cents, so the reading must shift by exactly that amount.
* The same signal must give the same result:
  * at 44.1 and 48 kHz,
  * for any chunk size (chosen with a seeded random generator),
  * at any loudness.

Synthetic signals include:

* a fundamental 10–20 dB weaker than the 2nd and 3rd harmonics;
* a case with the fundamental missing;
* slightly out-of-tune overtones, as string stiffness causes;
* decay;
* a short sharp glide at the attack;
* noise.

The synthetic generator should stay small.

### 6. aubio as a test oracle

The detector is written from scratch. To catch gross mistakes, Debian's
`aubiopitch` command is used as an outside reference.

* `scripts/oracle.sh` runs it once per test file and commits the output as
  golden files, for example `Fixtures/oracle/<name>.aubio.txt`. Each file has
  a header recording the aubio version (0.4.9) and every flag used.
* `swift test` only reads the golden files. It never runs aubio, so the tests
  also work on the Mac.
* Flags are pinned: `-p yin` (not `yinfft`), Hz output (cents are computed in
  our code), `-r 0` so files keep their own sample rate, and explicit `-B`
  buffer, `-H` hop, `-l` tolerance and `-s` silence values. Silent frames
  output 0 and are dropped.
* Comparison: one settled median per file, not frame by frame. The two must
  agree on octave and zone, and their medians must be within about ±2 cents.
* aubio is not the truth. Kinds A and B in section 5 are. When the two
  detectors disagree, a person decides which is wrong.

Running a GPL program as a tool and committing its numeric output doesn't make
our code GPL.

### 7. Numbers that get tuned later

Detector and display values can only be set well from real recordings. They
are written as **named constants with provisional starting values**, all in one
file in the core. Tests refer to the names, never to literal numbers. The
wrong-string tests check only "never needle", so re-tuning the values can't
break them.

| Constant | Starting value | Tuned in |
|---|---|---|
| Analysis window | 2048 samples (about 43 ms at 48 kHz) | Milestone 4 |
| Hop (step between windows) | 256 samples | Milestone 4 |
| YIN threshold | 0.15 | Milestone 4 |
| Check range | 65–400 Hz | Milestone 4 |
| Settled rule | skip 250 ms after the pluck, then median of the next 500 ms | Milestone 4 |
| Needle zone | ±50 cents | Milestone 5 |
| Direction zone and "not this string" limit (one constant) | ±200 cents; must stay below 200, set by the 400-cent G–B gap | Milestone 5 |
| In-tune indicator | ±3 cents | Milestone 5 |

There are two latency targets, measured in milestone 3 and tuned in
milestone 4:

* time to the first rough reading;
* time to the settled reading. With the starting settled rule this is about
  750 ms.

The microphone tap may deliver audio in chunks of about 100 ms, so the actual
delivery interval is measured in milestone 3 before any latency target is set.

### 8. iOS microphone setup

* Session category `.record`, mode `.measurement`, no Bluetooth input
  option. With that setup, AirPods can't take over as the input.
  Route-change handling then reduces to "the sample rate changed": the core
  resets its buffers.
* `NSMicrophoneUsageDescription` in Info.plist. Without it, iOS terminates the
  app the first time it uses the mic.
* Permission comes from `AVAudioApplication.requestRecordPermission` (iOS 17),
  with a screen for when permission is denied.
* Interruptions such as calls and Siri, and moving to the background, become
  core events.
* The screen stays awake while the app is listening.
* **Swift 6 rule:** new Xcode projects can make everything main-actor by
  default. The tap closure has to be built in a `nonisolated` function. It
  copies the audio into a `[Float]` and passes the copy on. Otherwise Swift 6
  can crash the app at run time.

### 9. The app layer is checked by hand, not by a Mac test target

AVAudioSession doesn't exist on native macOS. An iOS app's tests run either in
the Simulator, which can't produce real interruptions or route changes, or on
the device. So the planned Mac-run test target can't work as described. It
also contradicted the "no Simulator" default. Instead:

* The mapping from iOS notifications to core events is pure code in the core
  and is tested on Linux.
* Each tagged install on the iPhone goes through a manual checklist:
  * deny the mic permission, then allow it;
  * take a call in the middle of tuning;
  * connect and disconnect AirPods;
  * send the app to the background and bring it back;
  * check that the expiry countdown is shown.
* Splitting out a small package for audio-buffer conversion, tested with
  `swift test` on the Mac, is possible later if conversion bugs show up.

### 10. Free signing and the weekly expiry

Apps signed this way stop launching after 7 days. The risk is that one day
the app won't open when the author picks up the guitar, and the old app wins.

* The app shows "build expires in N days". The count comes from a build
  timestamp compiled into the app.
* The weekly re-sign is the release rhythm. Only tagged commits get installed
  (`device-YYYYMMDD`).
* Wireless debugging is turned on, so reinstalling doesn't need a cable.
* The old app stays installed until criterion 2 has passed.
* The fallback, if expiry becomes the reason the app goes unused, is the paid
  account with 1-year signing.

### Ideal Final Result

The app already knows which string to expect. So the core only answers "is
this sound clearly near the expected pitch, and how far off is it?" It never
has to answer "what note is this?" That is a small, Linux-tested core, with
no library and no Apple code. Real phone recordings make it possible to fix
most detector problems without touching the phone.

## Goals vs. Non-Goals

* **In-Scope Goals:**
  * Standard tuning, A4 = 440 Hz, with string targets stored as one fixed list:
    E2 82.4069, A2 110.0000, D3 146.8324, G3 195.9977, B3 246.9417,
    E4 329.6276 Hz.
  * Acoustic guitar, iPhone built-in mic, quiet room.
  * The interaction described in the Overview: start on low E, swipe both
    ways with wrap-around, tap to jump.
  * The display states: needle, tune up/down, not this string, no signal. A
    short hold of the last reading after the note fades.
  * A hand-written YIN detector in a dependency-free Swift core, tested on
    Linux.
  * One SwiftUI screen, with UI work done in SwiftUI Previews using a fake
    audio source.
  * Debug tools in the first iPhone build:
    * a WAV capture button;
    * an overlay showing Hz and cents to 0.1, the check step's candidate pitch
      and confidence, the zone rule that fired, and the build tag.
  * Install with Xcode free personal signing, and show the expiry countdown.
  * MIT licence. Third-party code only under permissive licences.
  * **Success criterion 1 (engineering test for accuracy):**
    * Generate tones on the Linux VM at the six exact target frequencies: a
      sine plus a harmonic-rich pluck tone for each.
    * Play them with `afplay` from the Mac at about 30 cm, 5 trials per tone.
    * Pass: every settled median within ±2 cents.
    * The captures are kept as kind-B test files.
  * **Success criterion 2 (real use, the deciding criterion):**
    * After tuning with the app, the guitar sounds in tune to the author.
    * Checks by ear use octaves and unisons only: the 12th-fret harmonic
      against the fretted 12th, and the 5th-fret harmonic of low E against
      open high E. Fretted unisons are a rough check only, because frets and
      finger pressure add error.
    * The 7th-fret and 5th-fret harmonic method is *not* used. It tunes pure
      fourths and fifths, which differ from equal temperament by about 2 cents
      per string pair. A correct app would fail it.
    * Pass: the app is used for every tuning across 7 days, including one
      re-install.
* **Out-of-Scope Non-Goals:**
  * Other tunings, a tuning picker, A4 calibration.
  * Electric guitar, audio interfaces, clip-on input, noisy rooms.
  * Naming which string was plucked; following the player automatically;
    auto-advance.
  * Bass, 7-string, other instruments, chromatic mode.
  * Saving state between launches (debug captures excepted).
  * TestFlight, App Store, paid account, AltStore/SideStore in v1. App Store
    release is a possible later goal.
  * Android, web, other users.
  * Mac or Simulator pitch readings as evidence. The Mac is only a tone source.
  * Any GPL code in the app, or ported into it.

## Alternatives Weighed

* **aubio as a linked C dependency.** Mature, with three YIN variants, and it
  builds on Linux, macOS and iOS. Rejected by author: it's GPL-3.0, and the app
  may go on the App Store under MIT. It is kept only as a dev-time test
  oracle.
* **AudioKit pitch tap.** Rejected in review: a large, Apple-only framework
  that can't be tested on Linux, with an FFT-based tracker and no shown
  ±2-cent accuracy at 82 Hz.
* **Beethoven, Pitchy, and other small Swift libraries.** Rejected in review:
  likely unmaintained and tied to Apple audio frameworks. Beethoven (MIT) may
  be read for reference.
* **sevagh/pitch-detection (C++, MIT).** Not used as a dependency: its author
  supports Linux only, and calling C++ from Swift adds setup. May be read for
  reference.
* **TarsosDSP.** Rejected: GPL-3.0 and Java.
* **Apple SoundAnalysis / AVAudioUnitTimePitch.** Rejected: neither measures
  the fundamental frequency.
* **FFT peak picking.** Rejected in review: too slow for ±2 cents, and prone to
  octave errors on a weak low E.
* **Searching only near the expected pitch, with a fallback.** Rejected in
  review: a strong overtone match never triggers the fallback (Analysis 1).
* **McLeod Pitch Method (MPM).** Not chosen: YIN's threshold rule matches the
  check step directly.
* **Chromatic tuner or automatic string detection.** Rejected by author: a
  fixed low-to-high order matches how they tune.
* **Auto-advance once in tune.** Rejected by author for v1 in favour of swipe.
* **Naming the wrong string ("that's D, not A").** Rejected by author for v1:
  it needs reliable string identification.
* **A reference tuner (clip-on or strobe) as ground truth.** Rejected by author
  in favour of ears. Generated test tones give the objective accuracy check
  instead.
* **The 5th/7th-fret harmonic method for checking by ear.** Rejected in review:
  it disagrees with a correct equal-temperament tuner by about 2 cents per
  string pair.
* **±2 percent accuracy.** Rejected by author: that's about ±34 cents, which
  you can clearly hear.
* **A Mac-run test target for the iOS audio layer.** Rejected in review:
  AVAudioSession doesn't exist on macOS, and the Simulator can't simulate
  interruptions. Replaced by pure event mapping in the core plus a manual
  checklist on the phone.
* **Running aubio inside `swift test`.** Rejected in review: the tests would
  break on any machine without aubio. Golden files are used instead.
* **TestFlight / paid developer account in v1.** Rejected by author to avoid
  the $99/year cost.
* **AltStore/SideStore.** Deferred by author.
* **Running the app in a macOS VM to tune.** Rejected: the virtual sound
  device can resample and delay audio, and macOS on non-Apple hardware breaks
  Apple's licence terms.
* **Tuning model, settings screen, swappable detector framework.** Rejected in
  review as unneeded for v1.

## Key Decisions & Staging for Next Steps

### Decided

* Native Swift/SwiftUI. Hand-written YIN in a core package that imports
  nothing, tested on Linux. Thin iOS layer built on the Mac.
* Check first, then measure, backed by the 36-pair wrong-string test suite.
* Core API: streaming detector, `classify`, `reduce` (Analysis 4).
* Test files in three kinds by source of truth (Analysis 5). aubio golden
  files catch gross errors only (Analysis 6).
* Tunable values are named constants with starting values (Analysis 7).
* No Mac-run test target. Event mapping lives in the core, plus a manual
  checklist on the phone (Analysis 9).
* MIT licence. No GPL code. Clean-room rule for aubio's source.
* Minimum iOS 17. Default built-in mic unless recordings show a problem.
* Install with Xcode free signing, tagged builds, an expiry countdown, and the
  old app kept until criterion 2 passes.

### Decided by default (revisit if wrong in use)

* Swipe left = next, swipe right = previous, both wrap. No pass counter.
* UI work in SwiftUI Previews with a fake audio source. No Simulator runs.
* No macOS CI for now.
* swift-testing for tests, with a seeded random number generator.
* Capture format: mono float32 WAV at the device's sample rate, 5 seconds,
  with a JSON sidecar file holding:
  * schema version,
  * expected string,
  * string plucked,
  * kind (A/B/C),
  * true Hz if known,
  * device model and iOS version,
  * sample rate and route,
  * session category and mode,
  * app commit.
* Files are named like `E2_expected-A2_plucked_flat_01.wav`. They're
  committed in plain git (no LFS), capped at 50 MB total.
* Phone-to-VM route: share sheet → AirDrop to the Mac → commit and push → pull
  on the VM.
* One dev tool, `tuner-trace`, prints a per-frame trace. Its fields match the
  debug overlay.

### Repo layout

```
Package.swift              # TunerCore package at the repo root
Sources/TunerCore/         # library; imports nothing
Sources/TunerTestSupport/  # WAV reader/writer, signal generator, seeded RNG
Sources/tuner-trace/       # dev CLI: frame-by-frame trace of a WAV
Sources/tuner-synth/       # dev CLI: writes synthetic/test-tone WAVs
Tests/TunerCoreTests/
Fixtures/                  # WAVs + JSON sidecars; Fixtures/oracle/ golden files
scripts/                   # test.sh, oracle.sh, pre-commit hook
App/                       # Xcode project, created once on the Mac
LICENSE                    # MIT
THIRD_PARTY_NOTICES
.gitignore
```

The Xcode project references the package by relative path and uses
folder-synchronized groups (Xcode 16 or later), so new files don't need edits
to the project file.

### Environment facts

* VM: Debian 13 (trixie), x86_64. No Swift, swiftly or Docker installed yet.
* `aubio-tools` 0.4.9 is available from Debian's package archive.
* Linux Swift must never be newer than the Mac's Xcode Swift.
* Toolchain install order:
  1. Check whether swift.org now lists Debian 13.
  2. swiftly or the Debian 12 build, which usually works on trixie for build
     and test.
  3. Podman with the official `swift:<version>-bookworm` image.
  4. Docker.

  Last resort: core tests run on the Mac and the author relays the results.

### Milestones

1. **Toolchain and skeleton.** Pin the Swift version from the Mac's Xcode
   (`.swift-version`, `swift-tools-version`, Swift 6 language mode). Install
   it on the VM. Add the package skeleton, LICENSE, THIRD_PARTY_NOTICES,
   .gitignore, `scripts/test.sh` and the pre-commit hook. Done when
   `swift build` and `swift test` pass with one test.
2. **Detector on synthetic signals.** The wrong-string suite is written first.
   Then YIN, the check step, the settled rule and kind-A tests, using the
   starting constants.
3. **First iPhone build.** Show raw Hz and cents with WAV capture and the debug
   overlay. Device checklist:
   * Developer Mode on (needs a reboot);
   * trust the developer certificate;
   * the free account's limit of about 10 new app IDs per week and 3 apps per
     device;
   * the Xcode version supports the phone's iOS version.

   Measure the tap's chunk interval. Record kind-B and kind-C files and
   generate the aubio golden files.
4. **Detector on real recordings.** Tune the detector constants. Kinds B and C
   pass, and aubio agrees.
5. **Interaction.** String row, swipe, tap, zones, the display states, the
   expiry countdown, VoiceOver labels. Tune the display constants.
6. **Acceptance.** Criterion 1 on the iPhone, then criterion 2 over 7 days.

### Author answers (round 3)

* **VM permissions:** the agent may use `sudo` on the VM only to install the
  Swift toolchain, `aubio-tools`, and Podman or Docker if needed. Anything else
  needs asking first.
* **Bundle ID:** `io.github.dradamroe.elephant-goldfish-guitar-tuner.dev`
  while on free signing. The author doesn't own dradamroe.com. The `.dev`
  suffix keeps the plain ID free for a possible paid-account or App Store
  build later.
* **Display name:** FreeAsInGuitar.
* **aubio:** automatic gross-error check against committed golden files, as
  in Analysis 6.
* **What success means:** the author plays only on their own. If the guitar
  sounds in tune to them, that's good enough. Criterion 2 (real use, by ear)
  is the success criterion. Criterion 1 (generated tones, ±2 cents) stays as
  an engineering test, because it is cheap and catches detector bugs that ears
  might not. A shared offset across all six strings is inaudible when playing
  alone. A detector error that differs from string to string is not.

### Open questions for the author

1. **The iPhone's iOS version.** Known so far from the Mac: **Xcode 27.2
   (build 27B52)** with **Apple Swift 6.4.2** (swift-driver 1.168.6, macOS
   27.2, arm64). Milestone 1 pins Linux Swift to 6.4.2 (`.swift-version`,
   `swift-tools-version:6.4`, Swift 6 language mode). Xcode 27.2 is well past
   the Xcode 16 that folder-synchronized groups need. Still needed before
   milestone 3: the iPhone's iOS version, to confirm Xcode 27.2 can install to
   it (Settings → General → About).
