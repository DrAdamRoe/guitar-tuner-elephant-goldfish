# FreeAsInGuitar: a minimal iPhone guitar tuner

*   **Author:** Adam Roe
*   **Status:** Proposed
*   **Date:** 2026-12-04

--------------------------------------------------------------------------------

## Overview

FreeAsInGuitar is a native SwiftUI iPhone app. It tunes one acoustic guitar to
standard tuning (E2 A2 D3 G3 B3 E4, with A4 = 440 Hz), using the phone's
built-in microphone in a quiet room. It has one user, the author. It is also a
project for learning to build software with coding agents: an agent writes
most of the code on a Linux cloud VM, and the author builds the iPhone app on
an Apple Silicon Mac.

The app has one screen and two modes.

*   **Auto mode (default).** The app opens listening. The author plucks any
    string. The app works out which of the six strings is closest, shows
    that string, and guides the tuning with a needle, or with "tune up" or
    "tune down" if the string is further off. Plucking a different string
    switches to it. The author never swipes or taps during normal tuning.
*   **Guided mode.** This is for a new string, or a guitar that is badly out
    of tune. A single button at the bottom, with a broken-string icon, opens
    it. Guided mode is a string-by-string walkthrough:
    *   it starts on low E;
    *   swipe left for the next string, swipe right for the previous one,
        with no wrap-around;
    *   tap a string to jump to it;
    *   a pitch far from the expected string shows "not this string".

    One guided pass is enough to get the guitar close enough for auto mode.
    So swiping left on high E ends the pass and returns to auto mode. The
    broken-string button also returns to auto mode at any time.

In both modes, each reading shows one of these states:

*   a needle with the offset in cents. 100 cents is one semitone, which is
    one fret on the guitar, so 300 cents flat means three frets too low;
*   "tune up" or "tune down";
*   "no signal".

Guided mode adds "not this string". Auto mode adds "unclear" for a pitch that
isn't close enough to any string, with a hint to use guided mode.

Pitch detection and all app logic live in `TunerCore`, a Swift package that
uses no Apple frameworks and no Foundation. Its only import is the platform C
math library, in one file. This means the agent can build and test it on Linux. A thin
iOS layer connects the microphone and the screen to it. The source is
MIT-licensed, so it can go on the App Store later.

## The Problem

The author's tuner apps are more complicated than tuning one guitar needs.
They have extra modes and menus between opening the app and tuning a string.
What the author needs is small and fixed: standard tuning, one acoustic guitar,
at home. The usual case is a guitar that is roughly in tune and needs a
touch-up, often over two passes. Occasionally a string is new or the guitar
hasn't been played for a long time.

The problem looks simple, but four parts of it are hard:

1.  **Getting a trustworthy reading from a phone mic on a guitar.** On the low
    E (82 Hz), the phone mic picks up the 2nd and 3rd harmonics more strongly
    than the note itself. A naive detector reports the wrong octave. The open
    strings are also near-whole-number multiples of each other: high E is
    exactly 4 × low E.
2.  **Identifying the string without a sanity check.** In auto mode the
    detector's answer alone decides which string is shown. An octave error
    can't be caught by comparing against an expected string, so the detector
    has to avoid producing a plausible but wrong string. A badly detuned
    string can also be closer to a neighbouring string's target. Guided mode
    exists for that case.
3.  **Knowing the detector is right without a reference tuner.** The author
    checks tuning by ear. Ears can't verify accuracy to a few cents, so the
    app's accuracy has to be proven another way: generated test tones of known
    frequency, and synthetic test signals.
4.  **Building an iPhone app from a Linux machine.** The agent's VM has no
    Xcode, SwiftUI, or Apple audio frameworks. Each change the agent can't
    test itself needs a manual round trip through the author's Mac. The design
    has to keep almost all logic where the agent can test it.

**Proposed solution:**

*   A hand-written YIN pitch detector that always searches the guitar's whole
    range and finds the lowest clear pitch.
*   In auto mode, that pitch is matched to the nearest string. The match
    sticks for the whole note, so a fading note or other strings ringing don't
    make the display jump.
*   In guided mode, the same pitch is compared against the expected string.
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
    *   Pass: every settled reading on the iPhone shows the right string
        within ±2 cents.

    The target frequencies:

    | String | Frequency |
    |---|---|
    | E2 | 82.4069 Hz |
    | A2 | 110.0000 Hz |
    | D3 | 146.8324 Hz |
    | G3 | 195.9977 Hz |
    | B3 | 246.9417 Hz |
    | E4 | 329.6276 Hz |

*   **G3. Auto mode picks the right string.** In synthetic tests, each of the
    six strings detuned anywhere within ±180 cents is matched to the right
    string. The test signals have a weak fundamental and strong 2nd–4th
    harmonics.
*   **G4. An octave error never shows up as a believable reading.** In
    synthetic tests with a weak fundamental, no string is ever reported as a
    different string in the needle zone. For example, a low E must never read
    as an in-tune high E.
*   **G5. Guided mode never shows a wrong string as close to in tune.** For all
    30 pairs where the plucked string differs from the expected one, the
    synthetic tests always show "not this string": never the needle, "tune
    up" or "tune down".
*   **G6. Opening the app takes no setup or navigation.** It opens listening in
    auto mode, with no menus, accounts, or settings. During normal tuning the
    author doesn't touch the screen. The only prompt is the system's one-time
    microphone permission request.
*   **G7. The agent can test almost all logic on Linux.** `TunerCore` uses no
    frameworks. Its only import is the platform C math library (Darwin or
    Glibc), in `Math.swift`. It holds:
    *   the detector;
    *   the string matching;
    *   the classification into display states;
    *   the screen state machine for both modes.

    Its tests pass with Swift 6.4.2 on Debian 13. The iOS layer contains no
    decision logic beyond turning system events into core events.
*   **G8. It installs without a paid account.** Xcode free personal signing,
    bundle ID `io.github.dradamroe.elephant-goldfish-guitar-tuner.dev`. The app
    shows how many days are left before the build expires.
*   **G9. It stays publishable.** MIT licence. No GPL code in the app or
    ported into it. Third-party code, if any, is under a permissive licence and
    credited.

## Non-Goals

*   Other tunings, a tuning picker, or A4 calibration.
*   Electric guitar, audio interfaces, clip-on pickups, or noisy rooms.
*   Bass, 7-string guitar, other instruments, or a chromatic mode that names
    notes other than the six open strings.
*   In guided mode, naming which string was actually plucked. It only says
    "not this string".
*   Advancing automatically to the next string in guided mode.
*   Saving state between launches, including which mode was last used. Debug
    recordings are the exception.
*   TestFlight, App Store release, a paid developer account, or
    AltStore/SideStore in this version. An App Store release is possible
    later.
*   Android, web, or users other than the author.
*   Treating Mac or Simulator pitch readings as evidence of accuracy. Running
    the app on the Mac or in the Simulator is allowed for checking screens and
    flow (see "Linux → Mac → iPhone workflow"). The Mac also plays the G2 test
    tones.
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
*   **Q3. Starting values for the tunable constants.** These have provisional
    starting values:
    *   window and hop;
    *   YIN threshold;
    *   zones;
    *   the settled rule;
    *   the auto-mode match limit.

    They will be retuned on the iPhone in milestones 4 and 5, using the G2
    test-tone readings and the debug overlay.
*   **Q4. Sympathetic ringing in auto mode.** After a pluck, other open strings
    ring along quietly. The match sticks for each note, which should stop the
    display from jumping. Whether that is enough is checked by real
    playing on the iPhone with the debug overlay in milestone 4.

## Critical User Journeys (CUJs)

### CUJ 1: First launch

*   **Given**: the app was just installed and has never asked for microphone
    access.
*   **When**: the author opens it.
*   **Then**: the system microphone prompt appears.
    *   If the author allows it, the app is in auto mode. It shows the six
        strings, none highlighted, and "play a string".
    *   If the author denies it, the screen explains that the tuner needs the
        microphone and offers a button that opens the app's page in Settings.

### CUJ 2: Normal tuning in auto mode

*   **Given**: microphone access is granted and the guitar is roughly in tune.
*   **When**: the author plucks any string, in any order.
*   **Then**:
    *   The app highlights the nearest string and shows a needle. An in-tune
        mark appears once the reading is within ±3 cents. If the string is
        further off, the app shows "tune up" or "tune down" instead.
    *   While the note rings and the author turns the peg, the highlighted
        string stays the same, even as the pitch moves.
    *   Plucking a different string moves the highlight to that string. The
        author never touches the screen.

### CUJ 3: Badly out of tune or new string, using guided mode

This applies to any string. G is the example.

*   **Given**: a newly fitted G string is still slack, about 400 cents (four
    frets) flat. That is 155.6 Hz, which is 100 cents above D3's target and
    400 cents below G3's. So auto mode picks D and shows "D, tune down".
    Following that would loosen the string even further. This is the failure
    guided mode exists for. Any string more than about half the gap to its
    neighbour (190 cents) off target can be shown as the wrong string, or as
    "unclear".
*   **When**: the author taps the broken-string button.
*   **Then**:
    *   Guided mode opens on low E. The author swipes left to G, or taps G
        directly.
    *   Plucking the slack G string shows "not this string" until it is within
        ±190 cents of G3, about two frets. From there it shows "tune up", then
        the needle.
    *   The author can finish the guided pass (CUJ 4), or tap the
        broken-string button to return to auto mode straight away.

### CUJ 4: One guided pass, then back to auto mode

*   **Given**: guided mode is open on low E, and the guitar is badly out of
    tune.
*   **When**: the author tunes each string and swipes left after each one.
*   **Then**:
    *   Each swipe moves the highlight one string higher. Swiping right goes
        back one string. Swiping right on low E does nothing, because there
        is no wrap-around.
    *   On high E nothing changes on its own. The author decides when high E
        is done.
    *   Swiping left on high E ends the guided pass. The app returns to auto
        mode with nothing locked, ready for a touch-up pass done by just
        plucking strings.
    *   If auto mode still can't place a string, the author taps the
        broken-string button and runs guided mode again.

### CUJ 5: Wrong string plucked in guided mode

*   **Given**: guided mode expects low E.
*   **When**: the author plucks high E (or any other string).
*   **Then**: the app shows "not this string". It never shows a needle or
    "in tune".

### CUJ 6: Interruption

*   **Given**: the app is listening, in either mode.
*   **When**: a call comes in, or the author leaves the app and comes back.
*   **Then**:
    *   Listening stops during the interruption, and the screen shows that it
        is paused.
    *   Afterwards listening restarts in the same mode (and, in guided mode,
        on the same string), with no stale reading shown.

### CUJ 7: Build about to expire

*   **Given**: the installed build was signed 6 days ago.
*   **When**: the author opens the app.
*   **Then**: the screen shows "build expires in 1 day". The author reinstalls
    the latest tagged build from Xcode on the Mac, over Wi-Fi.

## Technical Plan (Architecture)

### Components and data flow

The system has two halves:

*   **`TunerCore`** is a Swift package with no framework imports. Its only
    import is the platform C math library, in `Math.swift`. It is built and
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
 │  (state, effects) =          │ events │  string row, readout, swipe, │
 │     reduce(state, event)     │ ─────► │  tap, broken-string button,  │
 │                              │ state  │  debug overlay               │
 └──────────────────────────────┘        └──────────────────────────────┘

 TunerCore (pure, Linux-tested): Tuning · Detector · matchString · classify ·
                                 reduce · SystemEvent mapping · Expiry ·
                                 Constants
```

Only plain values cross from one box to the next: `[Float]` sample arrays,
sample rates, `Reading`s, events, effects, and `State`. No Apple types enter
`TunerCore`.

### TunerCore

#### Tuning

There is one fixed, ordered list of six strings. Each string has a name and a
target frequency, computed from A4 = 440 Hz in equal temperament: 82.4069,
110.0000, 146.8324, 195.9977, 246.9417 and 329.6276 Hz. Guided-mode
navigation and nearest-string search use `count`, so the code never
hard-codes the number six.

#### Detector

`Detector` takes audio in and turns it into readings. It is single-threaded
and only ever used from inside `AnalysisActor`. It doesn't know about strings
or modes.

*   `init(sampleRate:)`.
*   `process(chunk: [Float]) -> Reading?`.
*   `reset()`, called when the mode or the guided string changes, after an
    interruption, after dropped chunks, and on a sample rate change.

Each call does the following:

1.  **Buffer.** Append the chunk to an internal ring buffer. Chunks of any
    size work, from 1 sample to 100 ms or more.
2.  **Analyse.** Each time a full hop of new samples is available, analyse
    the most recent window plus the largest lag.
3.  **Find the pitch (YIN, full range).** Search lags for 65–400 Hz.
    *   Compute the YIN difference function, then its cumulative-mean
        normalised form.
    *   Take the first lag whose value falls below the YIN threshold. Taking
        the first one, the shortest matching period, is what avoids reporting
        a note an octave too low.
    *   If no lag falls below the threshold, the frame has no clear pitch.
    *   Confidence = 1 − the normalised value at that lag.
4.  **Octave check.** Before accepting the lag L, look at the normalised dip
    at 2L, which is one octave lower.
    *   A sound that truly repeats every L samples also repeats every 2L, so
        its dip at 2L is about as deep as at L. In that case, keep L.
    *   If the true period is 2L and the fundamental is weak, the sound only
        nearly repeats at L. Then the dip at 2L is clearly *deeper*. Switch to
        2L only when the dip at 2L is lower than the dip at L by more than the
        octave-check margin.

    This catches a weak fundamental read an octave too high, without halving
    correct readings. The synthetic tests need cases for both directions:
    *   a weak-fundamental low E must read as low E;
    *   a clean high E must stay high E and never become E3.
5.  **Measure.** Refine the lag to a fraction of a sample with a parabola
    through the raw difference values. The YIN paper recommends the raw
    values, not the normalised ones, which bias the result. Frequency =
    sample rate ÷ refined lag.
6.  **Pluck and settling.** The detector tracks the loudness (RMS) of each
    frame.
    *   A rise of more than the onset threshold marks a new pluck. It
        increases `pluckID` and clears the settle window.
    *   Readings from the first `settleSkip` (250 ms) after a pluck are
        marked *rough*.
    *   From then on, the detector collects frame frequencies for
        `settleSpan` (500 ms). Their median is reported as the *settled*
        reading, and it updates as new frames arrive.
7.  **Silence and hold.** When loudness drops below the silence threshold, or
    confidence drops below the confidence floor, the detector keeps reporting
    the last reading for `holdTime` (1.0 s). After that it reports no signal.
    Time is counted in samples, not wall-clock time, so tests always give the
    same result.

`Reading` holds:

*   `hz: Double`;
*   `confidence: Double`;
*   `phase: rough | settled`;
*   `pluckID: Int`;
*   `debug`: the candidate lag, whether the octave check fired, and the frame
    loudness. These are shown in the overlay and in `tuner-trace`.

The detector returns `nil` when no hop finished during this call.

#### matchString (auto mode)

`matchString(hz:) -> (string: GuitarString, cents: Double)?` is a pure
function. It returns the string whose target is closest in cents. It returns
`nil` if even the closest string is further than the match limit (±190
cents).

The distances between adjacent open strings are fixed:

| Pair | Distance |
|---|---|
| E2–A2, A2–D3, D3–G3, B3–E4 | 500 cents (five frets) |
| G3–B3 | 400 cents (four frets) |

So every pitch between E2 and E4 is within 250 cents of some string. With a
match limit of 190, `nil` ("unclear") happens in three places:

*   in the middle 120 cents of each 500-cent gap, which is 190–310 cents above
    the lower string;
*   in the middle 20 cents of the G–B gap, which is 190–210 cents above G3;
*   below about 74 Hz (more than 190 cents under E2), or above about 368 Hz
    (more than 190 cents over E4).

Outside those bands, a pitch is always matched to its nearest string. That
also means a string detuned by more than 190 cents can be matched to its
*neighbour*. Two examples:

*   A G 300 cents sharp (233 Hz) is 100 cents below B3, so it reads "B, tune
    up".
*   A G 400 cents flat reads "D, tune down".

Auto mode can't tell these apart from a real B or D. That is why guided mode
exists, and why CUJ 3 tells the author to use it for new strings.

#### classify

`classify(hz:target:) -> Display` is a pure function. It is shared by both
modes. It computes `cents = 1200 × log2(hz / target.hz)`, then:

| Condition | Display |
|---|---|
| \|cents\| ≤ needle zone (±50) | `.needle(cents, inTune: \|cents\| ≤ inTuneTolerance, settled:)` |
| needle zone < \|cents\| ≤ direction limit (±190) | `.tuneUp` if flat, `.tuneDown` if sharp |
| \|cents\| > direction limit | `.notThisString` (only reachable in guided mode) |

No reading at all gives `.noSignal`. In auto mode, a pitch with no match gives
`.unclear`. The direction limit, the guided-mode "not this string" limit, and
the auto-mode match limit are one constant, starting at 190 cents.

It must stay *below* 200 cents. G3 and B3 are 400 cents apart, so a pitch
exactly halfway between them (220 Hz, which is the note A3) is 200 cents from
both. With a limit of 200 or more, that pitch would match two strings
equally. 190 leaves a 10-cent margin. In guided mode the same limit means an
adjacent wrong string, at least 400 cents away, is always "not this string",
never "tune up" or "tune down".

#### reduce

`reduce(State, Event) -> (State, [Effect])` is a pure function.

*   `State`:
    *   `mode: auto(locked: (string, pluckID)?) | guided(index)`;
    *   `listening: listening | paused | permissionDenied |
        permissionUnknown`;
    *   `display: Display`.
*   `Event`:
    *   `appLaunched`;
    *   `reading(Reading?)`;
    *   `toggleGuided` (the broken-string button);
    *   `swipeNext`, `swipePrevious`, `tap(index)` (guided mode only;
        ignored in auto mode);
    *   `permissionGranted`, `permissionDenied`;
    *   `interruptionBegan`, `interruptionEnded(shouldResume)`;
    *   `backgrounded`, `foregrounded`;
    *   `sampleRateChanged(Double)`.
*   `Effect`: `startAudio`, `stopAudio`, `resetDetector`,
    `requestPermission`, `openSettings`.

**Auto mode, the locking rule:**

1.  A reading with a new `pluckID` is matched with `matchString`.
    *   If there is a match, the mode locks to that string for that
        `pluckID`.
    *   If there isn't, the display shows `.unclear` and nothing is locked.
2.  Later readings with the same `pluckID` are classified against the locked
    string. They aren't matched again. This keeps the string steady while a
    note fades, while the author turns the peg, and while other strings ring
    along.
3.  The lock ends with the next pluck, or when the detector reports no signal.

**Guided mode:**

*   `toggleGuided` from auto mode enters `guided(index: 0)`, which is low E,
    and returns `resetDetector`. From guided mode it returns to
    `auto(locked: nil)`.
*   Swipes and taps change `index`, with no wrap-around:
    *   `swipePrevious` on index 0 (low E) does nothing;
    *   `swipeNext` on the last index (high E) ends the guided pass. It
        returns to `auto(locked: nil)`, the same as `toggleGuided`.

    A change of string sets `display` to `.noSignal` and returns
    `resetDetector`, so no stale reading from the previous string is shown.
*   Readings are classified against the string at `index`.

**Both modes:**

*   Interruption and backgrounding set `listening = .paused` and return
    `stopAudio`.
*   Resuming sets `.listening`, keeps the mode and the guided string, clears
    the display, and returns `startAudio` and `resetDetector`.
*   Readings are ignored while not listening.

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
and `</plist>`, parses it, and reads `ExpirationDate`.

This gives the real signing expiry, with no build script and no change to the
Xcode project. The brief had proposed a build timestamp compiled into the app
instead. The risk is that Apple doesn't document this file's format. If the
file is missing or can't be read, the countdown is hidden.

#### Constants

One file holds every tunable value, with its unit, a comment, and the
milestone that retunes it:

*   window: 2048 samples at 48 kHz, scaled for other sample rates;
*   hop: 256;
*   YIN threshold: 0.15;
*   octave-check margin;
*   check range: 65–400 Hz;
*   onset threshold;
*   silence threshold;
*   confidence floor;
*   `settleSkip`: 250 ms;
*   `settleSpan`: 500 ms;
*   `holdTime`: 1.0 s;
*   needle zone: ±50 cents;
*   direction / match limit: ±190 cents, with a test that it stays below
    200;
*   in-tune tolerance: ±3 cents.

Tests refer to these by name, never by number.

### iOS layer

#### AudioSource: microphone or file

The rest of the iOS layer doesn't talk to the microphone directly. It talks to
an `AudioSource` protocol:

*   `messages: AsyncStream<AudioMessage>`;
*   `start()`, `stop()`;
*   `requestPermission() async -> Bool`;
*   a callback for system events.

There are two implementations:

*   **`AudioInput`**, the microphone, described below. Used in every normal
    run.
*   **`FileAudioSource`**, used only by tests.
    *   It reads one or more WAV files from the app bundle with
        `AVAudioFile`.
    *   It cuts them into 1024-sample chunks and sends them into the same
        `AsyncStream`, either as fast as possible or at real-time pace.
    *   It grants permission at once.

    The app picks it only in debug builds, and only when launched with the
    argument `-audioSource file:<name>[,<name>…]`.

Everything after the source is the same code in tests and in real use:

*   the stream;
*   `AnalysisActor`, `Detector` and the throttling;
*   `TunerModel`, `reduce` and effects;
*   `TunerView`.

The only parts the Mac tests don't cover are the microphone hardware and the
AVAudioSession handling inside `AudioInput`. The device checklist covers
those.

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
*   a capture ring buffer holding the last 5 s of raw samples.

Its single loop:

1.  Read the next `AudioMessage`.
2.  Append the samples to the capture ring buffer.
3.  Call `detector.process`.
4.  If a `Reading` came back, send it to `TunerModel` on the main actor.

To keep the main thread free, readings are sent at most once per screen frame
(about 60 per second). Only the newest reading in each frame is kept. A new
`pluckID` is never dropped this way: the first reading of each pluck is
always sent.

It also handles two commands:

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

*   **Top:** a row of six string labels.
    *   In auto mode, the row shows which string is locked and can't be
        tapped.
    *   In guided mode, the current string is highlighted and tapping a
        string sends `tap(index)`.
*   **Middle:** the readout for the current `Display`:
    *   needle with cents and an in-tune mark;
    *   "tune up" or "tune down";
    *   "not this string" (guided mode);
    *   "unclear — use guided mode" (auto mode);
    *   "play a string" or "no signal";
    *   "paused";
    *   for denied permission, a message and an "Open Settings" button.
*   **Swipes (guided mode only):** a horizontal drag across the middle area
    sends `swipeNext` (left) or `swipePrevious` (right). The drag must be
    longer than a minimum distance, and it stays clear of the screen edges and
    the home indicator.
*   **Bottom:**
    *   the broken-string button, which sends `toggleGuided`. It is shown as
        active while guided mode is on. Its VoiceOver label is "Guided mode
        for new or badly detuned strings".
    *   the expiry line, for example "build expires in 3 days".
*   **Screen awake:** `isIdleTimerDisabled = true` while listening.
*   **VoiceOver:** labels on the string labels and the readout. For example:
    "A string, 4 cents flat".

The broken-string icon is a custom SF Symbol-style image drawn for the app.
SF Symbols has no broken-string symbol.

#### Debug overlay and capture (debug builds only)

*   **Overlay:** Hz and cents to 0.1, plus confidence, phase, and `pluckID`.
    It also shows the mode and the locked string, which `classify` or
    `matchString` rule fired, whether the octave check fired, the
    dropped-chunk count, the sample rate, the input port, the build tag, and
    the `installTap` chunk interval (open question Q1).
*   **Capture button:**
    1.  Writes the last 5 s as a mono float32 WAV at the device's sample
        rate.
    2.  Writes a small JSON note: the mode, the locked or expected string,
        the device model, the iOS version, the sample rate, the route, and the
        build tag.
    3.  Opens the share sheet, so the files can go to the Mac by AirDrop.

    Captures are for ad-hoc debugging: the author sends one to the VM and
    the agent replays it with `tuner-trace`. For now they aren't test inputs.
    Recordings with a known correct answer are a future improvement.

### Developer tooling (Linux)

*   **`TunerTestSupport`**, a library used only by tests and tools. It
    contains:
    *   a WAV reader and writer (PCM16, float32, and the extensible format
        AVAudioFile writes);
    *   a signal generator: harmonics with chosen levels, a missing
        fundamental, slightly sharp overtones, decay, attack glide, quietly
        ringing other strings, and seeded noise;
    *   a seeded random number generator.
*   **Scenarios**, also in `TunerTestSupport`: named, scripted sequences of
    synthetic plucks, each with the display states it should produce. For
    example: "auto: low E in tune, then A 20 cents sharp", or "guided: slack
    G rising into tune". The same scenarios drive the Linux tests and the Mac
    end-to-end tests.
*   **`tuner-synth`** writes test-tone and synthetic WAVs.
    *   It writes the tones the Mac plays for goal G2.
    *   It writes the scenario WAVs, plus a JSON file of expected states, into
        the app's test-audio folder for the Mac tests.
*   **`tuner-trace`** prints one line per analysis frame for a WAV file, with
    the same fields as the debug overlay. This lets a debug capture from the
    phone be replayed on Linux.
*   **`scripts/test.sh`** runs the tests with the Swift 6.4.2 toolchain
    installed at `~/.local/share/swift-6.4.2`, or with `swift` on the Mac.
    It has two tiers; see the test strategy below.
*   **A pre-commit hook** blocks every `import` in `Sources/TunerCore`,
    except `import Darwin` and `import Glibc` in `Math.swift`. It runs the
    fast tier on every commit, and the full tier when detector code changes.

### Test strategy

There are no recordings with a known correct answer for now; see Future
Improvements. Correctness rests on synthetic signals, whose frequency is known
exactly, and on the G2 test tones played to the phone.

Tests run in four places.

| Where | Tier | Build | What | When |
|---|---|---|---|---|
| Linux | Fast | Debug | Arithmetic, YIN steps on clean tones, detector streaming behaviour, `classify`, `matchString`, `reduce`, system-event mapping, expiry | Every commit (pre-commit hook) |
| Linux | Full | Release | Fast tier, plus the goal suites (G3, G4, G5, lock), the scenarios, and the performance test | When detector files change (hook), at the end of each milestone, and with `scripts/test.sh --full` |
| Mac | Package | Debug | `swift test` on macOS: the fast tier through the Darwin math path | `scripts/mac-check.sh` |
| Mac | iOS Simulator | Debug | Integration tests: each scenario WAV is played through `FileAudioSource` → stream → `AnalysisActor` → `TunerModel`, checking the sequence of states | `scripts/mac-check.sh` |
| Mac | iOS Simulator | Debug | UI tests: the app is launched with the file source, then taps, swipes and readout labels are checked for each CUJ | `scripts/mac-check.sh --ui`, from milestone 5 and before each tagged install |

The full tier is tagged in swift-testing (`.slow`, `.performance`).
`scripts/test.sh` excludes those tags by default; `--full` runs everything in a
release build. The hook runs the full tier when a commit touches any of:

*   `YIN.swift`, `Detector.swift`, `StringMatch.swift`, `Math.swift` or
    `Constants.swift`;
*   `TunerTestSupport`.

The suites that back the goals (full tier):

*   **String identification (G3):** each string detuned from −180 to +180
    cents in 10-cent steps, with a weak fundamental and strong harmonics,
    is matched to the right string.
*   **Octave errors (G4):** each string with its fundamental 20 dB down or
    missing never reads as a different string in the needle zone.
*   **Steady lock:** a low E with high E and B ringing quietly in the
    background keeps the low E lock for the whole note.
*   **Guided wrong string (G5):** all 30 wrong (expected, plucked) pairs give
    "not this string".
*   **Scenarios:** each scripted scenario produces its expected sequence of
    states through `Detector` → `reduce` on Linux. The Mac integration and UI
    tests check the same sequences through the real app code.

Fast-tier tests that need no correct answer:

*   Resample a signal by an exact ratio: the reading shifts by exactly that
    many cents.
*   The result is the same at 44.1 and 48 kHz.
*   The result is the same with random chunk sizes, using a seeded generator
    and printing the seed if a test fails.
*   The result is the same at any loudness.

Pure functions in the fast tier: `reduce` (both modes, the locking rule, the
toggle, the guided-pass end on high E, no wrap on low E, pausing), `classify`,
`matchString`, the SystemEvent mapping, and `daysRemaining` have table-driven
tests.

The identification, octave-error, and wrong-string suites are written before
the detector.

## Alternatives Considered

### Interaction model

#### Alternative A: Fixed low-to-high walkthrough as the only mode

*   **Pros**:
    *   The app always knows which string to expect, so an octave error is
        caught by comparison ("not this string").
    *   Simpler detection: no string matching.
*   **Cons**:
    *   A swipe after every string.
    *   A second pass means stepping through all six strings again.
    *   The hands leave the guitar.
*   **Reason for Rejection**: Rejected by author: the brief chose this. During
    drafting the author found automatic detection gives a better everyday
    flow, because the detector already searches the full range. The
    walkthrough is kept as guided mode, for the case where auto mode fails
    (badly detuned or new strings).

#### Alternative B: Auto-detect only, no guided mode

*   **Pros**: one mode, the least UI, and nothing to explain.
*   **Cons**: a string more than about 190 cents off is matched to its
    neighbour, or shown as "unclear". The app can then tell the author to
    tune the wrong way, and there is no way to correct it.
*   **Reason for Rejection**: Rejected by author: new strings and a guitar
    left untouched for a long time are real cases that need a fallback.

#### Alternative C: Auto-detect, with tap-to-lock on any string

*   **Pros**: no separate mode screen; a tap fixes the target string.
*   **Cons**: lock and unlock are an invisible state that is easy to forget.
    It has no clear way back to auto mode, and no guided order for a fully
    detuned guitar.
*   **Reason for Rejection**: Rejected by author in favour of a separate guided
    mode behind one broken-string button.

#### Alternative D: Guided mode with wrap-around for a second pass

*   **Pros**: the whole tuning, two passes included, can stay in guided mode.
*   **Cons**: it duplicates what auto mode does well. After one guided pass
    every string is close enough for auto mode to match it.
*   **Reason for Rejection**: Rejected by author: one guided pass, then
    automatic return to auto mode.

#### Alternative E: Auto-advance in guided mode once a string is in tune

*   **Pros**: no swipe needed.
*   **Cons**: it fires too early when the pitch passes through the in-tune
    zone while the peg is being turned. The author loses control of when a
    string is "done".
*   **Reason for Rejection**: Rejected by author for this version. Swiping
    left on high E is also what ends the guided pass.

#### Alternative F: Naming the wrong string in guided mode ("that's D, not A")

*   **Pros**: more informative.
*   **Cons**: it needs reliable string identification inside guided mode,
    which is the case where pitches are far from targets.
*   **Reason for Rejection**: Rejected by author: "not this string" is enough,
    and auto mode already names strings.

### Pitch detection

#### Alternative G: aubio as a linked C library

*   **Pros**: mature and widely used, with three YIN variants. Builds on
    Linux, macOS and iOS.
*   **Cons**: GPL-3.0.
*   **Reason for Rejection**: Rejected by author: the app may go on the App
    Store under MIT. Using its command-line tool as a test oracle on
    recordings is deferred, together with recordings (Future Improvements).
    Its source code is not read.

#### Alternative H: AudioKit pitch tap

*   **Pros**: a ready-made component in a widely used iOS audio framework.
*   **Cons**:
    *   A large, Apple-only framework that can't be tested on Linux.
    *   Its tracker is FFT-based, with no demonstrated ±2-cent accuracy at
        82 Hz.
    *   It returns only a frequency, so the octave check and the confidence
        rules can't be built in.
*   **Reason for Rejection**: Rejected in review (concepts brief, round 1).

#### Alternative I: Small Swift pitch libraries (Beethoven, Pitchy)

*   **Pros**: Swift, MIT-licensed. Beethoven includes a YIN estimator.
*   **Cons**: likely unmaintained, and tied to AVFoundation and Accelerate,
    so they can't be tested on Linux.
*   **Reason for Rejection**: Rejected in review. They may be read for
    reference and credited in `THIRD_PARTY_NOTICES` if code is adapted.

#### Alternative J: sevagh/pitch-detection (C++, MIT)

*   **Pros**: YIN and MPM, permissive licence.
*   **Cons**: its author supports only Linux, and calling C++ from Swift adds
    build setup.
*   **Reason for Rejection**: Rejected in review as a dependency. It may be
    read for reference.

#### Alternative K: FFT peak picking

*   **Pros**: simple, and fast with Accelerate.
*   **Cons**:
    *   ±2 cents at 82 Hz needs seconds of audio per reading.
    *   It reports the wrong octave when the fundamental is weak.
    *   Accelerate doesn't exist on Linux.
*   **Reason for Rejection**: Rejected in review.

#### Alternative L: McLeod Pitch Method (MPM)

*   **Pros**: similar accuracy to YIN, with a different normalisation.
*   **Cons**: no advantage for this design. Its peak-picking rule doesn't map
    as directly onto the "shortest clear period" check.
*   **Reason for Rejection**: Rejected in review in favour of YIN, whose
    first-dip rule is the "shortest clear period" check.

#### Alternative M: Apple SoundAnalysis or AVAudioUnitTimePitch

*   **Pros**: built into iOS.
*   **Cons**: neither measures fundamental frequency.
*   **Reason for Rejection**: Rejected in review.

### iOS layer

#### Alternative N: Run analysis inside the tap callback

*   **Pros**: fewest moving parts, lowest delay.
*   **Cons**: the detector needs `@unchecked Sendable`, which turns off Swift
    6's thread-safety checks for it. Audio backs up if one analysis outlasts
    a chunk.
*   **Reason for Rejection**: Rejected by author in favour of a dedicated
    actor.

#### Alternative O: A serial DispatchQueue owns the detector

*   **Pros**: ordered processing, a familiar pattern.
*   **Cons**: also needs `@unchecked Sendable`. Swift can't prove the
    detector is only used on that queue.
*   **Reason for Rejection**: Rejected by author in favour of a dedicated
    actor. The actor's `AsyncStream` gives the same ordering with full
    compile-time checking.

#### Alternative P: Build timestamp for the expiry countdown

*   **Pros**: no undocumented file format.
*   **Cons**:
    *   It needs a build script in the Xcode project, edited by hand on the
        Mac.
    *   It only estimates the expiry; it doesn't read the actual date.
*   **Reason for Rejection**: Rejected in drafting in favour of reading
    `ExpirationDate` from `embedded.mobileprovision`, which hides the
    countdown if parsing fails. The concepts brief proposed the timestamp.

#### Alternative Q: A Mac test target that drives the real audio session

*   **Pros**: automated tests for permission, interruptions and route changes.
*   **Cons**: AVAudioSession doesn't exist on macOS, and the Simulator can't
    produce real interruptions or route changes.
*   **Reason for Rejection**: Rejected in review (concepts brief, round 2).
    During drafting the author chose file-driven integration and UI tests in
    the Simulator instead. They cover everything after the audio source.
    Session handling is checked by hand on the phone.

#### Alternative W: Simulator integration tests without UI tests

*   **Pros**: fast and repeatable. Covers the actor, the stream, `TunerModel`
    and Swift 6 concurrency.
*   **Cons**: the screen, gestures and the broken-string button go untested
    until the phone.
*   **Reason for Rejection**: Rejected by author in favour of integration plus
    UI tests.

#### Alternative X: macOS package test with AVFAudio only

*   **Pros**: cheap; no Xcode test targets.
*   **Cons**: it skips the app-layer code (`AnalysisActor`, `TunerModel`,
    views), where untested code is most likely to fail.
*   **Reason for Rejection**: Rejected by author.

### Verification and distribution

#### Alternative R: A reference tuner as ground truth

*   **Pros**: direct comparison on real plucks.
*   **Cons**: clip-on tuners are often off by 1–3 cents, and the author
    doesn't use one.
*   **Reason for Rejection**: Rejected by author: their ear decides (G1).
    Generated test tones give the objective check (G2).

#### Alternative S: The 5th/7th-fret harmonic method for checking by ear

*   **Pros**: a widely known way to check tuning by ear.
*   **Cons**: it tunes pure intervals, which are about 2 cents off equal
    temperament per string pair. A correct app would appear wrong.
*   **Reason for Rejection**: Rejected in review. Only octave and unison
    checks are used.

#### Alternative T2: Recordings with a known correct answer, and an aubio oracle

*   **Pros**:
    *   Tests on real phone audio: generated tones recorded on the phone
        (known frequency), and labelled real plucks.
    *   aubio's `aubiopitch` as an independent cross-check.
*   **Cons**: recording, labelling and keeping files in the repository add
    work before the app is even usable.
*   **Reason for Rejection**: Deferred by author. Kept as a future
    improvement.

#### Alternative T: Running aubio inside `swift test`

*   **Pros**: always up to date.
*   **Cons**: tests would fail on any machine without aubio installed,
    including the Mac.
*   **Reason for Rejection**: Rejected in review. Committed reference files
    are used instead.

#### Alternative U: TestFlight or a paid developer account now

*   **Pros**: one-year signing, no weekly reinstall.
*   **Cons**: $99 per year.
*   **Reason for Rejection**: Rejected by author for this version. The paid
    account is the fallback if the weekly reinstall stops the app being used.
    AltStore/SideStore were deferred by author.

#### Alternative V: Running the app in a macOS VM to tune

*   **Pros**: no phone needed during development.
*   **Cons**:
    *   The virtual sound device can resample and delay audio.
    *   macOS on non-Apple hardware breaks Apple's licence terms.
*   **Reason for Rejection**: Rejected by author. The iPhone is the only
    device whose readings count.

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
    *   In auto mode, the string is matched on the first rough reading of a
        pluck, so the string label appears right away.
    *   A settled reading appears about 750 ms after a pluck, with the
        starting constants.
    *   Both are measured in milestone 3 and tuned in milestone 4.
*   **Accessibility:** VoiceOver labels on the string labels, the readout, and
    the broken-string button. The display states are also given in text, not
    only by colour.
*   **Rollout and rollback:**
    *   Only tagged commits (`device-YYYYMMDD`) are installed on the phone.
    *   Rolling back means rebuilding an earlier tag in Xcode.
    *   No data is saved, so there is nothing to migrate.

--------------------------------------------------------------------------------

### Additional Resources

*   `concepts_brief.md`: the brainstorm brief and two rounds of review
    findings.
*   A. de Cheveigné and H. Kawahara, "YIN, a fundamental frequency estimator
    for speech and music", J. Acoust. Soc. Am. 111(4), 2002.
*   aubio 0.4.9 `aubiopitch` (Debian package `aubio-tools`), considered as a
    test oracle and deferred.

### Future Improvements

*   **Paid developer account:** one-year signing, if the weekly reinstall gets
    in the way of using the app.
*   **App Store release:** this needs privacy labels ("Data Not Collected"),
    App Review, and moving from the `.dev` bundle ID.
*   **Auto-advance in guided mode:** revisit if swiping gets annoying.
*   **`AVAudioSinkNode`:** if `installTap` chunks turn out too slow (Q1).
*   **Recordings with a known correct answer:**
    *   generated tones recorded on the phone, checked against their known
        frequency;
    *   labelled real plucks, checked for string and display state;
    *   an `aubiopitch` cross-check on both, through committed reference
        files.

    The concepts brief and the draft's earlier versions described this
    (Alternative T2).
*   **Other tunings:** the tuning is already a data list, so drop D or open
    tunings would mostly mean adding a picker.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

Paths are relative to the repository root. "Agent" means the coding agent on
the Linux VM. "Author" means work done by hand on the Mac or iPhone. No file
contains code in this document. Signatures and pseudocode only.

### Build order (milestones)

| # | Milestone | Done when |
|---|---|---|
| 1 | Toolchain and skeleton | `scripts/test.sh` passes on Linux with Swift 6.4.2; pre-commit hook installed |
| 2 | Core on synthetic signals | Fast and full tiers pass on Linux: suites G3, G4, G5, lock, scenarios, pure functions |
| 3 | First iPhone build | `mac-check.sh` passes, including Simulator integration tests; app shows raw Hz/cents with overlay and capture on the phone; chunk interval measured |
| 4 | Detector on the phone | G2 test tones read on the phone with the overlay; detector constants retuned; full tier still passes |
| 5 | Interaction | Both modes, all display states, expiry countdown, VoiceOver; `mac-check.sh --ui` passes; display constants retuned |
| 6 | Acceptance | G2 on the iPhone, then G1 over 7 days |

Milestone 1 already has a head start: Swift 6.4.2 is installed at
`~/.local/share/swift-6.4.2` and was checked with a probe package.

### Linux → Mac → iPhone workflow

Every change goes through three stages, in this order. A stage only starts
when the one before it passes.

```text
 Stage 1: Linux VM (agent)        Stage 2: Mac (author)               Stage 3: iPhone (author)
 ───────────────────────────      ──────────────────────────────      ─────────────────────────
 write code                       git pull                            tag-device-build.sh
 scripts/test.sh                  scripts/mac-check.sh                Xcode → Run on iPhone
 pre-commit hook                    · swift test (Darwin path)        device checklist        
 git push                           · xcodebuild for iOS              play / capture / read overlay
                                  Xcode Previews: all states
                                  optional: run on Mac or Simulator
                                    for flow only (no readings)
        ▲                                     │                                    │
        └──────── mac-check.log, captures, notes go back by git push / paste ──────┘
```

**Stage 1, Linux (agent):**

*   Writes code and runs `scripts/test.sh`, or `--full` for detector work. The
    pre-commit hook blocks the commit if a test fails.
*   Regenerates the scenario WAVs with `tuner-synth` when scenarios change.
*   Pushes to the working branch.
*   Can't compile the iOS layer or its tests (`App/`), so it says in each
    push message which of those files changed and need a Mac check.

**Stage 2, Mac (author):**

1.  `git pull`, then run `scripts/mac-check.sh` (`scripts/`). It runs:
    *   `swift test`. This is the same suite as Linux, but through the
        `Darwin` branch of `Math.swift`. It is the first time that branch is
        exercised.
    *   `xcodebuild build -project App/FreeAsInGuitar.xcodeproj -scheme
        FreeAsInGuitar -destination 'generic/platform=iOS'`. This is the
        first time the iOS layer is compiled.
    *   `xcodebuild test` on an iPhone Simulator: the integration tests play
        each scenario WAV through the real app pipeline.
    *   With `--ui`, also the UI tests, which run the CUJs on screen with the
        file source.

    It writes both results to `mac-check.log` at the repository root. The
    file is committed and pushed, so the agent can read it with `git pull`.
    Pasting its last 50 lines into the chat works too.
2.  Open Xcode and look through the `#Preview`s in `TunerView.swift`. There
    is one preview per display state in both modes.
3.  Optional: run the app on the Mac (My Mac, "Designed for iPad") or in the
    iOS Simulator. This checks the flow:
    *   the permission prompt;
    *   the broken-string button;
    *   swipes and taps in guided mode;
    *   swiping left on high E returning to auto mode;
    *   the denied-permission screen.

    Pitch readings on the Mac are ignored. Its microphone and audio path
    aren't the phone's.

If step 1 fails, the agent fixes the problem on Linux and the cycle
repeats. Nothing goes to the phone until `mac-check.sh` passes.

**Stage 3, iPhone (author):**

1.  Run `scripts/tag-device-build.sh`, then Xcode → Run, with the iPhone
    as the destination.
2.  Go through the device checklist (`docs/device-checklist.md`). Use the
    debug overlay to read values on screen.
3.  Send observations back as notes in the chat. If something looks wrong,
    use the Capture button and AirDrop the file to the Mac, then push it.
    The agent replays it with `tuner-trace`.

No network is needed on the phone at any point. The app makes no network
connections. AirDrop and a USB cable both work offline.

### Target Files to Create/Modify

#### Repository root

##### 1. `Package.swift` (Create)

*   **Type / Scope**: SwiftPM manifest.
*   **Proposed Changes**:
    *   `// swift-tools-version:6.4`, `swiftLanguageModes: [.v6]`.
    *   `platforms: [.iOS(.v17), .macOS(.v14)]`. The Linux build ignores
        these.
    *   Products:
        *   library `TunerCore`, the only product the iOS app links;
        *   executables `tuner-trace` and `tuner-synth`.
    *   Targets:
        *   `TunerCore` with no dependencies;
        *   `TunerTestSupport`, depending on `TunerCore`;
        *   `tuner-trace` and `tuner-synth`, depending on `TunerCore` and
            `TunerTestSupport`;
        *   test target `TunerCoreTests`, depending on `TunerCore` and
            `TunerTestSupport`.
    *   `TunerTestSupport` is also a library product, so the Xcode
        integration-test target can use the scenarios.
    *   No external package dependencies.
*   **Why**: the core has to build the same way on Linux and in Xcode. The
    app target links only `TunerCore`, so test and tool code never ship.

##### 2. `.swift-version` (Create)

*   **Proposed Changes**: contains `6.4.2`.
*   **Why**: records the pinned version, matching the Mac's Xcode 27.2. Tools
    like swiftly read this file.

##### 3. `.gitignore` (Create)

*   **Proposed Changes**: `.build/`, `.swiftpm/`, `*.xcuserstate`,
    `xcuserdata/`, `DerivedData/`, `.DS_Store`, `captures/`.
*   **Why**: keeps build output and per-user Xcode state out of git.

##### 4. `LICENSE` (Create)

*   **Proposed Changes**: MIT licence text, "Copyright (c) 2026 Adam Roe".
*   **Why**: G9; required before the repository is public.

##### 5. `THIRD_PARTY_NOTICES` (Create)

*   **Proposed Changes**:
    *   A header explaining the file's purpose.
    *   It lists no third-party code at first.
    *   If code is adapted from Beethoven or sevagh/pitch-detection (both
        MIT), their copyright and licence text are added here.
*   **Why**: G9, and the attribution rule from the brief.

##### 6. `README.md` (Modify)

*   **Proposed Changes**: keep the current motivation paragraph. Add:
    *   what the app does, covering both modes;
    *   the repository layout;
    *   how to run the tests on Linux and on the Mac;
    *   how to create the Xcode project (summary of the
        `App/FreeAsInGuitar.xcodeproj` entry below);
    *   how to install on the iPhone with free signing;
    *   the test tiers and the Mac checks;
    *   a link to the design doc.
*   **Why**: the only entry point for a new session or a reader on GitHub.

#### TunerCore library (`Sources/TunerCore/`)

Rule for every file in this target: no `import` statements, except in
`Math.swift`. The pre-commit hook enforces this.

##### 7. `Sources/TunerCore/Math.swift` (Create)

*   **Proposed Changes**:
    *   A conditional import: `Darwin` on Apple platforms, `Glibc` on Linux.
        Any other platform fails with a compile error.
    *   Internal wrappers `log2(_ x: Double) -> Double` and
        `exp2(_ x: Double) -> Double`.
    *   `cents(_ hz: Double, relativeTo ref: Double) -> Double` = `1200 ×
        log2(hz / ref)`.
    *   `hz(_ ref: Double, offsetCents: Double) -> Double` = `ref × exp2(cents
        / 1200)`.
*   **Why**: the author's decision (option A). The core needs `log2` and
    `exp2`, and Swift's standard library doesn't provide them.

##### 8. `Sources/TunerCore/Tuning.swift` (Create)

*   **Proposed Changes**:
    *   `public struct GuitarString: Equatable, Sendable`, with `name` ("E2"
        and so on), a `label` for display ("Low E", "A", "D", "G", "B",
        "High E"), and `hz`.
    *   `public enum Tuning`, with a static `a4 = 440.0` and a static
        `standard: [GuitarString]`. Each frequency is computed as
        `a4 × 2^(semitonesFromA4 / 12)`, with semitones −29, −24, −19,
        −14, −10, −5.
*   **Why**: the single source of the six targets. Navigation and matching
    use `standard.count`.

##### 9. `Sources/TunerCore/Constants.swift` (Create)

*   **Proposed Changes**: a public enum `TunerConstants`, with one static
    `let` per value. Each has a doc comment giving the unit and the
    milestone that retunes it:

    | Constant | Starting value | Retuned in |
    |---|---|---|
    | `windowSeconds` | 2048 / 48000 s | 4 |
    | `hopSeconds` | 256 / 48000 s | 4 |
    | `yinThreshold` | 0.15 | 4 |
    | `octaveCheckMargin` | 0.1 (normalised dip difference) | 4 |
    | `minHz` / `maxHz` | 65 / 400 Hz | 4 |
    | `onsetRiseDB` | 6 dB rise in frame loudness vs. the previous 50 ms | 4 |
    | `silenceDBFS` | −50 dBFS | 4 |
    | `confidenceFloor` | 0.8 | 4 |
    | `settleSkipSeconds` | 0.25 | 4 |
    | `settleSpanSeconds` | 0.5 | 4 |
    | `holdSeconds` | 1.0 | 4 |
    | `needleZoneCents` | 50 | 5 |
    | `limitCents` | 190 (direction, match and "not this string" limit) | 5 |
    | `inTuneCents` | 3 | 5 |
    | `analysisQueueDepth` | 16 chunks | 3 |

    Window and hop are stored in seconds and converted to samples for the
    actual sample rate. They are rounded to whole samples, with the window
    rounded to an even number.
*   **Why**: one place to retune values. Tests use these names, never
    literal numbers.

##### 10. `Sources/TunerCore/RingBuffer.swift` (Create)

*   **Proposed Changes**: internal `struct RingBuffer` with a fixed capacity
    of `[Float]`.
    *   `append(contentsOf:)`.
    *   `count`.
    *   `copyLatest(_ n: Int, into: inout [Float])`.
    *   `removeAll()`.

    It never allocates after it is created.
*   **Why**: the detector accepts chunks of any size and reads overlapping
    windows. Avoiding allocation keeps analysis time steady.

##### 11. `Sources/TunerCore/YIN.swift` (Create)

*   **Proposed Changes**: internal pure functions working on a window
    `[Float]`.
    *   `difference(window, maxLag) -> [Float]`, step 2 of the paper.
    *   `cumulativeMeanNormalized(diff) -> [Float]`, step 3.
    *   `firstDip(cmnd, minLag, maxLag, threshold) -> Int?`. It finds the
        first lag below the threshold, then follows the curve down to that
        dip's local minimum (step 4).
    *   `octaveCheck(cmnd, lag, margin) -> Int`. It returns `2 × lag` only
        if `cmnd[2 × lag] < cmnd[lag] − margin` and `2 × lag ≤ maxLag`.
        Otherwise it returns `lag`.
    *   `parabolicLag(diff, lag) -> Double`. A parabola is fitted through
        the *raw* difference values at lag−1, lag and lag+1 (step 5).
    *   `analyze(window, sampleRate) -> Frame?`. It combines the steps
        above and returns `Frame { hz, confidence = 1 − cmnd[lag], lag,
        octaveCheckFired, rmsDBFS }`.
*   **Why**: Technical Plan steps 3–5. Separate pure functions let each step
    be tested on its own.

##### 12. `Sources/TunerCore/Detector.swift` (Create)

*   **Proposed Changes**: `public struct Detector`.
    *   `init(sampleRate: Double)`.
    *   `mutating process(chunk: [Float]) -> Reading?`.
    *   `mutating reset()`.

    Internal state:
    *   the ring buffer;
    *   the count of samples since the last hop;
    *   the sample clock;
    *   `pluckID`;
    *   the loudness history for onset detection;
    *   the settle window, a small array of frame frequencies;
    *   the last reading and the time it was made, for the hold.

    Logic for each hop, in pseudocode:

    ```text
    frame = analyze(latest window)
    if frame.rms rose by onsetRiseDB: pluckID += 1, settleWindow = [], onsetClock = now
    if frame is nil or rms < silenceDBFS or confidence < confidenceFloor:
        if now - lastReadingClock < hold: return lastReading   (unchanged)
        else: return Reading.noSignal
    phase = (now - onsetClock < settleSkip) ? .rough : .settled
    if settled: settleWindow.append(frame.hz), keep last settleSpan seconds
    hz = settled ? median(settleWindow) : frame.hz
    return Reading(hz, confidence, phase, pluckID, debug)
    ```

    When several hops finish in one call, only the reading from the last hop
    is returned.
*   **Why**: Technical Plan steps 1, 2, 6 and 7. Time is counted in samples,
    so tests are exact.

##### 13. `Sources/TunerCore/Reading.swift` (Create)

*   **Proposed Changes**:
    *   `public struct Reading: Equatable, Sendable`, with:
        *   `hz: Double?`, which is `nil` for no signal;
        *   `confidence`;
        *   `phase: Phase` (`.rough`, `.settled`);
        *   `pluckID: Int`;
        *   `debug: ReadingDebug` (`lag`, `octaveCheckFired`, `rmsDBFS`).
    *   A static `noSignal(pluckID:)`.
*   **Why**: the only value that crosses from analysis to the UI.

##### 14. `Sources/TunerCore/StringMatch.swift` (Create)

*   **Proposed Changes**: `public func matchString(hz: Double, in tuning:
    [GuitarString] = Tuning.standard, limit: Double = TunerConstants.limitCents)
    -> (string: GuitarString, cents: Double)?`. It returns the nearest
    string by absolute cents, or `nil` if that string is more than `limit`
    away.
*   **Why**: auto-mode identification (G3).

##### 15. `Sources/TunerCore/Classify.swift` (Create)

*   **Proposed Changes**:
    *   `public enum Display: Equatable, Sendable`, with these cases:
        *   `.needle(string, cents, inTune, settled)`;
        *   `.tuneUp(string)`, `.tuneDown(string)`;
        *   `.notThisString(expected)`;
        *   `.unclear`;
        *   `.waiting`, which shows "play a string";
        *   `.noSignal`.
    *   `public func classify(hz: Double, target: GuitarString, settled:
        Bool) -> Display`, which applies the zones table from the Technical
        Plan.
*   **Why**: one shared mapping from pitch to display state, for both modes.

##### 16. `Sources/TunerCore/TunerState.swift` (Create)

*   **Proposed Changes**:
    *   `public struct TunerState: Equatable`, with `mode`, `listening` and
        `display`.
    *   `public enum Mode`, with `auto(locked: Lock?)` and `guided(index:
        Int)`.
    *   `public struct Lock`, with `string` and `pluckID`.
    *   `public enum Listening`, with `permissionUnknown`, `listening`,
        `paused` and `permissionDenied`.
    *   `public enum Event`, with the event list from the Technical Plan.
    *   `public enum Effect`, with `startAudio`, `stopAudio`,
        `resetDetector`, `requestPermission` and `openSettings`.
    *   `TunerState.initial`, which is `auto(locked: nil)`,
        `permissionUnknown` and `.waiting`.
*   **Why**: plain values that `reduce` works on and SwiftUI draws.

##### 17. `Sources/TunerCore/Reduce.swift` (Create)

*   **Proposed Changes**: `public func reduce(_ state: TunerState, _ event:
    Event) -> (TunerState, [Effect])`. It implements these rules from the
    Technical Plan:
    *   the per-pluck lock;
    *   `toggleGuided`;
    *   no wrap-around;
    *   swiping left on high E returns to auto mode;
    *   swipes and taps are ignored in auto mode;
    *   pause and resume;
    *   permission.

    Two additions:
    *   On launch, `TunerModel` sends `.appLaunched`. That returns
        `requestPermission` if the permission is unknown, or `startAudio`
        if it has been granted.
    *   A reading of `noSignal` releases the auto-mode lock and shows
        `.waiting` if nothing was locked, or `.noSignal` if a lock was
        released.
*   **Why**: all interaction logic in one tested function (G7).

##### 18. `Sources/TunerCore/SystemEvents.swift` (Create)

*   **Proposed Changes**: plain enums mirroring the iOS values, with no
    Apple types:
    *   `InterruptionKind` (`began`, `ended`);
    *   `RouteChangeReason`, with the cases the app reacts to and `other`.

    Two functions:
    *   `public func event(forInterruption:shouldResume:) -> Event`;
    *   `public func event(forRouteChange:newSampleRate:oldSampleRate:)
        -> Event?`. It returns `sampleRateChanged` only if the rate really
        changed.
*   **Why**: keeps the decision logic for system notifications testable on
    Linux (Technical Plan, iOS layer).

##### 19. `Sources/TunerCore/Expiry.swift` (Create)

*   **Proposed Changes**: `public func daysRemaining(expirationEpochSeconds:
    Double, nowEpochSeconds: Double) -> Int`. It is rounded down and never
    below 0.
*   **Why**: G8. Times are passed as seconds since 1970 because `Date` is a
    Foundation type.

#### Test support and tools

##### 20. `Sources/TunerTestSupport/WAV.swift` (Create)

*   **Proposed Changes**: imports Foundation.
    *   `readWAV(url) throws -> (samples: [Float], sampleRate: Double)`. It
        reads RIFF/WAVE with PCM16, float32 and WAVE_FORMAT_EXTENSIBLE, and
        takes channel 0 if there are several. Unknown chunks are skipped.
    *   `writeWAV(url, samples, sampleRate)`, writing mono float32.
*   **Why**: generated tones, scenario audio and debug captures are WAV
    files, and AVAudioFile doesn't exist on Linux.

##### 21. `Sources/TunerTestSupport/SignalGenerator.swift` (Create)

*   **Proposed Changes**: `struct Pluck` describes a test signal:
    *   `f0`, `sampleRate`, `duration`;
    *   `harmonicLevelsDB: [Double]`, where index 0 is the fundamental and a
        value of −∞ leaves it out;
    *   `inharmonicityB`;
    *   `decaySeconds`;
    *   `attackGlideCents` and `attackGlideSeconds`;
    *   `noiseDBFS`;
    *   `background: [(f0, levelDB)]`, for strings ringing along quietly;
    *   `seed`.

    `func render(_ pluck: Pluck) -> [Float]`. A preset
    `Pluck.phoneLike(f0:)` gives a fundamental 15 dB below harmonics 2 and
    3, B = 5e-5, 2 s decay, and +5 cents over 0.3 s of glide.

    `func sine(f0, sampleRate, duration) -> [Float]`.
*   **Why**: the synthetic signals behind suites G3, G4, G5, the lock suite
    and the scenarios.

##### 22. `Sources/TunerTestSupport/SeededRandom.swift` (Create)

*   **Proposed Changes**: `struct SplitMix64: RandomNumberGenerator`, with a
    `seed` property.
*   **Why**: random chunk sizes and noise that repeat exactly. A failing
    test prints its seed.

##### 23. `Sources/TunerTestSupport/Scenarios.swift` (Create)

*   **Proposed Changes**: `struct Scenario: Codable`, with:
    *   `name`;
    *   `mode`: auto, or guided starting on a given string;
    *   `steps`: a list of `Pluck`s, pauses, and UI events (`toggleGuided`,
        `swipeNext`, `tap(i)`);
    *   `expected`: the sequence of `Display` cases (with string and cents
        range) that must appear, in order, while it plays. Repeats are
        collapsed.

    `static let all: [Scenario]` defines at least these:
    1.  auto: low E in tune;
    2.  auto: low E 30 cents flat, then gliding into tune;
    3.  auto: low E, then A 20 cents sharp (the lock moves);
    4.  auto: G 400 cents flat reads "D, tune down" (the CUJ 3 trap);
    5.  auto: a pitch in an unclear band;
    6.  guided: toggle, tap G, slack G rising from "not this string" to
        "tune up" to the needle;
    7.  guided: high E plucked while low E is expected gives "not this
        string";
    8.  guided: swipe to high E, then swipe left returns to auto;
    9.  silence gives "play a string".

    `func render(_ scenario: Scenario, sampleRate:) -> (audio: [Float],
    events: [(sampleOffset, Event)])`.
*   **Why**: one definition of each end-to-end case, checked on Linux
    (`ScenarioTests`) and on the Mac (integration and UI tests).

##### 24. `Sources/tuner-synth/main.swift` (Create)

*   **Proposed Changes**: a command-line tool, using `CommandLine.arguments`
    with no argument-parsing dependency.
    *   `tuner-synth tones <outdir>` writes 12 WAVs: a sine and a
        `Pluck.phoneLike` tone for each of the six exact targets, 4 s each,
        at 48 kHz.
    *   `tuner-synth pluck --f0 <hz> [--fund-db <db>] [--out <file>]` writes a
        single custom signal.
    *   `tuner-synth scenarios <outdir>` writes one 16-bit mono 48 kHz WAV per
        scenario, plus `scenarios.json` (steps, event times, expected
        states). Total under 3 MB. The agent runs it into
        `App/FreeAsInGuitarTestAudio/` and commits the output.
*   **Why**: G2's playback tones, made on the VM and played with `afplay` on
    the Mac. The audio for the Mac integration and UI tests. Also used to
    debug detector behaviour.

##### 25. `Sources/tuner-trace/main.swift` (Create)

*   **Proposed Changes**: `tuner-trace <file.wav> [--chunk N]`. It runs the
    `Detector` over the file and prints one tab-separated line per reading:
    time, Hz, cents, nearest string, confidence, phase, pluckID, lag,
    octave-check flag, and RMS. At the end it runs `reduce` in auto mode and
    prints the final `Display`.
*   **Why**: replays debug captures from the phone on Linux. The fields match
    the debug overlay.

#### Tests (`Tests/TunerCoreTests/`)

All tests use swift-testing (`@Test`, `#expect`). Expected values come from
`TunerConstants` and `Tuning.standard`, never from literal numbers. Tests in
the full tier carry the `.slow` or `.performance` tag (see `Tags.swift`).

##### 26. `MathTests.swift` (Create)

*   **Proposed Changes**:
    *   `cents` of an octave is exactly 1200 (within 1e-9).
    *   `hz(cents(x))` gives back x.
    *   Known values: A4 ↔ E4 is −500 cents.
*   **Why**: every reading depends on these.

##### 27. `TuningTests.swift` (Create)

*   **Proposed Changes**: the six frequencies match the table in Goals to
    within 0.0001 Hz. Adjacent gaps are 500, 500, 500, 400 and 500 cents.
*   **Why**: guards the targets and the gap assumptions behind
    `limitCents`.

##### 28. `ConstantsTests.swift` (Create)

*   **Proposed Changes**:
    *   `limitCents < 200`.
    *   `needleZoneCents < limitCents`.
    *   `inTuneCents < needleZoneCents`.
    *   `minHz` sits more than `limitCents` below E2.
    *   `maxHz` sits more than `limitCents` above E4.
*   **Why**: the relationships the design depends on stay true after
    retuning.

##### 29. `YINTests.swift` (Create)

*   **Proposed Changes**:
    *   Clean sines at each target: `analyze` is within 0.1 cents.
    *   The parabola beats whole-lag precision on E4.
    *   `firstDip` returns nil on white noise.
    *   `octaveCheck` keeps the lag for a clean E4 sine and for a full
        harmonic E2. It doubles the lag for an E2 with its fundamental and
        odd harmonics removed.
*   **Why**: unit coverage for each step, including both directions of the
    octave check.

##### 30. `DetectorTests.swift` (Create)

*   **Proposed Changes**:
    *   The same signal gives the same settled reading within 0.1 cents:
        *   at 44.1 and 48 kHz;
        *   with chunk sizes 1, 64, 4800 and seeded random sizes;
        *   at −40 and −6 dBFS.
    *   Onset raises `pluckID` once per pluck.
    *   `.rough` before `settleSkip`, `.settled` after.
    *   The hold lasts exactly `holdSeconds` of samples, then `noSignal`.
    *   Resampling a `phoneLike` signal by the ratio for +2.00 cents raises
        the reading by 2.00 ± 0.05 cents.
    *   A release build processes 10 s of 48 kHz audio in under 1 s. This
        test is tagged `.performance` and runs in the full tier.
*   **Why**: the tests that need no correct answer, plus the timing check.

##### 31. `IdentificationTests.swift` (Create)

*   **Proposed Changes**: suite G3. For each string, offsets from
    −(limit−10) to +(limit−10) in 10-cent steps, using `Pluck.phoneLike`.
    `matchString` on the settled reading returns that string, and the cents
    are within 0.5 of the offset.
*   **Why**: G3. Tagged `.slow`.

##### 32. `OctaveErrorTests.swift` (Create)

*   **Proposed Changes**: suite G4. For each string, with the fundamental at
    −20 dB and with it missing, the settled reading is either the right
    string or `.unclear`/`.noSignal`. It is never `.needle` on another
    string. The specific pairs E2→E4, E2→B3 and A2→E4 are named tests.
*   **Why**: G4, the main risk in auto mode. Tagged `.slow`.

##### 33. `GuidedWrongStringTests.swift` (Create)

*   **Proposed Changes**: suite G5. For all 30 (expected, plucked) pairs with
    expected ≠ plucked, running guided mode through `reduce` never gives
    `.needle`, `.tuneUp` or `.tuneDown`. It always gives `.notThisString`
    (or `.noSignal`).
*   **Why**: G5. Tagged `.slow`.

##### 34. `LockTests.swift` (Create)

*   **Proposed Changes**:
    *   A low E pluck with high E and B ringing at −25 dB keeps the E2 lock
        for the whole note.
    *   A new pluck on A moves the lock.
    *   Silence releases it.
    *   A lock stays put while the pitch glides 40 cents, as a peg is
        turned.
*   **Why**: Q4 on synthetic signals. Tagged `.slow`. Real playing is checked
    on the phone in milestone 4.

##### 35. `ClassifyAndMatchTests.swift` (Create)

*   **Proposed Changes**: table-driven tests.
    *   The boundaries at ±`needleZoneCents`, ±`limitCents` and
        ±`inTuneCents`.
    *   The unclear bands: 190–310 cents above each lower string of a
        500-cent gap, 190–210 above G3, and below or above the range.
    *   The examples from CUJ 3: G −400 reads "D, tune down" and G +300
        reads "B, tune up".
*   **Why**: pins the figures in the Technical Plan.

##### 36. `ReduceTests.swift` (Create)

*   **Proposed Changes**: table-driven tests over (state, event) → (state,
    effects). They cover:
    *   launch with permission unknown, granted and denied;
    *   locking and releasing;
    *   toggling between modes;
    *   swipes at both ends;
    *   swiping left on high E returns to auto mode;
    *   taps;
    *   swipes ignored in auto mode;
    *   interruption with shouldResume true and false;
    *   background and foreground;
    *   a sample rate change returns `resetDetector`.
*   **Why**: every CUJ step is a row in this table.

##### 37. `SystemEventsAndExpiryTests.swift` (Create)

*   **Proposed Changes**:
    *   The interruption and route-change mapping.
    *   `daysRemaining` at 0, 1, 6.9, and in the past.
*   **Why**: the logic of the iOS adapter, tested on Linux.

##### 38. `ScenarioTests.swift` (Create)

*   **Proposed Changes**: for each `Scenario.all`, render it at 48 kHz,
    feed the audio in 1024-sample chunks through `Detector`, and send the
    scripted UI events to `reduce` at their sample offsets. Check that the
    collapsed sequence of `Display` values matches `expected`. Tagged
    `.slow`.

    Also checks that `App/FreeAsInGuitarTestAudio/scenarios.json` matches
    `Scenario.all`. The committed WAVs can't then drift from the definitions.
*   **Why**: the Linux half of the end-to-end tests. If a scenario fails
    here, the Mac tests would fail too.

##### 39. `Tags.swift` (Create)

*   **Proposed Changes**: declares the swift-testing tags `.slow` and
    `.performance`.
*   **Why**: lets `scripts/test.sh` run the fast tier by default
    (`--skip-tag`-style filtering) and everything with `--full`.

#### Scripts

##### 40. `scripts/` (Create)

*   **Proposed Changes**:
    *   `test.sh [--full]`:
        *   uses `~/.local/share/swift-6.4.2/usr/bin/swift` on Linux if it
            exists, otherwise `swift` on `PATH`;
        *   by default, `swift build` and `swift test` in debug, skipping
            tests tagged `.slow` and `.performance` (the fast tier);
        *   with `--full`, `swift test -c release` with every test;
        *   exits non-zero on any failure.
    *   `check-core-imports.sh`: fails if any file in `Sources/TunerCore`
        has an `import`, except `import Darwin` and `import Glibc` in
        `Math.swift`.
    *   `pre-commit`:
        *   runs `check-core-imports.sh`;
        *   runs `test.sh --full` if the staged files include
            `Sources/TunerCore/{YIN,Detector,StringMatch,Math,Constants}.swift`
            or anything in `Sources/TunerTestSupport/`;
        *   otherwise runs `test.sh`.
    *   `install-hooks.sh`: links `pre-commit` into `.git/hooks/`. Run once
        on each machine.
    *   `make-test-audio.sh`: runs `tuner-synth scenarios
        App/FreeAsInGuitarTestAudio/`. The agent runs it on Linux whenever
        `Scenarios.swift` changes, and commits the output.
    *   `tag-device-build.sh`:
        *   Writes today's tag name (`device-YYYYMMDD`) into
            `App/FreeAsInGuitar/BuildInfo.swift`.
        *   Commits it, then creates the git tag.
        *   The author runs it on the Mac before each install.
    *   `mac-check.sh [--ui]`, for the Mac only:
        1.  Runs `scripts/check-core-imports.sh` and `scripts/test.sh` (the
            fast tier, through the Darwin math path).
        2.  Runs `xcodebuild build -project App/FreeAsInGuitar.xcodeproj
            -scheme FreeAsInGuitar -destination 'generic/platform=iOS'
            CODE_SIGNING_ALLOWED=NO -quiet`. This only compiles. Signing is
            turned off so it doesn't depend on the free account's
            certificate.
        3.  Picks the newest available iPhone Simulator with `xcrun simctl
            list devices available` and runs `xcodebuild test` on it, with
            `-only-testing:FreeAsInGuitarTests` (the integration tests).
            With `--ui`, it also runs `-only-testing:FreeAsInGuitarUITests`.
        4.  Writes `mac-check.log`. The log starts with a header giving the
            date, the git commit, `xcodebuild -version`, `swift --version`
            and the Simulator used. Then come the test summary and the errors
            and warnings (filtered with `grep -E "error:|warning:|failed"`),
            with the full output at the end.
        5.  Exits non-zero if any step failed.
        6.  Prints a reminder to commit and push the log.
*   **Why**: the same commands on both machines, and the commit-time check
    from G7. `mac-check.sh` is how Mac compile results get back to the
    agent, which can't compile the iOS layer.

#### iOS app (`App/`)

The author creates the project once on the Mac. After that, the agent writes
Swift files into `App/FreeAsInGuitar/`. That folder is a folder-synchronized
group, so new files need no project-file edits.

##### 41. `App/FreeAsInGuitar.xcodeproj` (Create, author, on the Mac)

*   **Proposed Changes**: in Xcode 27.2:
    1.  File → New → Project → iOS App, with:
        *   name `FreeAsInGuitar`;
        *   interface SwiftUI, language Swift;
        *   no Core Data;
        *   "Include Tests" checked, which creates a unit test target
            `FreeAsInGuitarTests` hosted in the app and a UI test target
            `FreeAsInGuitarUITests`, both using Swift Testing / XCTest;
        *   saved in `App/`.
    2.  Set the deployment target to iOS 17.0.
    3.  Set the bundle identifier to
        `io.github.dradamroe.elephant-goldfish-guitar-tuner.dev` and the
        display name to `FreeAsInGuitar`.
    4.  Choose the author's Personal Team for signing.
    5.  In the target's Info tab, add `NSMicrophoneUsageDescription`: "The
        tuner listens to your guitar through the microphone. Audio never
        leaves your phone."
    6.  Add the local package: File → Add Package Dependencies → Add
        Local… → the repository root.
        *   Link `TunerCore` to the app target.
        *   Link `TunerCore` and `TunerTestSupport` to `FreeAsInGuitarTests`.
        *   Link nothing to `FreeAsInGuitarUITests`.
    7.  Add the folder `App/FreeAsInGuitarTestAudio/` to the app target as a
        folder reference ("Create folder references"). Its WAVs then ship in
        the app bundle, where the file source and the UI tests find them.
        This is under 3 MB, and only debug builds read it.
    8.  Keep Xcode's default Swift 6 language mode and default main-actor
        isolation.
    9.  Delete the generated `ContentView.swift` and the placeholder test
        files. The agent writes their replacements.
*   **Why**: Xcode project files can't be edited safely from Linux. Doing it
    once by hand, with these exact settings, avoids that.

##### 42. `App/FreeAsInGuitar/FreeAsInGuitarApp.swift` (Create)

*   **Proposed Changes**: the `@main` app.
    *   Creates the `AudioSource`: `AudioInput` normally, or, in debug builds
        launched with `-audioSource file:…`, a `FileAudioSource` at
        real-time pace with the named WAVs.
    *   Creates the `AnalysisActor` and the `TunerModel`.
    *   Shows `TunerView`.
    *   Watches `scenePhase` and sends `backgrounded` or `foregrounded`.
    *   Sends `.appLaunched` once.
*   **Why**: the composition root. It contains no logic.

##### 43. `App/FreeAsInGuitar/TunerModel.swift` (Create)

*   **Proposed Changes**: `@MainActor @Observable final class TunerModel`.
    *   `state: TunerState`.
    *   `send(_ event: Event)`, which runs `reduce`, stores the state and
        carries out the effects:
        *   `startAudio` and `stopAudio` → the `AudioSource`;
        *   `resetDetector` → `await analysis.reset()`;
        *   `requestPermission` → `AudioSource.requestPermission`, whose
            result is sent as an event;
        *   `openSettings` → `UIApplication.openSettingsURLString`.
    *   Sets `UIApplication.shared.isIdleTimerDisabled` to match
        `state.listening == .listening`.
    *   In debug builds, holds the latest `ReadingDebug` and the
        dropped-chunk count for the overlay.
*   **Why**: the only bridge between the UI and the core state. It has no
    branches beyond carrying out effects.

##### 44. `App/FreeAsInGuitar/AudioInput.swift` (Create)

*   **Proposed Changes**: `final class AudioInput: Sendable`. It is
    `nonisolated` and keeps its internal state behind a lock.
    *   `requestPermission() async -> Bool`.
    *   `start() throws`:
        *   configures the session (`.record`, `.measurement`, no options);
        *   calls `setPreferredInput` with the built-in mic port;
        *   activates the session and starts the engine;
        *   installs the tap with `bufferSize: 1024` (a request only) at the
            input node's own format.
    *   `stop()`: removes the tap, stops the engine, deactivates the session.
    *   `messages: AsyncStream<AudioMessage>`, created with
        `.bufferingNewest(TunerConstants.analysisQueueDepth)`.
    *   The tap closure is built in a `nonisolated static func makeTap`. It
        copies `floatChannelData[0]` for `frameLength` into `[Float]` and
        yields `.chunk(samples, sampleRate, hostTime)`. If `yield` returns
        `.dropped`, it adds to a drop counter.
    *   It observes `AVAudioSession.interruptionNotification` and
        `routeChangeNotification`. It converts their `userInfo` to
        `TunerCore.InterruptionKind` / `RouteChangeReason` and calls
        `event(for…)`, then delivers the `Event` to `TunerModel` on the main
        actor through a callback.
*   **Why**: the only file that talks to AVFoundation's session and engine.

##### 45. `App/FreeAsInGuitar/AudioSource.swift` (Create)

*   **Proposed Changes**:
    *   `protocol AudioSource: Sendable`, with `messages`, `start()`,
        `stop()`, `requestPermission() async -> Bool`, and
        `onSystemEvent: (@MainActor (Event) -> Void)?`.
    *   `AudioInput` conforms to it.
    *   `func makeAudioSource(arguments: [String]) -> AudioSource` returns a
        `FileAudioSource` only under `#if DEBUG` when
        `-audioSource file:<names>` is present. Otherwise it returns
        `AudioInput`.
*   **Why**: the seam that lets the Mac tests replace the microphone with
    files, without touching anything downstream.

##### 46. `App/FreeAsInGuitar/FileAudioSource.swift` (Create, `#if DEBUG`)

*   **Proposed Changes**: `final class FileAudioSource: AudioSource`.
    *   `init(urls: [URL], pace: .realTime | .asFastAsPossible)`.
    *   `start()` launches a task that reads each file with `AVAudioFile`,
        converts it to mono float32, and yields 1024-sample `.chunk`
        messages in order. At real-time pace it sleeps for each chunk's
        duration.
    *   `requestPermission()` returns `true`.
    *   `stop()` cancels the task.
    *   `finished: AsyncStream<Void>` signals the end, for tests.
*   **Why**: drives the integration and UI tests through the real pipeline.

##### 47. `App/FreeAsInGuitar/AnalysisActor.swift` (Create)

*   **Proposed Changes**: `actor AnalysisActor`.
    *   It holds a `Detector`, a capture ring buffer of 5 s, and the current
        sample rate.
    *   `run(messages:, deliver: @MainActor (Reading) -> Void)` is a single
        `for await` loop.
        *   It recreates the `Detector` when the sample rate of a chunk
            changes.
        *   It resets the detector when the drop counter has gone up.
        *   It appends samples to the capture buffer and processes them.
    *   Throttling: it keeps the newest reading and delivers at most once
        every 16 ms. A reading whose `pluckID` differs from the last one
        delivered goes out straight away.
    *   `reset()`.
    *   `captureSnapshot() -> ([Float], Double)`.
*   **Why**: the author's option B (a dedicated actor), with `AsyncStream`
    for in-order processing.

##### 48. `App/FreeAsInGuitar/TunerView.swift` (Create)

*   **Proposed Changes**: the root SwiftUI view. It reads
    `TunerModel.state`, and its subviews are `StringRow`, `Readout` and `ExpiryLabel`. Layout from top to
    bottom:
    1.  `StringRow`.
    2.  `Readout`, which takes most of the height.
    3.  A bottom bar with the broken-string button on the left and
        `ExpiryLabel` on the right.

    Behaviour:
    *   In guided mode only, a `DragGesture(minimumDistance: 40)` on the
        readout area sends `swipeNext` if the horizontal translation is below
        −80 pt, or `swipePrevious` if it is above +80 pt.
    *   In debug builds, `DebugOverlay` sits on top.
    *   `#Preview`s for every `Display` case in both modes. They are built
        from fixed `TunerState` values, with no audio.
*   **Why**: the only screen. Previews cover UI work without running the
    app.

##### 49. `App/FreeAsInGuitar/StringRow.swift` (Create)

*   **Proposed Changes**: six labels in an `HStack`, using
    `GuitarString.label`.
    *   Auto mode: the locked string is highlighted, and the labels are not
        buttons.
    *   Guided mode: the current index is highlighted, and each label is a
        button that sends `tap(i)`.
    *   Accessibility labels such as "A string, selected".
*   **Why**: CUJs 2–5.

##### 50. `App/FreeAsInGuitar/Readout.swift` (Create)

*   **Proposed Changes**: one view per `Display` case.
    *   The needle is a horizontal scale from −50 to +50 cents, with a
        marker and a numeric value to 1 cent. It turns green when
        `inTune`, and a rough reading is drawn at reduced opacity.
    *   "Tune up ↑" and "Tune down ↓" show the string's name.
    *   The other states: "Not this string", "Unclear — try guided mode",
        "Play a string", "No signal", "Paused".
    *   For permission denied: a message and an "Open Settings" button.
    *   Every state is given as text as well as colour. The accessibility
        value is something like "G, 4 cents flat".
*   **Why**: the display states listed in Goals and the Technical Plan.

##### 51. `App/FreeAsInGuitar/ExpiryLabel.swift` (Create)

*   **Proposed Changes**:
    *   Reads `Bundle.main.url(forResource: "embedded", withExtension:
        "mobileprovision")`.
    *   Takes the bytes between `<?xml` and `</plist>` and decodes them with
        `PropertyListSerialization`.
    *   Reads `ExpirationDate` and calls `daysRemaining`.
    *   Shows "Build expires in N days" ("today" when N = 0).
    *   Shows nothing if any step fails.
*   **Why**: G8 and CUJ 7.

##### 52. `App/FreeAsInGuitar/DebugOverlay.swift` (Create, `#if DEBUG`)

*   **Proposed Changes**:
    *   A small monospaced panel showing:
        *   Hz and cents to 0.1;
        *   confidence, phase, pluckID;
        *   mode and lock;
        *   the rule that fired;
        *   the octave-check flag;
        *   dropped chunks;
        *   sample rate, input port;
        *   the `BuildInfo.tag`;
        *   the measured chunk interval.
    *   A "Capture" button calls `CaptureExporter`.
*   **Why**: milestone 3 debugging and Q1.

##### 53. `App/FreeAsInGuitar/CaptureExporter.swift` (Create, `#if DEBUG`)

*   **Proposed Changes**:
    1.  Gets the 5 s snapshot from `AnalysisActor`.
    2.  Writes it with `AVAudioFile` as mono float32 WAV into a temporary
        folder.
    3.  Writes a small JSON note next to it: the mode, the locked or
        expected string, the device, the iOS version, the sample rate, the
        route, and `BuildInfo.tag`.
    4.  Presents a `ShareLink` or `UIActivityViewController` with both
        files.
*   **Why**: gets an odd case from the phone to the VM, where `tuner-trace`
    can replay it.

##### 54. `App/FreeAsInGuitar/BuildInfo.swift` (Create; rewritten by `tag-device-build.sh`)

*   **Proposed Changes**: `enum BuildInfo { static let tag = "untagged" }`.
*   **Why**: the overlay and the capture note record which build made a
    reading, with no Xcode build script.

##### 55. `App/FreeAsInGuitar/Assets.xcassets/BrokenString.imageset/` (Create)

*   **Proposed Changes**: `Contents.json` plus `broken-string.svg`. The SVG
    is a single vertical line with a small gap and two short curled ends,
    marked as a template image so it takes the button's tint. Vector data is
    preserved.
*   **Why**: SF Symbols has no broken-string symbol.

#### iOS test targets and test audio

##### 56. `App/FreeAsInGuitarTestAudio/` (Create, generated)

*   **Proposed Changes**: the scenario WAVs and `scenarios.json` written by
    `scripts/make-test-audio.sh`. They are committed, and never edited by
    hand.
*   **Why**: the shared input for the Mac integration and UI tests.

##### 57. `App/FreeAsInGuitarTests/PipelineTests.swift` (Create)

*   **Proposed Changes**: Swift Testing, hosted in the app, running in the
    iOS Simulator. For each scenario in `scenarios.json`:
    1.  Build a `FileAudioSource` (`.asFastAsPossible`), an
        `AnalysisActor` and a `TunerModel`, the same wiring as the app.
    2.  Send `.appLaunched`.
    3.  Play the WAV. Send the scenario's UI events at their sample offsets,
        through `TunerModel.send`.
    4.  Record every distinct `state.display`.
    5.  Check that the recorded sequence matches `expected`.

    Extra tests:
    *   the stream keeps chunk order under a deliberately slow consumer;
    *   the dropped-chunk counter and `resetDetector` fire when the buffer
        overflows;
    *   throttling never drops the first reading of a pluck;
    *   `.backgrounded` and then `.foregrounded` stop and restart the source.
*   **Why**: the integration half of option B. It covers the actor, the
    stream, throttling, effects and Swift 6 concurrency, none of which can
    run on Linux.

##### 58. `App/FreeAsInGuitarUITests/CUJUITests.swift` (Create)

*   **Proposed Changes**: XCUITest. Each test launches the app with
    `-audioSource file:<scenario>` and reads the readout and string row
    through their accessibility labels and values. One test per CUJ that
    can run without the microphone:
    *   CUJ 2: auto mode shows "Low E", then "A", with in-tune or
        sharp/flat values;
    *   CUJ 3: "D, tune down" for the slack G, then the broken-string
        button, then tap G, then "Not this string" → "Tune up" → needle;
    *   CUJ 4: swipe through guided mode to high E, then swipe left returns
        to auto mode;
    *   CUJ 5: "Not this string" for a wrong string in guided mode;
    *   CUJ 1, permission granted: "Play a string" appears. The file source
        always grants permission.

    Timing: each check waits up to 3 s for the expected label
    (`waitForExistence`), instead of fixed sleeps.
*   **Why**: the UI half of option B. It covers the screen, the gestures and
    the broken-string button before the phone.

#### Documentation

##### 59. `docs/device-checklist.md` (Create)

*   **Proposed Changes**:
    *   **Mac stage (each change):**
        *   `scripts/mac-check.sh` passes (package tests, iOS compile,
            Simulator integration tests), with the log committed and pushed;
        *   from milestone 5, and before each tagged install:
            `scripts/mac-check.sh --ui` passes;
        *   every `#Preview` renders;
        *   optional: run on the Mac or in the Simulator to check the flow,
            following the steps in "Linux → Mac → iPhone workflow".
    *   **First install:** Developer Mode on (which reboots), trust the
        developer certificate, wireless debugging on, the free account
        limits, and Xcode 27.2 with iOS 27.2.1.
    *   **Each tagged install:**
        *   deny the mic permission, then allow it;
        *   take a call in the middle of tuning;
        *   connect and disconnect AirPods;
        *   send the app to the background and bring it back;
        *   check that the expiry countdown is shown;
        *   check that the chunk interval is recorded.
    *   **G2 procedure:**
        *   run `tuner-synth tones` on the VM, then `afplay` each file on the
            Mac at about 30 cm;
        *   5 trials per tone, recording the settled reading;
        *   pass at ±2 cents.
    *   **G1 log:** a dated line per tuning over 7 days.
*   **Why**: the manual Mac and iPhone checks: what the automated tests can't
    reach (microphone, session, real playing), and the acceptance procedure.

##### 60. `docs/designs/freeasinguitar.md` (Create, at finalisation)

*   **Proposed Changes**: the finalised copy of this design.
*   **Why**: EGM finalisation step.

##### 61. `concepts_brief.md` (Unchanged)

*   **Why**: kept as the historical input. Where this design reverses it
    (automatic detection), Alternative A says so.

### Verification Plan

*   **Compilation/Build**:
    *   `scripts/test.sh` on Linux (Swift 6.4.2).
    *   `scripts/mac-check.sh` on the Mac (Xcode 27.2). It runs `swift test`
        through the Darwin path and does an `xcodebuild` compile of the iOS
        app for a generic iOS device.
    *   Before each tagged install: Xcode → Build, Release, for the iPhone.
*   **Unit Tests**:
    *   Linux fast tier on every commit (debug), through the pre-commit hook.
    *   Linux full tier (release, `scripts/test.sh --full`) when detector
        files change, and at the end of each milestone.
*   **Static Analysis & Linting**:
    *   `scripts/check-core-imports.sh`.
    *   Swift 6 strict concurrency (language mode 6) with warnings treated as
        errors in the package.
    *   No separate linter for this version.
*   **Test Coverage Requirement**: no percentage target. Instead:
    *   every function in `TunerCore` has at least one direct test;
    *   every CUJ step is a row in `ReduceTests`.
*   **Performance**: the `.performance` test in the full tier. 10 s of audio
    is processed in under 1 s on the VM. The iPhone's chunk interval
    and dropped-chunk count are read from the debug overlay.
*   **E2E/Integration**:
    *   Linux: `ScenarioTests` (full tier), running the scenarios through
        `Detector` → `reduce`.
    *   Mac, milestone 3 onward: `PipelineTests` in the iOS Simulator,
        through `scripts/mac-check.sh`.
    *   Mac, milestone 5 onward: `CUJUITests` in the iOS Simulator, through
        `scripts/mac-check.sh --ui`.
    *   iPhone, milestone 3 onward: the device checklist for each tagged
        install.
    *   Milestone 6: the G2 procedure, then the G1 log.

--------------------------------------------------------------------------------

*Drafted with EGM*
