# FreeAsInGuitar: a minimal iPhone guitar tuner

*   **Author:** Adam Roe
*   **Status:** Draft
*   **Date:** 2026-12-04

--------------------------------------------------------------------------------

## Overview

FreeAsInGuitar is a native SwiftUI iPhone app. It tunes one acoustic guitar to
standard tuning (E2 A2 D3 G3 B3 E4, with A4 = 440 Hz), using the phone's
built-in microphone in a quiet room. It has one user, the author. It is also a
project for learning to build software with coding agents: an agent writes
most of the code on a Linux cloud VM, and the author builds the iPhone app on
an Apple Silicon Mac.

The app has one screen.

*   It opens on the low E string and starts listening right away.
*   Swipe left for the next string, right for the previous one. Both
    directions wrap around, which allows a second pass.
*   Tap a string to jump to it.
*   For each reading, the app shows one of four states:
    *   a needle with the offset in cents (1/100 of a semitone);
    *   "tune up" or "tune down";
    *   "not this string";
    *   "no signal".

Pitch detection and all app logic live in `TunerCore`, a Swift package that
imports nothing. This means the agent can build and test it on Linux. A thin
iOS layer connects the microphone and the screen to it. The source is
MIT-licensed, so it can go on the App Store later.

## The Problem

The author's tuner apps are more complicated than tuning one guitar needs.
They have extra modes and menus between opening the app and tuning a string.
What the author needs is small and fixed: standard tuning, one acoustic guitar,
at home, from the low string to the high string, sometimes twice.

The problem looks simple, but three parts of it are hard:

1.  **Getting a trustworthy reading from a phone mic on a guitar.** On the low
    E (82 Hz), the phone mic picks up the 2nd and 3rd harmonics more strongly
    than the note itself. A naive detector reports the wrong octave. The open
    strings are also near-whole-number multiples of each other: high E is
    exactly 4 × low E. So a detector that only listens for the expected string
    can show "in tune" when the wrong string was plucked.
2.  **Knowing the detector is right without a reference tuner.** The author
    checks tuning by ear. Ears can't verify accuracy to a few cents, so the
    app's accuracy has to be proven another way: generated test tones of known
    frequency, and test recordings.
3.  **Building an iPhone app from a Linux machine.** The agent's VM has no
    Xcode, SwiftUI, or Apple audio frameworks. Each change the agent can't
    test itself needs a manual round trip through the author's Mac. The design
    has to keep almost all logic where the agent can test it.

**Proposed solution:**

*   A hand-written YIN pitch detector that checks first, then measures. It
    first finds the lowest clear pitch across the guitar's whole range. Only if
    that is near the expected string does it measure the offset in cents.
*   All app behaviour is pure Swift in `TunerCore`, tested on Linux.
*   Test files with a known correct answer: synthetic signals and generated
    tones recorded on the phone.
*   A thin SwiftUI and microphone layer that only moves audio in and draws
    state out.

## Goals

*   **G1. It works for the author by ear (the deciding criterion).**
    *   After tuning with the app, the guitar sounds in tune to the author.
    *   Checks use octaves and unisons only:
        *   the 12th-fret harmonic against the fretted 12th note;
        *   the 5th-fret harmonic of low E against the open high E.
    *   The app is used for every tuning over 7 days, including one weekly
        reinstall.
*   **G2. Accurate on known tones (engineering test).** For each of the six
    target frequencies:
    *   Generate a sine tone and a harmonic-rich tone.
    *   Play them from the Mac at about 30 cm, 5 trials per tone.
    *   Pass: every settled reading on the iPhone is within ±2 cents.

    The target frequencies:

    | String | Frequency |
    |---|---|
    | E2 | 82.4069 Hz |
    | A2 | 110.0000 Hz |
    | D3 | 146.8324 Hz |
    | G3 | 195.9977 Hz |
    | B3 | 246.9417 Hz |
    | E4 | 329.6276 Hz |

*   **G3. A wrong string is never shown as close to in tune.** For all 36
    pairs of (expected string, plucked string), the synthetic tests never put a
    wrong string in the needle zone. The signals have a weak fundamental and
    strong harmonics.
*   **G4. Opening the app takes no setup.** It opens listening on the low E
    with no menus, accounts, or settings. The only prompt is the system's
    one-time microphone permission request.
*   **G5. The agent can test almost all logic on Linux.** `TunerCore` imports
    nothing. It holds the detector, the classification into display states, and
    the screen state machine. Its tests pass with Swift 6.4.2 on Debian 13. The
    iOS layer contains no decision logic beyond turning system events into core
    events.
*   **G6. It installs without a paid account.** Xcode free personal signing,
    bundle ID `io.github.dradamroe.elephant-goldfish-guitar-tuner.dev`. The app
    shows how many days are left before the build expires.
*   **G7. It stays publishable.** MIT licence. No GPL code in the app or
    ported into it. Third-party code, if any, is under a permissive licence and
    credited.

## Non-Goals

*   Other tunings, a tuning picker, or A4 calibration.
*   Electric guitar, audio interfaces, clip-on pickups, or noisy rooms.
*   Bass, 7-string guitar, other instruments, or a chromatic mode.
*   Naming which string was plucked, following the player automatically, or
    advancing to the next string automatically.
*   Saving state between launches. Debug recordings are the exception.
*   TestFlight, App Store release, a paid developer account, or
    AltStore/SideStore in this version. An App Store release is possible
    later.
*   Android, web, or users other than the author.
*   Treating Mac or Simulator pitch readings as evidence of accuracy. The Mac
    is used only to play test tones.
*   Accuracy against an absolute reference beyond G2. When playing alone, a
    shared offset of a few cents across all six strings can't be heard.

## Open Questions

*   **Q1. `installTap` chunk interval.** The microphone tap may deliver audio in
    chunks of about 100 ms. That would delay the first reading and the
    settled reading. Measure in milestone 3. If it is too slow, consider a
    lower-level audio callback (`AVAudioSinkNode`).
*   **Q2. Free account to paid account.** It isn't verified whether an app ID
    first registered under a free Personal Team can move to a paid team later.
    The `.dev` suffix sidesteps this for now.
*   **Q3. Starting values for the tunable constants.** Window, hop, YIN
    threshold, zones, and the settled rule have provisional starting values.
    They will be retuned against real recordings in milestones 4 and 5.

## Critical User Journeys (CUJs)

### CUJ 1: First launch

*   **Given**: the app was just installed and has never asked for microphone
    access.
*   **When**: the author opens it.
*   **Then**: the system microphone prompt appears.
    *   If the author allows it, the screen shows the six strings with low E
        highlighted and "no signal" until a note is played.
    *   If the author denies it, the screen explains that the tuner needs the
        microphone and offers a button that opens the app's page in Settings.

### CUJ 2: A normal tuning pass

*   **Given**: microphone access is granted and the guitar is roughly in tune.
*   **When**: the author plucks low E, adjusts the peg, and swipes left after
    each string until high E is done.
*   **Then**:
    *   Each pluck shows a needle within the needle zone, with an in-tune
        indicator once the reading is within ±3 cents.
    *   Each swipe moves the highlight one string higher.
    *   When high E is tuned, nothing changes on its own. There is no "done"
        screen and no pass counter. The app stays on high E and keeps
        listening until the author swipes, taps, or closes it.

### CUJ 3: Second pass after high E

*   **Given**: the author has just tuned high E on the first pass. Tightening
    the higher strings has pulled one or more lower strings slightly flat.
*   **When**: the author swipes left on high E, then steps through the strings
    again with swipe left.
*   **Then**:
    *   The highlight wraps from high E to low E.
    *   Each reading on the second pass is measured fresh. Nothing from the
        first pass is carried over or shown.
    *   A string that was pulled flat shows a needle below zero, or "tune up"
        if it moved more than the needle zone. A string that held shows the
        in-tune indicator straight away, and the author can swipe on.
    *   The author can do a third pass the same way. The app doesn't count
        passes or behave differently on later ones.
    *   Swiping right on low E wraps the other way, to high E. This allows
        stepping backwards through the strings.

### CUJ 4: A badly detuned or new string

*   **Given**: the expected string is about 150 cents flat.
*   **When**: the author plucks it.
*   **Then**: the app shows "tune up", not a needle. As the author tightens
    the string into the needle zone, the needle appears.

### CUJ 5: Wrong string plucked

*   **Given**: the app expects low E.
*   **When**: the author plucks high E (or any other string).
*   **Then**: the app shows "not this string". It never shows a needle or
    "in tune".

### CUJ 6: Retune one string

*   **Given**: the guitar is tuned and the G string has drifted.
*   **When**: the author taps G.
*   **Then**: the highlight jumps to G, and the next reading is measured
    against G3.

### CUJ 7: Interruption

*   **Given**: the app is listening.
*   **When**: a call comes in, or the author leaves the app and comes back.
*   **Then**:
    *   Listening stops during the interruption, and the screen shows that it
        is paused.
    *   Afterwards listening restarts on the same string, with no stale
        reading shown.

### CUJ 8: Build about to expire

*   **Given**: the installed build was signed 6 days ago.
*   **When**: the author opens the app.
*   **Then**: the screen shows "build expires in 1 day". The author reinstalls
    the latest tagged build from Xcode on the Mac, over Wi-Fi.

## Technical Plan (Architecture)

### Components and data flow

The system has two halves:

*   **`TunerCore`** is a Swift package that imports nothing. It is built and
    tested by the agent on Linux, and also compiled into the iPhone app.
*   **The iOS layer** connects the microphone and the screen to `TunerCore`.
    The author builds and runs it on the Mac.

```text
 iPhone microphone
       │  AVAudioEngine input node, tap callback (AVFoundation's thread)
       ▼
 ┌──────────────────────────────┐
 │ AudioInput  (iOS layer)      │  session setup, permission, interruptions,
 │  copies each buffer → Chunk  │  route changes; emits Chunk or SystemEvent
 └──────────────┬───────────────┘
                │ AsyncStream<AudioMessage>  (in order)
                ▼
 ┌──────────────────────────────┐
 │ AnalysisActor  (iOS layer)   │  owns one TunerCore.Detector and the
 │  for await msg in stream     │  debug capture ring buffer
 └──────────────┬───────────────┘
                │ Reading?   (hop rate, about every 5 ms of audio)
                ▼
 ┌──────────────────────────────┐        ┌──────────────────────────────┐
 │ TunerModel  (@MainActor)     │ ◄───── │ TunerView  (SwiftUI)         │
 │  state = reduce(state, ev)   │ events │  string row, readout, swipe, │
 │  display = classify(...)     │ ─────► │  tap, debug overlay          │
 └──────────────────────────────┘ state  └──────────────────────────────┘

 TunerCore (pure, Linux-tested): Tuning · Detector · classify · reduce ·
                                 SystemEvent mapping · Expiry · Constants
```

Only plain values cross from one box to the next: `[Float]` sample arrays,
sample rates, `Reading`s, events, and `State`. No Apple types enter
`TunerCore`.

### TunerCore

#### Tuning

There is one fixed, ordered list of six strings. Each string has a name and a
target frequency, computed from A4 = 440 Hz in equal temperament: 82.4069,
110.0000, 146.8324, 195.9977, 246.9417 and 329.6276 Hz. Wrap-around uses
`count`, so the code never hard-codes the number six.

#### Detector

`Detector` takes audio in and turns it into readings. It is single-threaded
and only ever used from inside `AnalysisActor`.

*   `init(sampleRate:)`.
*   `process(chunk: [Float], expected: GuitarString) -> Reading?`.
*   `reset()`, called on a string change, after an interruption, and on a
    sample rate change.

Each call does the following:

1.  **Buffer.** Append the chunk to an internal ring buffer. Chunks of any
    size work, from 1 sample to 100 ms or more.
2.  **Analyse.** Each time a full hop of new samples is available, analyse
    the most recent window plus the largest lag.
3.  **Check (YIN, full range).** Search lags for 65–400 Hz.
    *   Compute the YIN difference function, then its cumulative-mean
        normalised form.
    *   Take the first lag whose value falls below the YIN threshold.
    *   If no lag falls below it, the frame has no clear pitch.
    *   Confidence = 1 − the normalised value at that lag.
4.  **Measure.** Refine that lag to a fraction of a sample with a parabola
    through the raw difference values. The YIN paper recommends the raw
    values, not the normalised ones, which bias the result. Frequency =
    sample rate ÷ refined lag.
5.  **Onset and settling.** The detector tracks the loudness (RMS) of each
    frame.
    *   A rise of more than the onset threshold marks a new pluck. It clears
        the settle window.
    *   Readings from the first `settleSkip` (250 ms) after a pluck are
        marked *rough*.
    *   From then on, the detector collects frame frequencies for
        `settleSpan` (500 ms). Their median is reported as the *settled*
        reading, and it updates as new frames arrive.
6.  **Silence and hold.** When loudness drops below the silence threshold, or
    confidence drops below the confidence floor, the detector keeps reporting
    the last reading for `holdTime` (1.0 s). After that it reports no signal.
    Time is counted in samples, not wall-clock time, so tests always give the
    same result.

The `expected` string isn't used to find the pitch. That always searches the
full range, which is the "check first" rule. It is passed in only so the
detector can reset its settle window when the expected string changes.

`Reading` holds:

*   `hz: Double`;
*   `confidence: Double`;
*   `phase: rough | settled`;
*   `debug`: the candidate lag, the threshold crossing, and the frame
    loudness, shown in the overlay and in `tuner-trace`.

The detector returns `nil` when no hop finished during this call.

#### classify

`classify(reading: Reading?, target: GuitarString) -> Display` is a pure
function. It computes `cents = 1200 × log2(hz / target.hz)`, then:

| Condition | Display |
|---|---|
| no reading, or no signal | `.noSignal` |
| \|cents\| ≤ needle zone (±50) | `.needle(cents, inTune: \|cents\| ≤ inTuneTolerance, settled:)` |
| needle zone < \|cents\| ≤ direction limit (±200) | `.tuneUp` if flat, `.tuneDown` if sharp |
| \|cents\| > direction limit | `.notThisString` |

The direction limit is also the "not this string" limit. They are one
constant, and it must stay below 200 cents. The closest pair of adjacent
strings, G3 and B3, is 400 cents apart. A limit at or above half that gap
would let a wrong string's pitch count as "tune up" or "tune down" on the
expected one.

#### reduce

`reduce(State, Event) -> State` is a pure function.

*   `State`:
    *   `stringIndex: Int`;
    *   `listening: listening | paused | permissionDenied |
        permissionUnknown`;
    *   `display: Display`.
*   `Event`:
    *   `swipeNext`, `swipePrevious`, `tap(index)`;
    *   `reading(Reading?)`;
    *   `permissionGranted`, `permissionDenied`;
    *   `interruptionBegan`, `interruptionEnded(shouldResume)`;
    *   `backgrounded`, `foregrounded`;
    *   `sampleRateChanged(Double)`.

Rules:

*   Swipes and taps change `stringIndex` (wrapping with modulo) and set
    `display` to `.noSignal`, so no stale reading from the previous string is
    shown.
*   `reading` events update `display` through `classify`. They are ignored
    while not listening.
*   Interruption and backgrounding set `listening = .paused`. Resuming sets
    `.listening` and clears the display.
*   Each state change that needs the audio side to act comes with an effect:
    `startAudio`, `stopAudio`, `resetDetector`, or `openSettings`.
    `TunerModel` carries the effects out. So `reduce` returns
    `(State, [Effect])`.

#### SystemEvent mapping

There are two pure functions:

*   one turns the fields of an interruption notification (began or ended,
    plus the should-resume option) into an `Event`;
*   one turns a route-change reason plus the new sample rate into an `Event`.

The iOS layer pulls the raw values out of `Notification.userInfo` and passes
them in as plain enums and numbers. The decision logic lives in the core and
is tested on Linux.

#### Expiry

`daysRemaining(expiration:now:) -> Int` is a pure function. The iOS layer
gets the expiration date from the provisioning profile embedded in the app
bundle (`embedded.mobileprovision`). That file is a signed container with a
plain-text property list inside. The layer takes the text between `<?xml`
and `</plist>`, parses it, and reads `ExpirationDate`. This gives the real
signing expiry. It needs no build script and no change to the Xcode project.
If the file is missing or can't be read, the countdown is hidden.

#### Constants

One file holds every tunable value, with its unit, a comment, and the
milestone that retunes it:

*   window: 2048 samples at 48 kHz, scaled for other sample rates;
*   hop: 256;
*   YIN threshold: 0.15;
*   check range: 65–400 Hz;
*   onset threshold;
*   silence threshold;
*   confidence floor;
*   `settleSkip`: 250 ms;
*   `settleSpan`: 500 ms;
*   `holdTime`: 1.0 s;
*   needle zone: ±50 cents;
*   direction limit: ±200 cents, with a check that it stays below 200;
*   in-tune tolerance: ±3 cents.

Tests refer to these by name, never by number.

### iOS layer

#### AudioInput

AudioInput owns the `AVAudioEngine` and the audio session.

*   **Session:** category `.record`, mode `.measurement`, no Bluetooth
    options. It asks for the built-in microphone as the preferred input.
*   **Permission:** `AVAudioApplication.requestRecordPermission`. The result
    becomes `permissionGranted` or `permissionDenied`.
*   **Tap:** `installTap` on the input node, at the node's own format. The tap
    closure is created in a `nonisolated` function. Swift 6 can crash at run
    time if a main-actor closure runs on AVFoundation's thread. The closure:
    *   copies channel 0 into a new `[Float]`;
    *   sends `.chunk(samples, sampleRate)` into an
        `AsyncStream<AudioMessage>.Continuation`.

    The closure does no analysis. It doesn't touch the detector or wait on
    anything.
*   **Notifications:** it observes `interruptionNotification`,
    `routeChangeNotification`, and the app's lifecycle. It sends their raw
    values through the core's SystemEvent mapping, then on to `TunerModel`.
*   **Commands:** `start()` and `stop()`, called by `TunerModel` when it
    carries out the `startAudio` and `stopAudio` effects. `stop()` removes the
    tap and stops the engine. The app stops listening in the background.

#### AudioMessage stream: why the order is guaranteed

`AsyncStream` delivers items in the order they were sent, and the actor reads
them in a single `for await` loop. So chunks are processed one at a time, in
order. This avoids the problem of creating a new `Task` per chunk, where
chunks could reach the actor out of order.

The buffering policy is `.bufferingNewest(16)`. If analysis falls behind by
more than 16 chunks, the oldest chunks are dropped instead of memory growing
without limit. Each drop is counted and shown in the debug overlay. A drop
also resets the detector, because a gap in the audio would corrupt its
window.

#### AnalysisActor

AnalysisActor owns:

*   one `Detector`, recreated when the sample rate changes;
*   the expected string, set by `TunerModel`;
*   a capture ring buffer holding the last 5 s of raw samples.

Its single loop:

1.  Read the next `AudioMessage`.
2.  Append the samples to the capture ring buffer.
3.  Call `detector.process`.
4.  If a `Reading` came back, send it to `TunerModel` on the main actor.

To keep the main thread free, readings are sent at most once per screen frame
(about 60 per second). Only the newest reading in each frame is kept.

It also handles three commands:

*   `setExpected(_:)`, which also resets the detector;
*   `reset()`;
*   `capture() -> CaptureFile`, which writes the ring buffer to a WAV file.

#### TunerModel

TunerModel is a `@MainActor @Observable` class. It holds `State`. For each
event it:

1.  runs `reduce`;
2.  stores the new state;
3.  carries out the returned effects, by calling `AudioInput`,
    `AnalysisActor`, or opening Settings.

It holds no decision logic of its own.

#### TunerView

TunerView is one SwiftUI screen, with no navigation stack.

*   **Top:** a row of six string buttons. The current string is highlighted.
    Tapping a button sends `tap(index)`.
*   **Middle:** the readout for the current `Display`:
    *   needle with cents and an in-tune mark;
    *   "tune up" or "tune down";
    *   "not this string";
    *   "no signal";
    *   "paused";
    *   for denied permission, a message and an "Open Settings" button.
*   **Swipes:** a horizontal drag across the middle area sends `swipeNext`
    (left) or `swipePrevious` (right). The drag must be longer than a
    minimum distance, and it stays clear of the screen edges and the home
    indicator.
*   **Screen awake:** `isIdleTimerDisabled = true` while listening.
*   **Bottom:** the expiry line, for example "build expires in 3 days".
*   **VoiceOver:** labels on the string buttons and the readout. For example:
    "A string, 4 cents flat".

#### Debug overlay and capture (debug builds only)

*   **Overlay:** Hz and cents to 0.1, plus confidence and phase. It also
    shows which `classify` rule fired, the dropped-chunk count, the sample
    rate, the input port, the build tag, and the `installTap` chunk interval
    (open question Q1).
*   **Capture button:**
    1.  Writes the last 5 s as a mono float32 WAV at the device's sample
        rate.
    2.  Writes a JSON sidecar file. It records the schema version, the
        expected string, the device model, the iOS version, the sample rate,
        the route, the session category and mode, and the app commit.
    3.  Opens the share sheet, so the files can go to the Mac by AirDrop.

    The plucked string and the condition label (in tune, sharp, flat, wrong
    string) are filled into the sidecar afterwards, on the Mac or the VM.

### Developer tooling (Linux)

*   **`TunerTestSupport`**, a library used only by tests and tools. It
    contains:
    *   a WAV reader and writer (PCM16, float32, and the extensible format
        AVAudioFile writes);
    *   a signal generator: harmonics with chosen levels, a missing
        fundamental, slightly sharp overtones, decay, attack glide, and seeded
        noise;
    *   a seeded random number generator.
*   **`tuner-synth`** writes test-tone and synthetic WAVs. It also writes the
    tones the Mac plays for goal G2.
*   **`tuner-trace`** prints one line per analysis frame for a WAV file, with
    the same fields as the debug overlay. This lets a phone recording be
    replayed and debugged on Linux.
*   **`scripts/oracle.sh`** runs `aubiopitch` with pinned flags. It writes
    the reference files to `Fixtures/oracle/`, each with a header giving the
    aubio version and flags. Tests only read these files and never run
    aubio.
*   **`scripts/test.sh`** runs `swift build` and `swift test` with the Swift
    6.4.2 toolchain installed at `~/.local/share/swift-6.4.2`, or with `swift`
    on the Mac.
*   **A pre-commit hook** runs `scripts/test.sh` and blocks Apple-only and
    Foundation imports in `Sources/TunerCore`.

### Test strategy

Test files come in three kinds, by where their correct answer comes from:

| Kind | Source | Correct answer | Pass rule |
|---|---|---|---|
| A | Synthetic, generated in tests | Exact frequency | within ±0.5 cents |
| B | Generated tones recorded on the iPhone | Frequency the tone was generated at | within ±1 cent |
| C | Real plucks recorded on the iPhone | Category label in the sidecar | correct `Display` case |

Further tests need no correct answer:

*   Resample a recording by an exact ratio: the reading shifts by exactly
    that many cents.
*   The result is the same at 44.1 and 48 kHz.
*   The result is the same with random chunk sizes, using a seeded generator
    and printing the seed if a test fails.
*   The result is the same at any loudness.

The 36-pair wrong-string suite checks that no wrong string ever reaches
`.needle`. It is written before the detector. `reduce`, `classify`, the
SystemEvent mapping, and `daysRemaining` have table-driven tests. The aubio
reference files are compared per recording, using the settled median. The two
must agree on the octave and on the `Display` case, and their medians must be
within ±2 cents.

## Non-Functional Requirements

*   **Privacy:**
    *   No network access, no analytics, no accounts.
    *   Audio is processed in memory and thrown away. The exception is a
        debug capture, which the author starts by hand.
    *   On the App Store, the privacy label would be "Data Not Collected".
*   **Performance:**
    *   YIN costs about 1–3 million multiply-adds per hop. At a hop of about
        5 ms, that is well within one iPhone core in a release build.
    *   Debug builds of Swift can be 10–50 times slower, so detector timing is
        checked with `swift test -c release` on Linux and with a release build
        on the phone.
    *   Dropped chunks show up in the overlay.
*   **Battery:** the engine stops in the background and during interruptions.
    It also stops when permission is denied.
*   **Latency:**
    *   A rough reading appears after the first hop with a clear pitch.
    *   A settled reading appears about 750 ms after a pluck, with the
        starting constants.
    *   Both are measured in milestone 3 and tuned in milestone 4.
*   **Accessibility:** VoiceOver labels on the string buttons and the
    readout. The display states are also given in text, not only by colour.
*   **Rollout and rollback:**
    *   Only tagged commits (`device-YYYYMMDD`) are installed on the phone.
    *   Rolling back means rebuilding an earlier tag in Xcode.
    *   No data is saved, so there is nothing to migrate.

--------------------------------------------------------------------------------

*Drafted with EGM*
