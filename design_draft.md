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
imports nothing. This means the agent can build and test it on Linux. A thin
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
    frequency, and test recordings.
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
    six strings detuned anywhere within ±190 cents is matched to the right
    string. The test signals have a weak fundamental and strong 2nd–4th
    harmonics.
*   **G4. An octave error never shows up as a believable reading.** In
    synthetic tests with a weak fundamental, no string is ever reported as a
    different string in the needle zone. For example, a low E must never read
    as an in-tune high E.
*   **G5. Guided mode never shows a wrong string as close to in tune.** For all
    36 pairs of (expected string, plucked string), the synthetic tests never
    put a wrong string in the needle zone.
*   **G6. Opening the app takes no setup or navigation.** It opens listening in
    auto mode, with no menus, accounts, or settings. During normal tuning the
    author doesn't touch the screen. The only prompt is the system's one-time
    microphone permission request.
*   **G7. The agent can test almost all logic on Linux.** `TunerCore` imports
    nothing. It holds:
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
*   **Q3. Starting values for the tunable constants.** These have provisional
    starting values:
    *   window and hop;
    *   YIN threshold;
    *   zones;
    *   the settled rule;
    *   the auto-mode match limit.

    They will be retuned against real recordings in milestones 4 and 5.
*   **Q4. Sympathetic ringing in auto mode.** After a pluck, other open strings
    ring along quietly. The match sticks for each note, which should stop the
    display from jumping. Whether that is enough is checked with real
    recordings (kind C) in milestone 4.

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
    *   `reading(Reading?)`;
    *   `toggleGuided` (the broken-string button);
    *   `swipeNext`, `swipePrevious`, `tap(index)` (guided mode only;
        ignored in auto mode);
    *   `permissionGranted`, `permissionDenied`;
    *   `interruptionBegan`, `interruptionEnded(shouldResume)`;
    *   `backgrounded`, `foregrounded`;
    *   `sampleRateChanged(Double)`.
*   `Effect`: `startAudio`, `stopAudio`, `resetDetector`, `openSettings`.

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
    2.  Writes a JSON sidecar file. It records the schema version, the mode,
        the locked or expected string, the device model, the iOS version, the
        sample rate, the route, the session category and mode, and the app
        commit.
    3.  Opens the share sheet, so the files can go to the Mac by AirDrop.

    The plucked string and the condition label (in tune, sharp, flat, badly
    detuned, wrong string) are filled into the sidecar afterwards, on the Mac
    or the VM.

### Developer tooling (Linux)

*   **`TunerTestSupport`**, a library used only by tests and tools. It
    contains:
    *   a WAV reader and writer (PCM16, float32, and the extensible format
        AVAudioFile writes);
    *   a signal generator: harmonics with chosen levels, a missing
        fundamental, slightly sharp overtones, decay, attack glide, quietly
        ringing other strings, and seeded noise;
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
| A | Synthetic, generated in tests | Exact frequency and string | within ±0.5 cents, right string |
| B | Generated tones recorded on the iPhone | Frequency the tone was generated at | within ±1 cent, right string |
| C | Real plucks recorded on the iPhone | String and category label in the sidecar | right string (auto) and right `Display` case |

The suites that back the goals:

*   **String identification (G3):** each string detuned from −190 to +190
    cents in 10-cent steps, with a weak fundamental and strong harmonics,
    is matched to the right string.
*   **Octave errors (G4):** each string with its fundamental 20 dB down or
    missing never reads as a different string in the needle zone.
*   **Steady lock:** a low E with high E and B ringing quietly in the
    background keeps the low E lock for the whole note.
*   **Guided wrong string (G5):** all 36 (expected, plucked) pairs; a wrong
    string never reaches `.needle`.
*   **Tests that need no correct answer:**
    *   Resample a recording by an exact ratio: the reading shifts by exactly
        that many cents.
    *   The result is the same at 44.1 and 48 kHz.
    *   The result is the same with random chunk sizes, using a seeded
        generator and printing the seed if a test fails.
    *   The result is the same at any loudness.
*   **Pure functions:** `reduce` (both modes, the locking rule, the toggle,
    the guided-pass end on high E, no wrap on low E, pausing), `classify`, `matchString`, the SystemEvent mapping, and
    `daysRemaining` have table-driven tests.

The identification, octave-error, and wrong-string suites are written before
the detector. The aubio reference files are compared per recording, using the
settled median. The two must agree on the octave and on the matched string,
and their medians must be within ±2 cents.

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
    Store under MIT. aubio is kept only as a dev-time test oracle, through its
    command-line tool. Its source code is not read.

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
*   **Reason for Rejection**: Rejected in review in favour of YIN, which also
    matches the aubio oracle's algorithm for comparison.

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

#### Alternative Q: A Mac-run test target for the audio layer

*   **Pros**: automated tests for permission, interruptions, and the WAV
    path.
*   **Cons**: AVAudioSession doesn't exist on macOS, and the Simulator can't
    produce real interruptions or route changes.
*   **Reason for Rejection**: Rejected in review (concepts brief, round 2).
    Replaced by pure event mapping in the core plus a manual checklist on
    the phone.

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

*Drafted with EGM*
