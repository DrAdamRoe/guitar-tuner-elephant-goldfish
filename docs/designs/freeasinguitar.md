# FreeAsInGuitar: a minimal iPhone guitar tuner

*   **Author:** Adam Roe
*   **Status:** In review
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
*   **Manual mode.** This is for a new string, or a guitar that is badly out
    of tune. A single button at the bottom, with a broken-string icon, opens
    it. (Review reports written before 2026-12-04 call it "guided mode".)
    Manual mode is a string-by-string walkthrough:
    *   it starts on low E;
    *   swipe left for the next string, swipe right for the previous one,
        with no wrap-around;
    *   tap a string to jump to it;
    *   a pitch far from the expected string shows "not this string".

    The design assumes that one manual pass brings every string close enough
    for auto mode. So swiping left on high E ends the pass and returns to auto
    mode. If auto mode still can't place a string, the author opens manual
    mode again (CUJ 4). The broken-string button also returns to auto mode at
    any time.

In both modes, each reading shows one of these states:

*   a needle with the offset in cents. 100 cents is one semitone, which is
    one fret on the guitar, so 300 cents flat means three frets too low;
*   "tune up" or "tune down";
*   "no signal".

Manual mode adds "far below, tighten" and "far above, loosen" for a string
that is far off, and "not this string" beyond that. Auto mode adds "unclear"
for a pitch that isn't close enough to any string, with a hint to use manual
mode.

Pitch detection and all app logic live in `TunerCore`, a Swift package that
uses no Apple frameworks (see G7), so the agent can build and test it on
Linux. A thin iOS layer connects the microphone and the screen to it. The
source is MIT-licensed, which allows an App Store release later.

## The Problem

The author's tuner apps are more complicated than tuning one guitar needs.
They have extra modes and menus between opening the app and tuning a string.
What the author needs is small and fixed: standard tuning, one acoustic guitar,
at home. The usual case is a guitar that is roughly in tune and needs a
touch-up, often over two passes. Occasionally a string is new or the guitar
hasn't been played for a long time.

The problem looks simple, but four parts of it are hard:

1.  **Getting a trustworthy reading from a phone mic on a guitar.** Small
    phone microphones are less sensitive at low frequencies, so on low E
    (82 Hz) the 2nd and 3rd harmonics may be louder than the note itself.
    A naive detector then reports a harmonic instead of the note. The open
    strings are also near-whole-number multiples of each other:
    *   high E is exactly 4 × low E;
    *   3 × low E (247.2 Hz) is 2 cents from B;
    *   3 × A (330.0 Hz) is 2 cents from high E.

    So a reading on the wrong harmonic can look like a different string, in
    tune. Milestone 4 checks how strong the harmonics are on the
    iPhone, with debug captures.
2.  **Identifying the string without a sanity check.** In auto mode the
    detector's answer alone decides which string is shown. A harmonic error
    can't be caught by comparing against an expected string, so the detector
    has to avoid producing a plausible but wrong string. A badly detuned
    string can also be closer to a neighbouring string's target. Manual mode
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
*   In auto mode, that pitch is matched to the nearest string once the
    reading settles, about a quarter of a second after the pluck. The match
    then sticks while the note rings, so a fading note or other strings ringing
    don't make the display jump.
*   In manual mode, the same pitch is compared against the expected string.
*   All app behaviour is pure Swift in `TunerCore`, tested on Linux.
*   Synthetic test signals of known frequency, tested on Linux, and generated
    tones played live to the phone (G2).
*   A thin SwiftUI and microphone layer that only moves audio in and draws
    state out.

## Goals

*   **G1. It works for the author by ear (the deciding criterion).**
    *   After tuning with the app, the guitar sounds in tune to the author.
    *   Checks use unisons only. Frets are placed for equal temperament, the
        same tuning system the app uses, so a correctly tuned pair sounds as
        one note with no slow wobble ("beating"):
        *   each string fretted at the 5th fret against the next open string,
            except G fretted at the 4th fret against open B;
        *   as a final check across the whole guitar, the 5th-fret harmonic of
            low E against open high E.
    *   The app is used for every tuning over 7 days, including one weekly
        reinstall.
*   **G2. Accurate on known tones (engineering test).** For each of the six
    target frequencies:
    *   Generate a sine tone and a harmonic-rich tone.
    *   Play them loud from the Mac's built-in speakers, about 30 cm from the
        phone, 5 trials per tone. No headphones or external speaker.
    *   Before the trials for each tone, take a debug capture of it and run
        `tuner-trace --level <target Hz>` on the capture. This measures, without
        using the detector, how far the tone's first three harmonics stand
        above the room's noise floor. At least one must be 20 dB or more
        above it. Laptop speakers reproduce little at 82 Hz, but the
        harmonics still carry the pitch, which is the case the detector must
        handle.
    *   A tone that fails this check is "not tested", not failed. G2 is not
        passed while any tone is untested.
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
    six strings detuned anywhere within ±180 cents ends up locked to the right
    string. The test signals have a weak fundamental and strong 2nd–4th
    harmonics, an attack transient and a pitch glide. They run through the
    detector and the locking rule, not through string matching alone.
*   **G4. A harmonic error never shows a different string.** In synthetic
    tests with a weak fundamental, or with a dominant 2nd, 3rd or 4th
    harmonic, no string is ever matched to a different string. The only
    acceptable wrong outcomes are "unclear" and "no signal". For example, a
    low E must never read as B or high E.
*   **G5. Manual mode never shows a wrong string as close to in tune.** For all
    30 pairs where the plucked string differs from the expected one, with the
    plucked string anywhere within ±180 cents of its own target, the synthetic
    tests never show the needle, "tune up" or "tune down". They show "far
    below", "far above" or "not this string".
*   **G6. Opening the app takes no setup or navigation.** It opens listening in
    auto mode, with no menus, accounts, or settings. During normal tuning the
    author doesn't touch the screen. The only prompt is the system's one-time
    microphone permission request.
*   **G7. The agent can test almost all logic on Linux.** `TunerCore` uses no
    Apple frameworks and no Foundation. Its only import is the platform C
    math library (Darwin or Glibc), in `Math.swift`. It holds:
    *   the detector;
    *   the string matching;
    *   the classification into display states;
    *   the screen state machine for both modes.

    Its tests pass with Swift 6.4.2 on Debian 13. The iOS layer contains no
    decision logic beyond turning system events into core events.
*   **G8. It installs without a paid account.** Xcode free personal signing,
    bundle ID `io.github.dradamroe.elephant-goldfish-guitar-tuner.dev`. Free
    personal signing expires 7 days after the build is signed, so the app
    shows how many days are left.
*   **G9. It stays publishable.** MIT licence. No GPL code in the app or
    ported into it. Third-party code, if any, is under a permissive licence and
    credited.

## Non-Goals

*   **NG1.** Other tunings, a tuning picker, or A4 calibration.
*   **NG2.** Electric guitar, audio interfaces, clip-on pickups, or noisy
    rooms.
*   **NG3.** Bass, 7-string guitar, other instruments, or a chromatic mode
    that names notes other than the six open strings.
*   **NG4.** In manual mode, naming which string was actually plucked. It only
    says "far below", "far above" or "not this string".
*   **NG5.** Advancing automatically to the next string in manual mode.
*   **NG6.** Saving state between launches, including which mode was last
    used. Debug captures are the exception.
*   **NG7.** TestFlight, App Store release, a paid developer account, or
    AltStore/SideStore in this version. An App Store release is possible
    later.
*   **NG8.** Android, web, or users other than the author.
*   **NG9.** Treating Mac or Simulator pitch readings as evidence of accuracy.
    Running the app on the Mac or in the Simulator is allowed for checking
    screens and flow (see [Linux → Mac → iPhone
    workflow](#linux--mac--iphone-workflow)). The Mac also plays the G2 test
    tones. On the Mac the app runs as the iOS app ("Designed for iPhone" or
    "Designed for iPad" on Apple silicon); a native macOS app is out of
    scope (Alternatives 32 and 33, decided in milestone 3).
*   **NG10.** Accuracy against an absolute reference beyond G2. When playing alone, a
    shared offset of a few cents across all six strings can't be heard.

## Open Questions

*   **Q1. `installTap` chunk interval.** The microphone tap may deliver audio in
    chunks of about 100 ms. That would delay the first reading and the
    settled reading. Measure in [milestone 3](#build-order-milestones). If it is too slow, consider a
    lower-level audio callback (`AVAudioSinkNode`). Measured in milestone 3
    (iPhone 15, iOS 27.2.1, build `device-20261207-2`): the chunk interval
    is a steady 100 ms (4800 samples at 48 kHz) with both difference
    methods, with 0 dropped chunks over 30 s. Requesting about 21 ms with
    `setPreferredIOBufferDuration` changed nothing (still 100 ms), so it
    was removed again. Decided by the author: 100 ms is accepted for now,
    and Q1 is reopened if the display feels slow (`AVAudioSinkNode` is
    then the option to try).
*   **Q2. Free account to paid account.** It isn't verified whether an app ID
    first registered under a free Personal Team can move to a paid team later.
    The `.dev` suffix sidesteps this for now.
*   **Q3. Starting values for the tunable constants.** Every value in the
    [Constants](#constants) table is a provisional starting value. They will
    be retuned on the iPhone in [milestones 4 and 5](#build-order-milestones),
    using the G2 test-tone readings and the debug overlay.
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
    *   For about a quarter of a second after the pluck, the app shows
        "listening…" with no string highlighted. Then the reading settles,
        and the app highlights the nearest string and shows a needle. An
        in-tune mark appears once the reading is within ±3 cents. If the
        string is further off, the app shows "tune up" or "tune down"
        instead.
    *   While the note rings and the author turns the peg, the highlighted
        string stays the same, even as the pitch moves.
    *   Plucking a different string moves the highlight to that string. The
        author never touches the screen.

### CUJ 3: Badly out of tune or new string, using manual mode

This applies to any string. G is the example.

*   **Given**: a newly fitted G string is about 400 cents (four frets) flat,
    and auto mode shows "D, tune down".
*   **When**: the author taps the broken-string button.
*   **Then**:
    *   Manual mode opens on low E. The author swipes left to G, or taps G
        directly.
    *   Plucking the slack G string shows "far below G, tighten" until it is
        within ±190 cents of G3, about two frets. From there it shows "tune
        up", then the needle.
    *   The author can finish the manual pass (CUJ 4), or tap the
        broken-string button to return to auto mode straight away.
*   **Note**: the slack G is 155.6 Hz, which is 100 cents above D3's target
    and 400 cents below G3's, so auto mode matches it to D. Following "tune
    down" would loosen the string further. This is the failure manual mode
    exists for. In auto mode, a string more than 190 cents (the match limit)
    off shows "unclear"; more than about 310 cents off (210 between G and B),
    it shows the neighbouring string.

### CUJ 4: One manual pass, then back to auto mode

*   **Given**: manual mode is open on low E, and the guitar is badly out of
    tune.
*   **When**: the author tunes each string and swipes left after each one.
*   **Then**:
    *   Each swipe moves the highlight one string higher. Swiping right goes
        back one string. Swiping right on low E does nothing, because there
        is no wrap-around.
    *   On high E nothing changes on its own. The author decides when high E
        is done.
    *   Swiping left on high E ends the manual pass. The app returns to auto
        mode with nothing locked, ready for a touch-up pass done by just
        plucking strings.
    *   If auto mode still can't place a string, the author taps the
        broken-string button and runs manual mode again.

### CUJ 5: Wrong string plucked in manual mode

*   **Given**: manual mode expects low E.
*   **When**: the author plucks a different string.
*   **Then**: the app never shows a needle, "in tune", "tune up" or "tune
    down".
    *   High E (2400 cents away) shows "not this string".
    *   A (500 cents away) shows "far above E, loosen". This is a known
        trade-off of showing direction for far-off strings (Alternative 7).

### CUJ 6: Interruption

*   **Given**: the app is listening, in either mode.
*   **When**: a call comes in, or the author leaves the app and comes back.
*   **Then**:
    *   Listening stops during the interruption, and the screen shows that it
        is paused.
    *   Afterwards listening restarts in the same mode (and, in manual mode,
        on the same string), with no stale reading shown.
    *   If the system says not to resume, or the audio can't restart, the
        screen stays on "paused — tap to resume" until the author taps it or
        reopens the app.

### CUJ 7: Build about to expire

*   **Given**: the installed build was signed 6 days ago.
*   **When**: the author opens the app.
*   **Then**: the screen shows "build expires in 1 day". The author reinstalls
    the latest tagged build from Xcode on the Mac, over Wi-Fi.

## Technical Plan (Architecture)

### Components and data flow

The system has two halves:

*   **`TunerCore`** is a Swift package with no framework imports (see G7).
    It is built and tested by the agent on Linux, and also compiled into the
    iPhone app.
*   **The iOS layer** connects the microphone and the screen to `TunerCore`.
    The author builds and runs it on the Mac.

```text
 iPhone microphone (or WAV files, in tests)
       │  AVAudioEngine input node, tap callback (AVFoundation's thread)
       ▼
 ┌────────────────────────────────┐
 │ AudioSource  (iOS layer)       │  AudioInput (mic) or FileAudioSource
 │  copies each buffer → .chunk   │  (tests); session, permission,
 └───────┬──────────────┬─────────┘  interruptions, engine resets 
         │              │
         │              │ system events (callback, main actor)
         │              └──────────────────────────────┐
         │ AsyncStream<AudioMessage>  (in order)       │
         ▼                                             │
 ┌──────────────────────────────┐                      │
 │ AnalysisActor  (iOS layer)   │  owns one            │
 │  for await msg in stream     │  TunerCore.Detector  │
 └──────────────┬───────────────┘  and the capture     │
                │ Reading           ring buffer        │
                │ (at most one per chunk)              │
                ▼                                      ▼
 ┌──────────────────────────────┐        ┌──────────────────────────────┐
 │ TunerModel  (@MainActor)     │ ◄───── │ TunerView  (SwiftUI)         │
 │  (state, effects) =          │ events │  string row, readout, swipe, │
 │     reduce(state, event)     │ ─────► │  tap, broken-string button,  │
 │                              │ state  │  debug overlay               │
 └──────────────────────────────┘        └──────────────────────────────┘

 TunerCore (pure, Linux-tested): Tuning · Detector · matchString · classify ·
                                 reduce · Expiry · Constants
```

Only plain values cross from one box to the next: `[Float]` sample arrays,
sample rates, `Reading`s, events, effects, and `State`. No Apple types enter
`TunerCore`.

### TunerCore

#### Tuning

There is one fixed, ordered list of six strings. Each string has a name and a
target frequency, computed from A4 = 440 Hz in equal temperament: 82.4069,
110.0000, 146.8324, 195.9977, 246.9417 and 329.6276 Hz. Manual-mode
navigation and nearest-string search use `count`, so the code never
hard-codes the number six.

#### Detector

`Detector` takes audio in and turns it into readings. It is single-threaded
and only ever used from inside `AnalysisActor`. It doesn't know about strings
or modes.

*   `init(sampleRate:)`.
*   `process(chunk: [Float]) -> Reading?`.
*   `reset()`, called when the mode or the manual string changes, after an
    interruption or an engine restart, and after dropped chunks.
*   When the audio's sample rate changes, `AnalysisActor` replaces the
    detector with a new one at the new rate.
*   `pluckID` never restarts. `reset()` keeps it, and a replacement detector
    starts from the previous detector's last `pluckID`. So a later pluck can
    never reuse a locked pluck's ID.

Each call does the following:

1.  **Buffer.** Append the chunk to an internal ring buffer. Chunks of any
    size work, from 1 sample to 100 ms or more.
2.  **Analyse.** Each time a full hop of new samples is available, analyse
    the most recent window plus the largest lag.
3.  **Find the pitch (YIN, full range).** Search lags for 65–400 Hz.
    *   Compute the YIN difference function, then its cumulative-mean
        normalised form.
    *   Find the first dip that falls below the YIN threshold, and take the
        lag at that dip's local minimum. Taking the first dip, the shortest
        matching period, is what avoids reporting a note an octave too low.
    *   If no lag falls below the threshold, the frame has no clear pitch.
    *   Confidence = 1 − the normalised value at that lag.
4.  **Subharmonic check.** YIN can stop early, on the period of a strong
    harmonic, so the lag L it finds may be 1/2, 1/3 or 1/4 of the true
    period.
    *   A sound that truly repeats every L samples also repeats at every
        multiple of L, so its dips at 2L, 3L and 4L are about as deep as the
        dip at L. In that case, keep L.
    *   If the true period is k·L, the sound only nearly repeats at L, so the
        dip at k·L is clearly *deeper* than the dip at L.
    *   So: for k = 2, 3, 4 in that order (multiples inside the search range
        only), look for the deepest dip within 2 samples of k·L. Take the
        *smallest* k whose dip is lower than the dip at L by more than the
        octave-check margin, move to that lag, and repeat the check from
        there. Stop when no k qualifies.
    *   Smallest first matters. If the true period is 2L, the dip at 4L (two
        true periods) is as deep as the dip at 2L. Taking the largest k would
        jump to 4L and read the note an octave too low. Taking 2L and then
        repeating stops there, because 4L is not clearly deeper than 2L.
    *   The search window of ±2 samples allows for the true dip sitting a
        little off the exact multiple, because lags are whole samples and
        real strings are slightly inharmonic.
    *   The margin is an absolute step, and the normalised dip can't go below
        0. So the check can only fire while the dip at L is above the
        margin. The margin must therefore stay well below the YIN threshold
        (0.05 against 0.15 to start), and a test checks it stays below half.
        The margin also has a job in the other direction: it stops a clean B
        with low E ringing quietly from being moved down to low E.
    *   **Known limitation (found in milestone 2).** A low E whose 4th
        harmonic is 30 dB above everything else is read as E4. Measured:
        the dip at L/4 is 0.0077 and the dip at L is 0.0002, so the
        absolute margin can't fire. The planned fallback, a relative margin
        (the dip at k·L below half the dip at L), was tried on paper and
        rejected: the clean B3 with low E at −25 dB has the same pattern
        (0.0048 at L, 0.00001 at 3L) and would be moved down to low E. The
        two cases look alike to this check, and the B3 case is the common
        one on a real guitar. The margin stays absolute; the 30 dB case is
        marked `withKnownIssue` in `YINTests` and `OctaveErrorTests`. The
        G4 profiles with the 4th harmonic strongest by 10–15 dB pass.
        *   What it costs (accepted by the author in milestone 2): the 4th
            harmonic is two octaves above the fundamental, so the high E
            needle moves the same way and by almost the same cents as the
            low E would. On a real string the 4th harmonic is sharp by
            about 1–3 cents (string stiffness), so tuning to it leaves the
            low E that much flat, inside the ±3-cent in-tune band. The
            screen names the wrong string while the low E peg is turned.
            A fundamental 30 dB below every overtone is rare.

    This catches a reading on the 2nd, 3rd or 4th harmonic without lowering
    correct readings. The synthetic tests need cases in both directions:
    *   a low E with a weak fundamental must read as low E, not E3;
    *   a low E with the 3rd harmonic strongest must read as low E, not B;
    *   an A with the 3rd harmonic strongest must read as A, not high E;
    *   a low E with the 4th harmonic strongest must read as low E, not
        high E;
    *   D, G, B and high E with the 2nd harmonic strongest must each read
        as themselves, not an octave higher or lower;
    *   a clean high E must stay high E;
    *   a clean B with low E ringing quietly must stay B.
5.  **Measure.** Refine the lag to a fraction of a sample with a parabola
    through the raw difference values. The YIN paper recommends the raw
    values, not the normalised ones, which bias the result. Frequency =
    sample rate ÷ refined lag.
6.  **Pluck and settling.** At each hop the detector measures the
    loudness (RMS) of the latest window (2048 samples, 43 ms), not of the
    hop alone. A low E's period is 12 ms, longer than a 5 ms hop, so a
    hop's RMS swings by several dB with the phase of the wave and fired
    false onsets.
    *   A frame whose loudness is at least `onsetRiseDB` (6 dB) above the
        quietest frame of the previous `onsetLookbackSeconds` (50 ms) marks a
        new pluck, unless one
        was marked within the last `onsetRefractorySeconds` (100 ms). It increases
        `pluckID` and clears the settle window.
    *   An onset also clears the loudness history, and no levels are added
        to it until the refractory time has passed. Because the window is
        43 ms long, one pluck's rise spans several hops; without this, a
        rise that continued past the refractory time counted as a second
        pluck.
    *   For the first `settleSkipSeconds` (250 ms) after a pluck, readings are
        *rough* and report the frame's own frequency.
    *   After that, readings are *settled* once the settle window holds at
        least `settleMinFrames` (3) frames, about 16 ms. A settled reading
        reports the median of the frames since `settleSkipSeconds`, up to the
        last `settleSpanSeconds` (500 ms). The window fills by 750 ms after
        the pluck, then slides, so the reading follows the peg as it turns.
    *   A note already ringing when the detector is created or reset counts
        as settled at once, because no onset was seen.
7.  **Silence and hold.** When loudness drops below the silence threshold, or
    a frame has no clear pitch (step 3), the detector keeps reporting
    the last reading for `holdSeconds` (1.0 s). After that it reports no
    signal. Until it has made one pitched reading since it was created or
    reset, it reports nothing at all, so silence after a launch, mode change
    or resume stays on "play a string".
    Time is counted in samples, not wall-clock time, so tests always give the
    same result.

`Reading` holds:

*   `hz: Double?`, which is `nil` for no signal;
*   `confidence: Double`;
*   `phase: rough | settled`;
*   `pluckID: Int`;
*   `debug`: the candidate lag, the subharmonic multiple k chosen (1 if
    none), and the frame loudness. These are shown in the overlay and in
    `tuner-trace`.

`process` returns `nil` when no hop finished during this call. That `nil`
never reaches `reduce`: only actual `Reading`s are sent on, and "no signal"
is a `Reading` whose `hz` is `nil`.

#### matchString (auto mode)

`matchString` is a pure function. It returns the string whose target is
closest in cents, and the offset. It returns nothing if even the closest
string is further than the match limit (±190 cents).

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

Auto mode can't tell these apart from a real B or D. That is why manual mode
exists, and why CUJ 3 tells the author to use it for new strings.

#### classify

`classify` is a pure function, shared by both modes. It takes a frequency, a
target string and whether the reading is settled. It computes
`cents = 1200 × log2(hz / target.hz)`, then:

| Condition | Display |
|---|---|
| \|cents\| ≤ needle zone (±50) | needle with cents; in-tune mark only if the reading is settled and \|cents\| ≤ in-tune tolerance (±3) |
| needle zone < \|cents\| ≤ match limit (±190) | "tune up" if flat, "tune down" if sharp |
| match limit < \|cents\| ≤ manual far limit (±700) | "far below, tighten" if flat, "far above, loosen" if sharp |
| \|cents\| > manual far limit | "not this string" |

Rough readings never show the in-tune mark. In manual mode they draw the
needle greyed; in auto mode they show "listening…" (see the locking rule).

The last two rows are only reached in manual mode. In auto mode, a locked
reading more than the match limit from its string releases the lock (see the
locking rule), so it is never classified that far out.

The full set of display states is:

*   needle;
*   tune up, tune down;
*   far below, far above (manual mode);
*   not this string (manual mode);
*   unclear (auto mode, no match);
*   settling ("listening…", auto mode: a pluck was heard, and no string is
    shown until its first settled reading);
*   waiting ("play a string": nothing has been heard since the last mode
    change or resume);
*   no signal (a note was heard and has faded).

"Paused" and the permission screens are not display states. They come from
the listening state.

**Why the match limit is 190.** It must stay *below* 200 cents. G3 and B3 are
400 cents apart, so a pitch exactly halfway between them (220 Hz, which is
the note A3) is 200 cents from both. With a limit of 200 or more, that pitch
would match two strings equally. 190 leaves a 10-cent margin.

**Manual mode and wrong strings.** The smallest gap between two strings is
400 cents (G–B). A wrong string within 180 cents of its own target is
therefore at least 220 cents from the expected string. It shows "far below",
"far above" or "not this string", never "tune up", "tune down" or the needle
(G5).

**Why manual mode has a separate far limit.** A new string can start far
below its target. With only the match limit, it would show "not this string"
while it is the very string being tuned. The far limit (700 cents, a fifth,
retuned in milestone 5) gives a direction for that case. The cost is that a
wrong string plucked by mistake within 700 cents also gets a direction
(Alternative 7).

The far limit must stay below 1200 − 180 = 1020 cents. Above that, a string
read at its octave because of a harmonic error could show "far above,
loosen" on a string that is in tune. A test checks this bound.

#### reduce

`reduce(State, Event) -> (State, [Effect])` is a pure function.

*   `State`:
    *   `mode: auto(lock?) | manual(index)`, where a lock holds the string
        and the `pluckID`;
    *   `listening: listening | paused | permissionDenied |
        permissionUnknown`;
    *   `inForeground: Bool`;
    *   `epoch: Int`, which counts detector resets (see below);
    *   `display`.
*   `Event`:
    *   `appLaunched`;
    *   `reading(Reading, epoch)`;
    *   `toggleManual` (the broken-string button);
    *   `swipeNext`, `swipePrevious`, `tap(index)` (manual mode only;
        ignored in auto mode);
    *   `permissionGranted`, `permissionDenied`;
    *   `interruptionBegan`, `interruptionEnded(shouldResume)`;
    *   `backgrounded`, `foregrounded`;
    *   `engineConfigurationChanged`, `mediaServicesReset`;
    *   `audioStartFailed`;
    *   `resumeTapped`, `openSettingsTapped`.
*   `Effect`: `startAudio`, `stopAudio`, `resetDetector(epoch)`,
    `requestPermission`, `openSettings`.

**Detector resets and stale readings.** Every result that returns
`resetDetector` also adds one to `epoch`, clears the auto-mode lock, and
passes the new epoch with the effect. `AnalysisActor` tags every reading it
produces after that reset with the epoch. `reduce` ignores readings from an
older epoch, so a reading already on its way when the mode or string
changed is never shown. This stays a pure rule, tested on Linux.

**Auto mode, the locking rule.** No string is matched from a rough reading.
The attack of a pluck, where pitch glides and harmonics are strongest, never
decides the string.

1.  While nothing is locked:
    *   a rough reading shows "settling" ("listening…") with no string;
    *   a settled reading is matched with `matchString`. A match locks that
        string for the reading's `pluckID`. No match shows "unclear" and
        locks nothing, and the next settled reading is matched again.
2.  A reading with the locked `pluckID` is classified against the locked
    string, not matched again. This keeps the string steady while a note
    fades, while the author turns the peg, and while other strings ring
    along. If it is more than the match limit from the locked string, the
    lock is released and the reading is handled as in step 1. This covers a
    pluck the onset detector missed.
3.  A reading with a different `pluckID` releases the lock and is handled as
    in step 1.
4.  A no-signal reading releases the lock and shows "no signal".

So the highlighted string appears about a quarter of a second after a pluck
and moves only on a new pluck, or when the pitch leaves the match limit.

The cost of this rule: every pluck, including a re-pluck of the same
string during a touch-up, shows "listening…" for about 250 ms plus the
chunk interval (up to about 350 ms). If that is annoying in milestone 5, a
variant needs no new state: keep the previous highlight and show
"listening…" only in the readout until the settled match.

**Manual mode:**

*   Readings are classified against the string at `index`, rough and
    settled alike.
*   Swipes and taps change `index`, with no wrap-around:
    *   `swipePrevious` on index 0 (low E) does nothing;
    *   `swipeNext` on the last index (high E) ends the manual pass and
        returns to auto mode.

**Mode and string changes.** Every one of these sets `display` to "waiting"
and returns `resetDetector`, so no stale reading is shown:

*   `toggleManual` from auto mode, which enters manual mode on index 0 (low
    E);
*   `toggleManual` from manual mode, which returns to auto mode with nothing
    locked;
*   `swipeNext` on high E, which does the same;
*   any other change of manual string.

A `tap(index)` on the string already selected, or with an index outside the
tuning, is not a change: it does nothing and returns no effect.

**Listening and permission.** Each event acts only from the states listed;
in any other state it changes nothing. This keeps audio off while paused,
in the background, or without permission.

| Event | Acts when | Result |
|---|---|---|
| `appLaunched` | always | returns `requestPermission`. After the first time, the system answers at once without a prompt. |
| `foregrounded` | always | sets `inForeground`; returns `requestPermission`. This also picks up a permission granted in Settings while the app was away. |
| `permissionGranted` | in the foreground and not `.listening` | `.listening`, "waiting"; returns `startAudio` and `resetDetector`. |
| `permissionDenied` | always | `.permissionDenied`; returns `stopAudio` if it was listening. |
| `backgrounded` | always | clears `inForeground`; if `.listening`, sets `.paused` and returns `stopAudio`. |
| `interruptionBegan` | `.listening` | `.paused`; returns `stopAudio`. |
| `interruptionEnded(shouldResume: true)` | `.paused` and in the foreground | `.listening`, "waiting"; returns `startAudio` and `resetDetector`. Mode and manual string are kept. |
| `interruptionEnded(shouldResume: false)` | `.paused` | nothing changes. The screen stays on "paused — tap to resume". |
| `resumeTapped` | `.paused` | same as `interruptionEnded(shouldResume: true)`. |
| `audioStartFailed` | `.listening` | `.paused`, showing "paused — tap to resume". |
| `engineConfigurationChanged`, `mediaServicesReset` | `.listening` | "waiting"; returns `stopAudio`, `startAudio` and `resetDetector`. `startAudio` builds a new engine, sets up the session and installs the tap at the current format. |
| `openSettingsTapped` | `.permissionDenied` | returns `openSettings`. |
| `reading` | `.listening`, and the reading's epoch is current | as in the mode rules above. |

The mode events (`toggleManual`, swipes, taps) act in every listening state.
While paused or without permission they change the mode or string, and
their `resetDetector` is harmless.

A change of sample rate needs no event. `AnalysisActor` sees the new rate on
the next chunk and replaces the detector, in order with the audio.

#### Expiry

`daysRemaining` is a pure function of the expiration time and the current
time. Days are rounded up, so a build signed 6 days and some hours ago shows
"1 day". The iOS layer gets
the expiration date from the provisioning profile embedded in the app
bundle (`embedded.mobileprovision`). That file is a signed container with a
plain-text property list inside. The layer takes the text between `<?xml`
and `</plist>`, parses it, and reads `ExpirationDate`.

This gives the real signing expiry, with no build script and no change to the
Xcode project. Apple doesn't document this file's format, so if the file is
missing or can't be read, the countdown is hidden.

#### Constants

One file, `Constants.swift`, holds every tunable value, and this table is
the reference for their starting values. The text elsewhere quotes some of
these values for readability; when a value is retuned, the table and the
code are what change. Tests refer to the values by name, never by number.

| Constant | Starting value | Meaning | Retuned in |
|---|---|---|---|
| `windowSeconds` | 2048 / 48000 s | analysis window | 4 |
| `hopSeconds` | 256 / 48000 s | time between analyses | 4 |
| `yinThreshold` | 0.15 | normalised dip that counts as a clear period | 4 |
| `octaveCheckMargin` | 0.05 | how much deeper a dip at k·L must be (normalised) | 4 |
| `minHz` / `maxHz` | 65 / 400 Hz | pitch search range | 4 |
| `onsetRiseDB` | 6 dB | loudness rise over the quietest recent frame that marks a pluck | 4 |
| `onsetLookbackSeconds` | 0.05 s | how far back "recent" reaches for `onsetRiseDB` | 4 |
| `onsetRefractorySeconds` | 0.1 s | no new pluck within this time of the last | 4 |
| `silenceDBFS` | −70 dBFS (−50 until milestone 3: the first phone capture, a loud low E at 20 cm peaking at −35 dBFS, fell below −50 after 1.5 s while still reading at confidence 0.99, and read cleanly down to −67) | frame loudness below this is silence | 4 |
| `settleSkipSeconds` | 0.25 s | rough period after a pluck | 4 |
| `settleMinFrames` | 3 | frames needed in the settle window before a reading counts as settled | 4 |
| `settleSpanSeconds` | 0.5 s | settled median window | 4 |
| `holdSeconds` | 1.0 s | last reading kept after the sound stops | 4 |
| `needleZoneCents` | 50 | needle shown within this | 5 |
| `matchLimitCents` | 190 | auto-mode match limit and "tune up/down" limit; a test checks it stays below 200 | 5 |
| `manualFarLimitCents` | 700 | manual mode: "far below/above" up to this, "not this string" beyond; must stay below 1020 | 5 |
| `inTuneCents` | 3 | in-tune mark within this | 5 |
| `analysisQueueDepth` | 16 chunks | stream buffer before chunks are dropped | 3 |
| `captureSeconds` | 5 s | length of the debug capture buffer | — |
| `tapBufferSize` | 1024 samples | chunk size requested from `installTap` (iOS may use another) | 3 |

### iOS layer

The app's minimum iOS version is 17, for `AVAudioApplication` and
`@Observable`. It declares `NSMicrophoneUsageDescription`; without it, iOS
ends the app when it asks for the microphone.

#### AudioSource: microphone or file

The rest of the iOS layer doesn't talk to the microphone directly. It talks to
an `AudioSource` protocol:

*   `messages: AsyncStream<AudioMessage>`;
*   `start()`, `stop()`;
*   `requestPermission() async -> Bool`;
*   a callback for system events, which `TunerModel` receives on the main
    actor. System events don't go through the stream.

`AudioMessage` has one case, `.chunk(seq, samples, sampleRate, hostTime)`:

*   `seq` is a sequence number that increases by one per chunk, so dropped
    chunks show up as a gap. It never restarts for the life of the source,
    including across `stop()` and `start()`. `AnalysisActor` takes the
    first chunk it sees, and the first chunk after each detector reset, as
    the new baseline, so a restart is never counted as a drop;
*   `samples` is channel 0 as `[Float]`;
*   `hostTime` is the audio timestamp, used only to show the chunk interval
    in the overlay (Q1).

There are two implementations:

*   **`AudioInput`**, the microphone, described below. Used in every normal
    run.
*   **`FileAudioSource`**, used only by tests.
    *   It reads one or more WAV files from the app bundle with
        `AVAudioFile`.
    *   It cuts them into 1024-sample chunks and sends them into the same
        `AsyncStream`, either at real-time pace (UI tests, 16-chunk buffer
        like the microphone) or as fast as possible (stream tests, with an
        unbounded buffer, so no chunk is dropped).
    *   In UI tests it plays the first named file, then waits. A debug-only,
        invisible `debugNextAudio` button starts the next file, so a UI test
        can tap buttons between clips.
    *   It grants permission at once.
    *   It can skip a sequence number on request, to test dropped chunks.

    The app picks it only in debug builds, and only when launched with the
    argument `-audioSource file:<name>[,<name>…]`.

Everything after the source is the same code in tests and in real use:

*   the stream;
*   `AnalysisActor` and `Detector`;
*   `TunerModel`, `reduce` and effects;
*   `TunerView`.

The Mac tests don't cover:

*   the microphone hardware;
*   AVAudioSession handling inside `AudioInput`;
*   the real permission prompt;
*   real interruptions and route changes;
*   the phone's chunk timing;
*   performance on the phone.

The device checklist and the debug overlay cover those.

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
    *   sends `.chunk(seq, samples, sampleRate, hostTime)` into an
        `AsyncStream<AudioMessage>.Continuation`.

    The closure does no analysis. It doesn't touch the detector or wait on
    anything.
*   **Notifications:** it observes `interruptionNotification`,
    `AVAudioEngineConfigurationChange` and
    `mediaServicesWereResetNotification`, turns them into events, and passes
    them to `TunerModel` through the system-event callback. It doesn't
    observe route changes: a new sample rate shows up in the chunks, and the
    overlay reads the current input port when it redraws. The app's
    lifecycle is not watched here either: `backgrounded` and `foregrounded`
    come from the app's `scenePhase` (see TunerModel).
*   **Commands:** `start()` and `stop()`, called by `TunerModel` when it
    carries out the `startAudio` and `stopAudio` effects. `start()` creates
    a new `AVAudioEngine`, sets up the session and installs the tap at the
    input node's current format. A new engine each time is what Apple's
    guidance asks for after a media-services reset, and costs nothing
    otherwise. If
    the engine fails to start, it sends `audioStartFailed`. `stop()` removes
    the tap and stops the engine. The app stops listening in the
    background.

#### AudioMessage stream: why the order is guaranteed

`AsyncStream` delivers items in the order they were sent, and the actor reads
them in a single `for await` loop. So chunks are processed one at a time, in
order. This avoids the problem of creating a new `Task` per chunk, where
chunks could reach the actor out of order.

The buffering policy is `.bufferingNewest(16)`. If analysis falls behind by
more than 16 chunks, the oldest chunks are dropped instead of memory growing
without limit. A drop can't be announced by a message in the same stream,
because that message could be dropped too. Instead, `AnalysisActor` checks
each chunk's sequence number. When it sees a gap, it resets the detector,
because a gap in the audio would corrupt its window, and adds the gap to the
drop count shown in the debug overlay.

#### AnalysisActor

AnalysisActor owns:

*   one `Detector`, recreated when a chunk arrives at a new sample rate,
    carrying over the last `pluckID`;
*   a capture ring buffer holding the last 5 s of raw samples.

Its single loop:

1.  Read the next `AudioMessage`.
2.  If its sequence number shows a gap, reset the detector and count the
    gap.
3.  Append the samples to the capture ring buffer.
4.  Call `detector.process`.
5.  If a `Reading` came back, send it to `TunerModel` on the main actor.

At most one reading comes back per chunk: about 47 per second with
1024-sample chunks, and about 10 per second with 100 ms chunks. That is
within what the main thread can draw, so readings are not throttled.

The loop's body is one method, `consume(message)`. The Mac integration tests
call it directly, one chunk at a time, so they are exact and repeatable.

It also handles two commands: reset the detector with a new epoch, and hand
over a copy of the capture ring buffer for a debug capture.

#### TunerModel

TunerModel is a `@MainActor @Observable` class. It holds `State`. For each
event it:

1.  runs `reduce`;
2.  stores the new state;
3.  carries out the returned effects, by calling the `AudioSource`,
    `AnalysisActor`, or opening Settings.

It holds no decision logic of its own. Two small pieces of wiring sit
next to it:

*   **Lifecycle:** the App struct's root scene (not `TunerModel`) watches
    `scenePhase` and sends events to `TunerModel`. `.active` sends
    `foregrounded` and `.background` sends `backgrounded`. `.inactive` is
    ignored: it happens for Control Center, call banners and the
    permission alert, none of which should resume or pause listening. The
    first `.active` at launch is not sent, because `appLaunched` covers it.
    Nothing else watches the app's lifecycle.
*   **Screen awake:** `TunerModel` sets `isIdleTimerDisabled` to match
    whether the state is `.listening`.

#### TunerView

TunerView is one SwiftUI screen, with no navigation stack.

*   **Top:** a row of six string labels.
    *   In auto mode, the row shows which string is locked. It can't be
        tapped.
    *   In manual mode, the current string is highlighted and tapping a
        string sends `tap(index)`.
*   **Middle:** the readout for the current display state:
    *   needle with cents, greyed while rough (manual mode), with an in-tune
        mark;
    *   "tune up" or "tune down";
    *   "far below, tighten" or "far above, loosen" (manual mode);
    *   "not this string" (manual mode);
    *   "unclear — use manual mode" (auto mode);
    *   "listening…" (settling, auto mode);
    *   "play a string" (waiting) or "no signal".

    Based on the listening state, it shows instead:
    *   "paused — tap to resume". The tap sends `resumeTapped`;
    *   for denied permission, "Mic permissions needed" and an "Open
        Settings" button.
*   **Swipes (manual mode only):** a horizontal drag across the middle area
    sends `swipeNext` (left) or `swipePrevious` (right). The drag must be
    longer than a minimum distance, and it stays clear of the screen edges and
    the home indicator.
*   **Bottom:**
    *   the broken-string button, which sends `toggleManual`. It is shown as
        active while manual mode is on. Its VoiceOver label is "Manual
        mode".
    *   the expiry line, for example "build expires in 3 days".
*   **VoiceOver:** labels on the string labels and the readout. The
    readout's label is the current state as text, for example "G string, 4
    cents flat", "G string, 1 cent sharp" or "G string, in tune" (whole
    cents; 0 reads "in tune"). It always matches the screen. Spoken updates
    are separate announcements, made only when the display state changes or
    a settled reading moves by 1 cent or more, and at most once per second,
    so VoiceOver isn't flooded.

The broken-string icon is a custom SF Symbol-style image drawn for the app.
SF Symbols has no broken-string symbol.

#### Debug overlay and capture (debug builds only)

*   **Overlay:** Hz and cents to 0.1, plus confidence, phase, and `pluckID`.
    It also shows the mode, the locked string, the subharmonic multiple k, the dropped-chunk count, the sample rate, the
    input port, the build tag, and the `installTap` chunk interval (open
    question Q1).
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
    example: "auto: low E in tune, then A 20 cents sharp", or "manual: slack
    G rising into tune". The same scenarios drive the Linux tests and the Mac
    end-to-end tests.
*   **`tuner-synth`** writes test-tone and synthetic WAVs.
    *   It writes the tones the Mac plays for goal G2.
    *   It writes the few WAV clips the Mac UI tests play. The Mac
        integration tests don't need files: they render scenarios in memory
        with `TunerTestSupport`.
*   **`tuner-trace`** prints one line per analysis frame for a WAV file, with
    the same fields as the debug overlay. This lets a debug capture from the
    phone be replayed on Linux. With `--level <Hz>` it instead measures the
    level at that frequency against the noise floor, without the detector,
    for the G2 playback check.
*   **`scripts/test.sh`** runs the tests with the Swift 6.4.2 toolchain
    installed at `~/.local/share/swift-6.4.2`, or with `swift` on the Mac.
    It has two tiers; see the test strategy below.
*   **A pre-commit hook** enforces G7's import rule: it blocks every
    `import` in `Sources/TunerCore`, except `import Darwin` and
    `import Glibc` in `Math.swift`. It also runs `swift format lint` and
    the fast tier.
*   **A pre-push hook** runs the full tier when anything under
    `Sources/TunerCore/` or `Sources/TunerTestSupport/` changed since the
    remote branch.

### Test strategy

There are no recordings with a known correct answer for now; see Future
Improvements. Correctness rests on synthetic signals, whose frequency is known
exactly, and on the G2 test tones played to the phone.

Tests run at five levels.

| Platform | Tier | Build | What | When |
|---|---|---|---|---|
| Linux | Fast | Debug | Arithmetic, YIN steps on clean tones, detector streaming behaviour, `classify`, `matchString`, `reduce`, expiry | Every commit (pre-commit hook) |
| Linux | Full | Release | Fast tier, plus the goal suites (G3, G4, G5, lock), the scenarios, and the performance test | Before pushing core changes (pre-push hook), at the end of each milestone, and with `scripts/test.sh --full` |
| macOS | Fast (Darwin math) | Debug | `swift test` on macOS: the fast tier through the Darwin math path | `scripts/mac-check.sh` |
| iOS Simulator | Integration | Debug | Each scenario is rendered in memory and fed chunk by chunk through `AnalysisActor` → `TunerModel`, checking the sequence of states; separate tests check the stream's order and drop handling | `scripts/mac-check.sh` |
| iOS Simulator | UI | Debug | The app is launched with the file source, then taps, swipes and readout labels are checked for each CUJ | `scripts/mac-check.sh --ui`, from milestone 5 and before each tagged install |

Full-tier tests carry the swift-testing tags `.slow` or `.performance`, and
the trait `.enabled(if: TUNER_FULL == "1")`, read from the environment. This
Swift version can only filter tests by name on the command line, not by tag,
so the environment switch is what keeps them out of the fast tier.
`scripts/test.sh --full` sets `TUNER_FULL=1` and builds in release. The
pre-commit hook runs the fast tier; the pre-push hook runs the full tier
when core, test-support or test code, or `Package.swift`, changed.

The suites that back the goals (full tier):

All of these run through `Detector` → `reduce` and check the locked string
or the display, so they test the path the app uses.

*   **String identification (G3):** each string detuned from −180 to +180
    cents in 10-cent steps, with a weak fundamental, strong harmonics, an
    attack transient and a pitch glide, is locked to the right string, and
    never to another.
*   **Harmonic errors (G4):** each string with its fundamental 20 dB down or
    missing, or with its 2nd, 3rd or 4th harmonic strongest, is never
    matched to a different string. Named cases: low E read as E3, B or high
    E; A read as high E.
*   **Steady lock:** a low E with high E and B ringing quietly in the
    background keeps the low E lock for the whole note.
*   **Onsets:** re-plucking the same string while it rings gives a new
    `pluckID`; plucking a second string while the first rings gives a new
    `pluckID`; peg-turning noise without a pluck gives none.
*   **Manual wrong string (G5):** all 30 wrong (expected, plucked) pairs,
    with the plucked string detuned from −180 to +180 cents, never give the
    needle, "tune up" or "tune down".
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
toggle, the manual-pass end on high E, no wrap on low E, and every row of
the listening table, including each event in a state where it must do
nothing), `classify`, `matchString`, and `daysRemaining` have table-driven
tests.

The identification, harmonic-error, and wrong-string suites are written
before the detector.

## Alternatives Considered

Alternatives are numbered in document order. "Concepts brief" refers to
[`concepts_brief.md`, Alternatives Weighed](../../concepts_brief.md#alternatives-weighed),
which records the two review rounds of the brainstorm.

### Interaction model

#### Alternative 1: Fixed low-to-high walkthrough as the only mode

*   **Pros**:
    *   The app always knows which string to expect, so a harmonic error is
        caught by comparison ("not this string").
    *   Simpler detection: no string matching.
*   **Cons**:
    *   A swipe after every string.
    *   A second pass means stepping through all six strings again.
    *   The hands leave the guitar.
*   **Reason for Rejection**: Originally chosen in the concepts brief;
    replaced by the author during drafting, because automatic detection gives
    a better everyday flow and the detector already searches the full range.
    The walkthrough is kept as manual mode, for badly detuned or new strings.

#### Alternative 2: Auto-detect only, no manual mode

*   **Pros**: one mode, the least UI, and nothing to explain.
*   **Cons**: a string more than 190 cents off is shown as "unclear", or
    matched to its neighbour. The app can then tell the author to tune the
    wrong way, and there is no way to correct it.
*   **Reason for Rejection**: Rejected by author: new strings and a guitar
    left untouched for a long time are real cases that need a fallback.

#### Alternative 3: Auto-detect, with tap-to-lock on any string

*   **Pros**: no separate mode screen; a tap fixes the target string.
*   **Cons**: lock and unlock are an invisible state that is easy to forget.
    It has no clear way back to auto mode, and no manual order for a fully
    detuned guitar.
*   **Reason for Rejection**: Rejected by author: an invisible lock state
    costs more than a separate mode behind one visible button.

#### Alternative 4: Manual mode with wrap-around for a second pass

*   **Pros**: the whole tuning, two passes included, can stay in manual mode.
*   **Cons**: it duplicates what auto mode does well.
*   **Reason for Rejection**: Rejected by author: auto mode already does a
    second pass with no swipes, so one manual pass is followed by an
    automatic return to auto mode.

#### Alternative 5: Auto-advance in manual mode once a string is in tune

*   **Pros**: no swipe needed.
*   **Cons**: it fires too early when the pitch passes through the in-tune
    zone while the peg is being turned. The author loses control of when a
    string is "done".
*   **Reason for Rejection**: Rejected by author for this version. Swiping
    left on high E is also what ends the manual pass.

#### Alternative 6: Naming the wrong string in manual mode ("that's D, not A")

*   **Pros**: more informative.
*   **Cons**: it needs reliable string identification inside manual mode,
    which is the case where pitches are far from targets.
*   **Reason for Rejection**: Rejected by author: "not this string" and the
    far hints are enough, and auto mode already names strings.

#### Alternative 7: One limit for both modes

*   **Mechanism**: the auto-mode match limit (190 cents) also decides when
    manual mode says "not this string". There are no "far below" or "far
    above" hints.
*   **Pros**:
    *   One constant fewer.
    *   A wrong string plucked in manual mode always shows "not this string",
        never a direction.
*   **Cons**: a new string more than 190 cents below its target shows "not
    this string" while it is the very string being tuned, so manual mode
    gives no direction in the case it exists for.
*   **Reason for Rejection**: Rejected by author in design review: manual
    mode should give a direction for a new string. The far hints are kept,
    accepting that a wrong string within 700 cents gets a direction too
    (CUJ 5).

#### Alternative 8: Lock the string on the first reading only

*   **Mechanism**: auto mode matches the first reading of each pluck and
    keeps that string for the whole note.
*   **Pros**: the simplest rule; the highlight never moves within a note.
*   **Cons**: the first reading is taken during the attack, where pitch
    glides and harmonics are strongest. One misread frame locks the wrong
    string for the whole note.
*   **Reason for Rejection**: Rejected in design review: the attack frames
    are the least reliable part of a note. The string is matched instead on
    the first settled reading, which needs at least three frames after the
    attack.

#### Alternative 9: Lock only after several readings agree

*   **Mechanism**: no string is shown until N consecutive readings of a pluck
    match the same string.
*   **Pros**: the highlight never moves once shown.
*   **Cons**: nothing is shown during the wait, and a misread attack that
    lasts longer than N readings still locks wrong.
*   **Reason for Rejection**: Rejected by author in design review in favour
    of matching once, on the first settled reading, which waits about as
    long and skips the attack entirely.

#### Alternative 10: Provisional lock, confirmed on the first settled reading

*   **Mechanism**: the first rough reading's match is shown at once as a
    provisional (outlined) highlight. The first settled reading matches
    again and replaces it with a final (solid) one.
*   **Pros**: the string label appears immediately after a pluck.
*   **Cons**:
    *   A lock flag, two highlight styles and a re-match rule.
    *   It knowingly shows a wrong string and direction for about 250 ms
        when the attack is misread, and the highlight can move more than
        once during an attack glide.
    *   No goal or CUJ needs the label sooner than 250 ms.
*   **Reason for Rejection**: Rejected by author in design review in favour
    of showing "listening…" until the first settled reading, then locking
    once.

### Pitch detection

#### Alternative 11: aubio as a linked C library

*   **Pros**: three YIN variants; builds on Linux, macOS and iOS
    ([aubio.org](https://aubio.org)).
*   **Cons**: GPL-3.0.
*   **Reason for Rejection**: Rejected by author: the app may go on the App
    Store under MIT. Using its command-line tool as a test oracle on
    recordings is deferred, together with recordings (Future Improvements).
    Its source code is not read.

#### Alternative 12: AudioKit pitch tap

*   **Pros**: a ready-made pitch tap in an iOS audio framework
    ([AudioKit](https://github.com/AudioKit/AudioKit)).
*   **Cons**:
    *   A large, Apple-only framework that can't be tested on Linux.
    *   Its tracker is FFT-based, with no demonstrated ±2-cent accuracy at
        82 Hz.
    *   It returns only a frequency, so the subharmonic check and the
        confidence rules can't be built in.
*   **Reason for Rejection**: Rejected in review (concepts brief): it can't
    be tested on Linux and can't host the subharmonic check.

#### Alternative 13: Small Swift pitch libraries (Beethoven, Pitchy)

*   **Pros**: Swift, MIT-licensed. [Beethoven](https://github.com/vadymmarkov/Beethoven)
    includes a YIN estimator; [Pitchy](https://github.com/vadymmarkov/Pitchy)
    converts between frequencies and notes.
*   **Cons**: tied to AVFoundation and Accelerate, so they can't be tested on
    Linux.
*   **Reason for Rejection**: Rejected in review (concepts brief) for that
    reason. They may be read for reference and credited in
    `THIRD_PARTY_NOTICES` if code is adapted.

#### Alternative 14: sevagh/pitch-detection (C++, MIT)

*   **Pros**: YIN and MPM, permissive licence
    ([sevagh/pitch-detection](https://github.com/sevagh/pitch-detection)).
*   **Cons**: written in C++, so calling it from Swift needs C++ interop
    setup on both platforms.
*   **Reason for Rejection**: Rejected in review (concepts brief) as a
    dependency, for the build setup it adds. It may be read for reference.

#### Alternative 15: FFT peak picking

*   **Pros**: simple, and fast with Accelerate.
*   **Cons**:
    *   With bin spacing alone, 2 cents at 82 Hz (0.1 Hz) needs about 10 s of
        audio. Interpolating between bins shortens this, but harmonics bias
        the result.
    *   It reports the wrong octave when the fundamental is weak.
    *   Accelerate doesn't exist on Linux.
*   **Reason for Rejection**: Rejected in review (concepts brief): too slow
    for a live needle at 82 Hz, and wrong with a weak fundamental.

#### Alternative 16: McLeod Pitch Method (MPM)

*   **Pros**: a related autocorrelation method with a different
    normalisation.
*   **Cons**: no advantage for this design. Its peak-picking rule doesn't map
    as directly onto the "shortest clear period" check.
*   **Reason for Rejection**: Rejected in review (concepts brief) in favour
    of YIN, whose first-dip rule is the "shortest clear period" check.

#### Alternative 17: Apple SoundAnalysis or AVAudioUnitTimePitch

*   **Pros**: built into iOS.
*   **Cons**: neither measures fundamental frequency.
*   **Reason for Rejection**: Rejected in review (concepts brief): neither
    measures pitch.

### iOS layer

#### Alternative 18: Run analysis inside the tap callback

*   **Pros**: fewest moving parts, lowest delay.
*   **Cons**: the detector needs `@unchecked Sendable`, which turns off Swift
    6's thread-safety checks for it. Audio backs up if one analysis outlasts
    a chunk.
*   **Reason for Rejection**: Rejected by author in favour of a dedicated
    actor.

#### Alternative 19: A serial DispatchQueue owns the detector

*   **Pros**: ordered processing, a familiar pattern.
*   **Cons**: also needs `@unchecked Sendable`. Swift can't prove the
    detector is only used on that queue.
*   **Reason for Rejection**: Rejected by author in favour of a dedicated
    actor. The actor's `AsyncStream` gives the same ordering with full
    compile-time checking.

#### Alternative 20: Build timestamp for the expiry countdown

*   **Pros**: no undocumented file format.
*   **Cons**:
    *   It needs a build script in the Xcode project, edited by hand on the
        Mac.
    *   It only estimates the expiry; it doesn't read the actual date.
*   **Reason for Rejection**: Proposed in the concepts brief; rejected during
    drafting in favour of reading `ExpirationDate` from
    `embedded.mobileprovision`, which hides the countdown if parsing fails.

### Testing

#### Alternative 21: A Mac test target that drives the real audio session

*   **Pros**: automated tests for permission, interruptions and route changes.
*   **Cons**: AVAudioSession doesn't exist on macOS, and the Simulator can't
    produce real interruptions or route changes.
*   **Reason for Rejection**: Rejected in review (concepts brief). During
    drafting the author chose file-driven integration and UI tests in the
    Simulator instead. They cover everything after the audio source.
    Session handling is checked by hand on the phone.

#### Alternative 22: Simulator integration tests without UI tests

*   **Pros**: fast and repeatable. Covers the actor, the stream, `TunerModel`
    and Swift 6 concurrency.
*   **Cons**: the screen, gestures and the broken-string button go untested
    until the phone.
*   **Reason for Rejection**: Rejected by author: the screen and gestures are
    where the CUJs live, so they need an automated check before each install.

#### Alternative 23: macOS package test with AVFAudio only

*   **Pros**: cheap; no Xcode test targets.
*   **Cons**: it skips the app-layer code (`AnalysisActor`, `TunerModel`,
    views).
*   **Reason for Rejection**: Rejected by author: the app-layer concurrency
    code is where Swift 6 failures are most likely, so it needs tests.

#### Alternative 24: Recordings with a known correct answer, and an aubio oracle

*   **Pros**:
    *   Tests on real phone audio: generated tones recorded on the phone
        (known frequency), and labelled real plucks.
    *   aubio's `aubiopitch` as an independent cross-check.
*   **Cons**: recording, labelling and keeping files in the repository add
    work before the app is even usable.
*   **Reason for Rejection**: Deferred by author. Kept as a future
    improvement.

#### Alternative 25: Running aubio inside `swift test`

*   **Pros**: always up to date.
*   **Cons**: tests would fail on any machine without aubio installed,
    including the Mac.
*   **Reason for Rejection**: Rejected in review (concepts brief). Committed
    reference files would be used instead, once recordings are added
    (Future Improvements).

### Verification and distribution

#### Alternative 26: A reference tuner as ground truth

*   **Pros**: direct comparison on real plucks.
*   **Cons**: the author doesn't own one, and its own accuracy would need
    checking.
*   **Reason for Rejection**: Rejected by author: their ear decides (G1).
    Generated test tones give the objective check (G2).

#### Alternative 27: The 5th/7th-fret harmonic method for checking by ear

*   **Pros**: a common way to tune by ear.
*   **Cons**: it tunes pure intervals. Pure fourths are about 2 cents
    narrower than equal-tempered ones, and the errors add up across
    strings. The G–B comparison gives a pure major third, about 14 cents
    off. A correctly tuned guitar would sound wrong.
*   **Reason for Rejection**: Rejected in review (concepts brief): a correct
    result would fail the check. G1 uses fretted unisons and one harmonic
    unison, which equal temperament keeps exact.

#### Alternative 28: TestFlight or a paid developer account now

*   **Pros**: one-year signing, no weekly reinstall.
*   **Cons**: $99 per year.
*   **Reason for Rejection**: Rejected by author for this version. The paid
    account is the fallback if the weekly reinstall stops the app being used.
    AltStore/SideStore were deferred by author.

#### Alternative 29: Running the app in a macOS VM to tune

*   **Pros**: no phone needed during development.
*   **Cons**:
    *   The virtual sound device can resample and delay audio.
    *   macOS on non-Apple hardware breaks Apple's licence terms.
*   **Reason for Rejection**: Rejected by author. The iPhone is the only
    device whose readings count.

### Build configuration

#### Alternative 30: Developer tools in Release builds

*   **Mechanism**: the overlay, capture and file source are switched on by
    a custom `DEVTOOLS` compilation flag set in both configurations, and the
    phone runs Release builds.
*   **Pros**: everything runs optimised, including the app layer.
*   **Cons**: an extra Xcode setting, and Release builds are harder to step
    through in the debugger.
*   **Reason for Rejection**: Rejected by author in favour of optimising
    only `TunerCore` in Debug builds. Kept as the fallback if Xcode refuses
    that setting for the local package.

#### Alternative 31: A separate test target for slow tests

*   **Mechanism**: the full-tier tests live in `TunerCoreSlowTests`, and
    the fast tier skips that target by name.
*   **Pros**: it is obvious which tier a test is in.
*   **Cons**: moving a test between tiers means moving its file, and two
    targets share the same helpers.
*   **Reason for Rejection**: Rejected by author: an environment switch on
    each slow test scales better and keeps one test target.

#### Alternative 32: A native macOS destination (multiplatform target)

*   **Mechanism**: one SwiftUI target built for iOS and macOS (Xcode's
    Multiplatform template), with `#if os(iOS)` branches where the app uses
    iOS-only APIs.
*   **Pros**: a real Mac app; the integration tests could run natively.
*   **Cons**: four files use iOS-only APIs (`AVAudioSession` in
    `AudioInput`, `DebugOverlay` and `CaptureExporter`; `UIKit` in
    `CaptureExporter` and `TunerModel`), so the Mac needs a second audio
    path, a different share sheet and a sandbox audio-input entitlement.
    That second path is only checked by hand, and Mac pitch readings are
    not evidence anyway (NG9).
*   **Reason for Rejection**: Rejected by author in milestone 3: running
    the iOS app on the Mac ("Designed for iPhone/iPad", Apple silicon)
    gives a Mac build with no code changes.

#### Alternative 33: Mac Catalyst

*   **Mechanism**: the iOS target with the Mac Catalyst destination.
*   **Pros**: UIKit and `AVAudioSession` mostly work, so few code changes.
*   **Cons**: still needs guards (idle timer, the Settings link) and its own
    build settings; the UI is iPad-like anyway.
*   **Reason for Rejection**: Rejected by author in milestone 3, for the
    same reason as Alternative 32.

#### Alternative 34: Committing the Xcode project

*   **Mechanism**: commit `App/FreeAsInGuitar.xcodeproj` (without
    `xcuserdata/`), either as Xcode writes it, with the author's
    `DEVELOPMENT_TEAM`, or with the team moved to a git-ignored
    `Signing.local.xcconfig` included from a committed `Signing.xcconfig`.
*   **Pros**: a clone or fork builds without repeating entry 41; the agent
    can read and check the settings with `git pull`; later project changes
    (such as the UI test target in milestone 5) are recorded in git.
*   **Cons**: as written by Xcode, the public repository carries the
    author's team ID, and a fork must edit a tracked file to sign. The
    xcconfig variant avoids both but needs extra setup in Xcode.
*   **Reason for Rejection**: Rejected by author in milestone 3: nothing
    from the author's Apple account goes into the public repository.
    Repeating entry 41 per clone is accepted.

#### Alternative 35: Committing debug captures

*   **Mechanism**: save captures in `debug-captures/` and push them; the
    agent reads them after `git pull`. Entry 73 as first written.
*   **Pros**: one channel (git) for everything; captures are kept with the
    commit they were made on.
*   **Cons**: the repository is public, and a capture is 5 s of the
    phone's microphone: anything said or heard in the room is published.
    WAVs also grow the history permanently.
*   **Reason for Rejection**: Rejected by author in milestone 3: captures
    stay on the Mac (git-ignored) and go to the VM by `gcloud compute scp`,
    like `mac-check.log`.

#### Alternative 36: Keeping both difference methods

*   **Mechanism**: keep `DifferenceMethod` with `fft` and `direct` (the
    `SIMD8` direct sum) in `TunerCore`, selectable from the overlay.
*   **Pros**: the direct sum is exact in Float and simple to read; a
    second implementation to compare against on the phone.
*   **Cons**: about 3 times the work (Mac: 0.169 s against 0.060 s per
    10 s of audio), a second unsafe-pointer loop, an overlay control and
    a test that exist only for the comparison.
*   **Reason for Rejection**: Rejected by author at the end of milestone
    3: both passed the speed check on the iPhone with no visible
    difference, so only the FFT is kept. `YINTests` still checks it
    against a Double direct sum.

## Risks & Mitigations

| Risk | Impact | Mitigation | Milestone |
|---|---|---|---|
| The detector reads a harmonic instead of the note | A wrong string shown, possibly as in tune | Subharmonic check at 2, 3 and 4 times the lag; G4 suite with named harmonic cases; debug captures replayed with `tuner-trace` | 2, 4 |
| The attack is misread and the wrong string is locked | Wrong string and direction for the whole note | No string is matched until the first settled reading; G3 run through the lock path with attack glides | 2, 4 |
| Missed or false onsets | Stale lock, or the display jumping during a note | Refractory period; lock released when a reading leaves the match limit; onset suites | 2, 4 |
| The audio engine stops (configuration change, media reset, failed start) | App stuck on "no signal" | Engine-restart events in `reduce`, acting only while listening; a new engine on each start; "paused — tap to resume" | 3 |
| Audio starts in the wrong state (no permission, background, paused) | Battery drain, or the permission screen lost | Every listening event in `reduce` acts only from the states listed in its table; cross-state rows in `ReduceTests` | 2 |
| Apple changes the `embedded.mobileprovision` format | No expiry countdown | Countdown hidden if parsing fails; the app still works | 5 |
| The weekly reinstall leads to the app being abandoned | G1 fails | Countdown on screen; the paid account is the fallback (Alternative 28) | 6 |
| Mac speakers don't reproduce 82 Hz for G2 | A failure blamed on the detector, or G2 untestable | Pre-check that one of the first three harmonics is 20 dB above the noise; an untested tone blocks G2 | 4 |
| Manual far hints give a direction for a wrong string | The author turns the wrong peg | Hints say "far" and never show the needle; the wrong string is at least 220 cents away (CUJ 5, Alternative 7) | 5 |
| CPU and battery use | Dropped chunks, warm phone | Release-build performance test; engine stops in the background and during interruptions | 3 |

**Security and privacy.** The app has no network access. The file audio
source exists only in debug builds and is chosen by a launch argument. The
only file the app parses is its own provisioning profile.

**Scalability.** Not applicable: one user on one device.

## Non-Functional Requirements

*   **Privacy:**
    *   No network access, no analytics, no accounts.
    *   Audio is processed in memory and thrown away. The exception is a
        debug capture, which the author starts by hand.
    *   On the App Store, the privacy label would be "Data Not Collected".
*   **Performance:**
    *   Estimate: the difference function over a 2048-sample window and up
        to 738 lags (65 Hz at 48 kHz) is about 1.5 million multiply-adds per
        hop. At 187.5 hops per second, that is about 280 million per second.
        This is an estimate, not a measurement.
    *   Measured in milestone 2 on the VM, an e2-medium whose two shared
        vCPUs swing between full and about half speed from one run to the
        next (it doesn't show as steal time, so CPU time doesn't help):
        *   The direct sum (with `SIMD8` loops) first measured 1.0 s per
            10 s of audio while bursting and 1.8 s throttled. Part of that
            was a second cost: `rmsDBFS` was generic, and in Debug, where
            `TunerCore` is optimised file by file, `Detector.swift` called
            it unspecialised. It now takes an `ArraySlice<Float>`. Hot
            helpers called from another file in `TunerCore` must not be
            generic.
        *   The difference function is now computed through the
            autocorrelation with an FFT (entry 81). Measured back to back
            with `tuner-trace --bench`: FFT 0.22 s, direct 0.73 s per 10 s
            of audio (3.3 times). The performance test with the FFT took
            0.34–0.51 s across repeated runs in Release and Debug.
            On the Mac (milestone 3, Apple silicon): FFT 0.060 s, direct
            0.169 s per 10 s of audio (2.8 times; 0.6 % and 1.7 % of real
            time).
        *   Both methods were kept through milestone 3 and compared on
            the Mac (`tuner-trace --bench`) and on the iPhone (an overlay
            switch, during the speed check). On the iPhone both passed,
            with 0 dropped chunks and a steady 100 ms chunk interval, and
            the author saw no difference between them. Decided by the
            author at the end of milestone 3: only the FFT is kept
            (Alternative 36). The direct sum survives only as the test
            reference in `YINTests`.
    *   Budgets:
        *   on Linux, the performance test processes 10 s of audio in under
            1 s in a release build. `scripts/test.sh --full` runs it on its
            own, after the other suites, because the VM's two shared cores
            make a timing taken beside them meaningless;
        *   on the iPhone, a 30 s run of a ringing string (Debug build,
            `TunerCore` optimised) shows no dropped chunks in the overlay,
            and the chunk interval stays within ±10 % of its median.
    *   Debug builds of Swift can be 10–50 times slower. The app is run on
        the phone as a Debug build, because the overlay and capture exist
        only there. So `Package.swift` requests optimisation for
        `TunerCore` in every configuration, and only the app layer is
        unoptimised in Debug. Milestone 3 confirmed that Xcode applies this
        setting for the local package (2026-12-07, Xcode 27.2:
        `scripts/check-core-optimised.sh` found `-Onone -O` on `TunerCore`'s
        compile command, so `-O` wins). Had it not, the fallback is a
        custom `DEVTOOLS` flag that keeps the tools in Release builds
        (Alternative 30).
*   **Battery:** the engine stops in the background and during interruptions.
    It also stops when permission is denied.
*   **Latency:**
    *   The first settled reading arrives about 250 ms after a pluck, plus
        the chunk interval (Q1). In auto mode this is when the string label
        appears; until then the screen shows "listening…". The settled
        median covers a full 500 ms from about 750 ms.
    *   Both are measured in milestone 3 and tuned in milestone 4.
*   **Accessibility:** VoiceOver labels on the string labels, the readout, and
    the broken-string button. The display states are also given in text, not
    only by colour.
*   **Rollout and rollback:**
    *   Only tagged commits (`device-YYYYMMDD`) are installed on the phone.
    *   Rolling back means rebuilding an earlier tag in Xcode.
    *   No data is saved, so there is nothing to migrate.

--------------------------------------------------------------------------------

## Additional Resources

*   [`concepts_brief.md`](../../concepts_brief.md): the brainstorm brief and
    two rounds of review findings.
*   A. de Cheveigné and H. Kawahara, "YIN, a fundamental frequency estimator
    for speech and music", J. Acoust. Soc. Am. 111(4), 2002,
    [doi:10.1121/1.1458024](https://doi.org/10.1121/1.1458024).
*   [aubio](https://aubio.org) 0.4.9 `aubiopitch` (Debian package
    `aubio-tools`), considered as a test oracle and deferred.

## Future Improvements

*   **Paid developer account:** one-year signing, if the weekly reinstall gets
    in the way of using the app.
*   **App Store release:** this needs privacy labels ("Data Not Collected"),
    App Review, and moving from the `.dev` bundle ID.
*   **Auto-advance in manual mode:** revisit if swiping gets annoying.
*   **`AVAudioSinkNode`:** if `installTap` chunks turn out too slow (Q1).
*   **Recordings with a known correct answer:**
    *   generated tones recorded on the phone, checked against their known
        frequency;
    *   labelled real plucks, checked for string and display state;
    *   an `aubiopitch` cross-check on both, through committed reference
        files (Alternative 24).
*   **Notes above 400 Hz:** the pitch search stops at `maxHz` (400 Hz),
    which covers the open strings and the match limits. A higher note reads
    an octave low. Found on the phone in milestone 3: A4 (high E, 5th fret,
    440 Hz) read as 220 Hz. The 12th fret on A reads 220 Hz, which is
    right (A3). This doesn't affect tuning open strings or the G1 unison
    checks (the highest is E4, 330 Hz). Reading higher fretted notes, for
    example to check intonation at the 12th fret, would need it.
    Options:
    *   raise `maxHz`, then recheck the subharmonic check and the lag range;
    *   or show "out of range" instead of a wrong reading.
*   **Other tunings:** the tuning is a data list, but each new tuning needs
    its gap table and match limit re-derived (drop D has a 700-cent gap at
    the bottom), plus a picker.

--------------------------------------------------------------------------------

## Detailed Implementation Plan

Paths are relative to the repository root. "Agent" means the coding agent on
the Linux VM. "Author" means work done by hand on the Mac or iPhone. This
plan gives signatures and pseudocode, not full implementations.

### Build order (milestones)

| # | Milestone | Done when | Files (entry numbers) |
|---|---|---|---|
| 1 | Toolchain and skeleton | `scripts/test.sh` passes on Linux with Swift 6.4.2; hooks installed | 1–9, 13, 19, 20, 22, 26–28, 37, 39, 40, 62–65, 76–79; 24 and 25 as stubs |
| 2 | Core on synthetic signals | Fast and full tiers pass on Linux: suites G3, G4, G5, lock, scenarios, pure functions | 10–17, 21, 23–25 (full), 29–36, 38, 74, 75, 80, 81. Entries 31–34 (suites G3, G4, G5 and lock) may be committed early with `.disabled("until the detector exists")` once entries 10–12 compile; they are enabled before this milestone ends |
| 3 | First iPhone build | `mac-check.sh` passes, including Simulator integration tests; before the first install, the app runs on the Mac and in the Simulator with the microphone (Stage 2, step 3); the minimal screen (see entry 48) shows Hz, cents and the nearest string with overlay and capture on the phone; the speed check in entry 59 passes | 41–47, 48 (minimal), 52–54, 56 (only the `stream-test` clip), 57, 59, 66–73 |
| 4 | Detector on the phone | G2 test tones read on the phone with the overlay; detector constants retuned; full tier still passes | changes to 9, 11 and 12; 82 (added in milestone 4) |
| 5 | Interaction | The real screen; both modes, all display states, expiry countdown, VoiceOver; `mac-check.sh --ui` passes; display constants retuned | 48 (full), 49–51, 55, 56 (the UI-test clips), 58 |
| 6 | Acceptance | G2 on the iPhone, then G1 over 7 days | 59 (results recorded) |

As of 2026-12-04, Swift 6.4.2 is installed at `~/.local/share/swift-6.4.2`,
and a probe package builds and tests with it.

### Linux → Mac → iPhone workflow

Every change passes Stage 1 before it is pushed and Stage 2 before it is
installed. Stage 3 runs for each tagged install. A stage starts only when the
one before it has passed.

```text
 Stage 1: Linux VM (agent)        Stage 2: Mac (author)               Stage 3: iPhone (author)
 ───────────────────────────      ──────────────────────────────      ─────────────────────────
 write code                       git pull                            tag-device-build.sh
 scripts/test.sh                  scripts/mac-check.sh                Xcode → Run on iPhone
 pre-commit hook                    · swift test (Darwin path)        device checklist
 git push                           · xcodebuild for iOS              play / capture / read overlay
                                  Xcode Previews: all states
                                  run on Mac or Simulator for flow
                                    (required before 1st install)
        ▲                                     │                                    │
        └─ mac-check.log, captures: gcloud compute scp; notes: chat; git push ─────┘
```

**Stage 1, Linux (agent):**

*   Writes code and runs `scripts/test.sh`, or `--full` for detector work. The
    pre-commit hook blocks the commit if a fast test fails; the pre-push hook
    runs the full tier when core or test-support files changed.
*   Regenerates the UI-test WAVs with `scripts/make-test-audio.sh` when the
    scenarios they use change.
*   Pushes to the working branch.
*   Can't compile the iOS layer or its tests (`App/`), so it says in each
    commit message which of those files changed and need a Mac check.

**Stage 2, Mac (author):**

1.  `git pull`, then run `scripts/mac-check.sh`. It runs:
    *   the core import check;
    *   the fast tier with `swift test`, the same suite as Linux but
        through the `Darwin` branch of `Math.swift` (its first run);
    *   an unsigned compile of the app for a generic iOS device (the iOS
        layer's first compile);
    *   the integration tests on an iPhone Simulator, which drive each
        scenario through the real app pipeline;
    *   with `--ui`, also the UI tests, which run the CUJs on screen with the
        file source.

    With `--clean`, both `xcodebuild` steps build into a new, temporary
    folder, so nothing from an earlier build is reused (see entry 68).

    It writes the results to `debug-captures/mac-check.log` (at the
    repository root until milestone 3). The repository is public, so the
    log is not committed (the folder is git-ignored): the author copies it to the VM with `gcloud compute
    scp` into `~/from-mac/`, or pastes its last 50 lines into the chat.
2.  From milestone 5: open Xcode and look through the `#Preview`s in
    `TunerView.swift`. There is one preview per display state in both
    modes.
3.  Run the app on the Mac (My Mac, "Designed for iPhone") and in the iOS
    Simulator. This is required in milestone 3 before the first install
    (added in milestone 3 at the author's request: problems found here cost
    less than on the phone), and optional after that. It checks the flow:
    *   the app launches and the minimal screen appears;
    *   the permission prompt, then readings that change when a string is
        played near the Mac's microphone;
    *   the debug overlay updates, and "Capture" opens the share sheet;
    *   from milestone 5:
        *   the broken-string button;
        *   swipes and taps in manual mode;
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
    use the Capture button and AirDrop the files to the Mac, save them in
    `debug-captures/` (git-ignored), then copy them to the VM with
    `gcloud compute scp` into `~/from-mac/`. The agent replays them with
    `tuner-trace`.

The app makes no network connections.

The author's iPhone runs iOS 27.2.1, which Xcode 27.2 supports (confirmed
2026-12-04). The device checklist refers to this.

### Target Files to Create/Modify

Entries are numbered for stable references, not in file order. Entries
62–68 (scripts) follow entry 40; entries 69–79 come after entry 61.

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
            `TunerTestSupport`. Their `main.swift` files are stubs in
            milestone 1 (entries 24 and 25), so the package builds;
        *   test target `TunerCoreTests`, depending on `TunerCore` and
            `TunerTestSupport`.
    *   `TunerTestSupport` is also a library product, so the Xcode
        integration-test target can use the scenarios.
    *   Test target paths are given in full: `Tests/TunerCoreTests`.
    *   Every target has `swiftSettings: [.treatAllWarnings(as: .error)]`.
    *   `TunerCore` also has `.unsafeFlags(["-O"], .when(configuration:
        .debug))`, which requests optimisation in Xcode Debug builds too
        (see Non-Functional Requirements → Performance). Xcode is expected
        to accept `unsafeFlags` for a local package. On Linux,
        `test.sh --full` also runs the performance test in a debug build,
        which checks the flag early; milestone 3 confirms it in Xcode. If
        Xcode rejects or ignores the flag, use Alternative 30.
    *   No external package dependencies.
*   **Why**: the core has to build the same way on Linux and in Xcode. The
    app target links only `TunerCore`, so test and tool code never ship.

##### 2. `.swift-version` (Create)

*   **Proposed Changes**: contains `6.4.2`.
*   **Why**: records the pinned version, matching the Mac's Xcode 27.2. Tools
    like swiftly read this file.

##### 3. `.gitignore` (Create)

*   **Proposed Changes**: `.build/`, `.swiftpm/`, `*.xcuserstate`,
    `xcuserdata/`, `DerivedData/`, `.DS_Store`. Added in milestone 3:
    `/mac-check.log` (the log's old location),
    `App/FreeAsInGuitar.xcodeproj/` (Alternative 34), and
    `debug-captures/*` except its `README.md` (Alternative 35; it also
    holds `mac-check.log`).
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
*   **Why**: the entry point for a new session or a reader on GitHub.

#### TunerCore library (`Sources/TunerCore/`)

Rule for every file in this target: no `import` statements, except in
`Math.swift`. The pre-commit hook enforces this.

##### 7. `Sources/TunerCore/Math.swift` (Create)

*   **Proposed Changes**:
    *   A conditional import: `Darwin` on Apple platforms, `Glibc` on Linux.
        Any other platform fails with a compile error.
    *   Internal wrappers `log2d(_ x: Double) -> Double`,
        `exp2d(_ x: Double) -> Double` and `log10d(_ x: Double) -> Double`.
        Each calls `Glibc.` or `Darwin.` by its full name, so it can't call
        itself by accident. Other files in `TunerCore` can't see the C
        library, so they round with `.rounded(.down)` and `.rounded(.up)`,
        not `floor` and `ceil`.
    *   `public func cents(_ hz: Double, relativeTo ref: Double) -> Double` =
        `1200 × log2d(hz / ref)`.
    *   `public func frequency(from ref: Double, offsetCents: Double) ->
        Double` = `ref × exp2d(offsetCents / 1200)`.
    *   `log10d` is used for dBFS.
*   **Why**: the author's decision to import the platform C math library
    conditionally, in this one file. The core needs `log2`, `exp2` and
    `log10`, and Swift's standard library doesn't provide them.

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
    `let` per row of the table in [Technical Plan →
    Constants](#constants), using the names and starting values given
    there. Each has a doc comment giving the unit, the meaning and the
    milestone that retunes it. Every constant is a `Double`, except
    `settleMinFrames`, `analysisQueueDepth` and `tapBufferSize`, which are
    `Int`.

    Window and hop are stored in seconds and converted to samples for the
    actual sample rate. They are rounded to whole samples, with the window
    rounded to an even number.
*   **Why**: one place to retune values. Tests use these names, never
    literal numbers.

##### 10. `Sources/TunerCore/RingBuffer.swift` (Create)

*   **Proposed Changes**: `public struct RingBuffer: Sendable` with a fixed
    capacity of `Float`s.
    *   `public init(capacity: Int)`.
    *   `public mutating func append(contentsOf: [Float])`. Older samples
        are overwritten once it is full.
    *   `public var count: Int`, which never exceeds the capacity.
    *   `public func copyLatest(_ n: Int, into: inout [Float])`, oldest
        first. It requires `n <= count` (a precondition) and replaces the
        contents of `into`.
    *   `public mutating func removeAll()`.

    It is public so that `AnalysisActor`'s capture buffer reuses it.
*   **Why**: the detector accepts chunks of any size and reads overlapping
    windows.

##### 11. `Sources/TunerCore/YIN.swift` (Create)

*   **Proposed Changes**: internal pure functions working on a window
    `[Float]`. Lag bounds: `minLag = Int((sampleRate / maxHz)
    .rounded(.down))` and `maxLag = Int((sampleRate / minHz)
    .rounded(.up))`.
    *   `difference(window, maxLag) -> [Float]`, step 2 of the
        paper. It calls `DifferenceFunction` (entry 81), which computes the
        values through an FFT. `analyze` has a variant that takes a
        `DifferenceFunction` to reuse, which the detector holds so it
        allocates nothing per hop. Its correctness is tested in `YINTests`
        against the direct sum; its speed by the performance test.
    *   `cumulativeMeanNormalized(diff) -> [Float]`, step 3.
    *   `firstDip(cmnd, minLag, maxLag, threshold) -> Int?`. It finds the
        first lag below the threshold, then follows the curve down to that
        dip's local minimum (step 4).
    *   `subharmonicCheck(cmnd, lag, maxLag, margin) -> (lag: Int, k: Int)`,
        in pseudocode:

        ```text
        total = 1
        loop:
            for k in 2, 3, 4:                       (smallest first)
                if k × lag > maxLag: skip
                m = index of min cmnd within k × lag ± 2   (clamped to maxLag)
                if cmnd[m] < cmnd[lag] − margin:
                    lag = m, total = total × k, continue loop
            stop
        return (lag, total)
        ```

        Smallest first, then repeat: see Technical Plan step 4 for why the
        largest k would place a reading taken at the 2nd harmonic an octave too
        low.
    *   `parabolicLag(diff, lag) -> Double`. A parabola is fitted through
        the *raw* difference values at lag−1, lag and lag+1 (step 5). At
        `maxLag` it returns the whole lag.
    *   `rmsDBFS(samples) -> Double`, `20 × log10d(rms)`, with −160 for
        silence.
    *   `analyze(window, sampleRate) -> Frame?`. It combines steps 2–5 and
        returns `Frame { hz, confidence = 1 − cmnd[lag], lag, subharmonicK }`,
        or `nil` if `firstDip` finds nothing. Loudness is measured
        separately, so every hop has a level whether or not it has a
        pitch.
*   **Why**: Technical Plan steps 3–5. Separate pure functions let each step
    be tested on its own.

##### 12. `Sources/TunerCore/Detector.swift` (Create)

*   **Proposed Changes**: `public struct Detector: Sendable`.
    *   `public init(sampleRate: Double, firstPluckID: Int = 0)`. A detector
        recreated after a sample-rate change is given the previous one's
        last `pluckID`, so IDs never repeat.
    *   `public mutating func process(chunk: [Float]) -> Reading?`.
    *   `public mutating func reset()`.
    *   `public private(set) var pluckID: Int`.

    Internal state:
    *   `ring`, a `RingBuffer` with capacity window + `maxLag` samples.
        Nothing runs until it is full: no hops, no loudness, no onsets, and
        `process` returns `nil`;
    *   `samplesSinceHop`;
    *   `now: Int`, the sample clock;
    *   `pluckID`;
    *   `rmsHistory`, the window levels at each hop in the last
        `onsetLookbackSeconds`, cleared at each onset and refilled only
        after the refractory time (step 6), and `onsetClock: Int?`, the sample time of
        the last onset. `nil` means "long ago", so a note already ringing
        at `init` or `reset()` counts as past `settleSkipSeconds`;
    *   `settleWindow`, the settled frame frequencies with their times;
    *   `lastReading` and `lastReadingClock`, for the hold;
    *   `hasPitched`, false until the first pitched reading.

    `reset()` clears `ring`, `samplesSinceHop`, `rmsHistory`,
    `settleWindow`, `lastReading`, `lastReadingClock` and `hasPitched`, and
    sets `onsetClock` to `nil`. It keeps `pluckID` and `now`.

    `init` converts every constant given in seconds into samples once
    (`onsetRefractory`, `hold`, `settleSkip`, `settleSpan`,
    `onsetLookback` below), rounding to whole samples.

    `process` appends the chunk to `ring` in pieces that end at hop
    boundaries, and analyses after each full hop, so a chunk larger than
    a hop never overwrites a window before it is analysed.

    Logic for each hop, in pseudocode:

    ```text
    rms = rmsDBFS(latest hop)
    frame = analyze(latest window)
    sinceOnset = (onsetClock == nil) ? ∞ : now − onsetClock
    if rmsHistory is not empty
       and rms >= min(rmsHistory) + onsetRiseDB
       and sinceOnset >= onsetRefractory:
        pluckID += 1, settleWindow = [], onsetClock = now, sinceOnset = 0
    rmsHistory.append(rms), keep last onsetLookback
    if frame is nil or rms < silenceDBFS:
        if not hasPitched: return nil                       ("play a string")
        if now − lastReadingClock < hold: return lastReading
        else: return Reading.noSignal(pluckID)
    hasPitched = true
    phase = (sinceOnset < settleSkip) ? .rough : .settled
    if phase == .settled:
        settleWindow.append(frame.hz), keep last settleSpan
        if settleWindow.count < settleMinFrames: phase = .rough
    hz = (phase == .settled) ? median(settleWindow) : frame.hz
    lastReading = Reading(hz, confidence, phase, pluckID, debug)
    lastReadingClock = now
    return lastReading
    ```

    Window and hop sizes are rounded as described in `Constants.swift`.
    When several hops finish in one call, only the reading from the last hop
    is returned.
*   **Why**: Technical Plan steps 1, 2, 6 and 7. Time is counted in samples,
    so tests are exact. Returning `nil` before the first pitched reading
    keeps "play a string" on screen after a launch, a mode change or a
    resume, instead of "no signal".

##### 13. `Sources/TunerCore/Reading.swift` (Create)

*   **Proposed Changes**:
    *   `public struct Reading: Equatable, Sendable`, with:
        *   `hz: Double?`, which is `nil` for no signal;
        *   `confidence`;
        *   `phase: Phase` (`.rough`, `.settled`);
        *   `pluckID: Int`;
        *   `debug: ReadingDebug` (`lag`, `subharmonicK`, `rmsDBFS`).
    *   A static `noSignal(pluckID:)`.
    *   `Phase` and `ReadingDebug` are also `Equatable, Sendable`.
*   **Why**: the only value that crosses from analysis to the UI.

##### 14. `Sources/TunerCore/StringMatch.swift` (Create)

*   **Proposed Changes**: `public func matchString(hz: Double, in tuning:
    [GuitarString] = Tuning.standard, limit: Double = TunerConstants.matchLimitCents)
    -> (string: GuitarString, cents: Double)?`. It returns the nearest
    string by absolute cents, or `nil` if that string is more than `limit`
    away.
*   **Why**: auto-mode identification (G3).

##### 15. `Sources/TunerCore/Classify.swift` (Create)

*   **Proposed Changes**:
    *   `public enum Display: Equatable, Sendable`, with these cases:
        *   `.needle(string, cents, inTune, settled)`;
        *   `.tuneUp(string)`, `.tuneDown(string)`;
        *   `.farBelow(expected)`, `.farAbove(expected)`;
        *   `.notThisString(expected)`;
        *   `.unclear`;
        *   `.settling`, which shows "listening…" (auto mode, before the
            first settled reading);
        *   `.waiting`, which shows "play a string";
        *   `.noSignal`.
    *   `public func classify(hz: Double, target: GuitarString, settled:
        Bool) -> Display`, which applies the zones table from the Technical
        Plan.
*   **Why**: one shared mapping from pitch to display state, for both modes.

##### 16. `Sources/TunerCore/TunerState.swift` (Create)

*   **Proposed Changes**:
    *   `public struct TunerState`, with `mode`, `listening`,
        `inForeground`, `epoch: Int` and `display`.
    *   `public enum Mode`, with `auto(locked: Lock?)` and `manual(index:
        Int)`.
    *   `public struct Lock`, with `string` and `pluckID`.
    *   `public enum Listening`, with `permissionUnknown`, `listening`,
        `paused` and `permissionDenied`.
    *   `public enum Event`, with the event list from the Technical Plan,
        including `reading(Reading, epoch: Int)` and `openSettingsTapped`.
    *   `public enum Effect`, with `startAudio`, `stopAudio`,
        `resetDetector(epoch: Int)`, `requestPermission` and
        `openSettings`.
    *   Every type here declares `Equatable, Sendable`.
    *   `TunerState.initial`, which is `auto(locked: nil)`,
        `permissionUnknown`, in the foreground, epoch 0, and `.waiting`.
*   **Why**: plain values that `reduce` works on and SwiftUI draws.

##### 17. `Sources/TunerCore/Reduce.swift` (Create)

*   **Proposed Changes**: `public func reduce(_ state: TunerState, _ event:
    Event) -> (TunerState, [Effect])`. It implements the rules in [Technical
    Plan → reduce](#reduce), with nothing added:
    *   the locking rule: rough readings show `.settling` and never lock;
        the first settled match locks; release past the match limit, on a
        new `pluckID` and on no signal;
    *   mode and string changes, each setting `.waiting`;
    *   every result that returns `resetDetector` adds one to `epoch`,
        clears the auto-mode lock, and returns `resetDetector(epoch:)` with
        the new value;
    *   a `reading` whose epoch is not the current one changes nothing;
    *   no wrap-around; swiping left on high E returns to auto mode; swipes
        and taps are ignored in auto mode;
    *   the listening table: every event acts only from the states listed
        there, and changes nothing otherwise. Mode events act in every
        listening state.
*   **Why**: all interaction logic in one tested function (G7).

##### 18. (No file)

(Unused number, kept so later item numbers stay stable.)

##### 19. `Sources/TunerCore/Expiry.swift` (Create)

*   **Proposed Changes**: `public func daysRemaining(expirationEpochSeconds:
    Double, nowEpochSeconds: Double) -> Int`. It is rounded up and never
    below 0. `ExpiryLabel` shows "expires today" for 0.
*   **Why**: G8. Times are passed as seconds since 1970 because `Date` is a
    Foundation type.

##### 20. `Sources/TunerTestSupport/WAV.swift` (Create)

*   **Proposed Changes**: imports Foundation.
    *   `public func readWAV(url) throws -> (samples: [Float], sampleRate:
        Double)`. It
        reads RIFF/WAVE with PCM16, float32 and WAVE_FORMAT_EXTENSIBLE, and
        takes channel 0 if there are several. Unknown chunks are skipped.
    *   `public func writeWAV(url, samples, sampleRate, format: .pcm16 |
        .float32)`, writing mono. The default is `.float32`.
*   **Why**: generated tones, UI-test audio and debug captures are WAV
    files, and AVAudioFile doesn't exist on Linux.

##### 21. `Sources/TunerTestSupport/SignalGenerator.swift` (Create)

*   **Proposed Changes**: `public struct Pluck: Codable, Sendable`
    describes a test signal:
    *   `f0`, `sampleRate`, `duration`, `levelDBFS`;
    *   `harmonics: [Double?]`, the level in dB of each harmonic relative to
        the loudest. Index 0 is the fundamental, `nil` leaves a harmonic
        out, and the default has 8 harmonics. Phases come from the seed;
    *   `inharmonicityB`;
    *   `decaySeconds`, the amplitude time constant of an exponential decay;
    *   `attackGlideCents` and `attackGlideSeconds`: the pitch starts
        `attackGlideCents` away and decays exponentially to 0 with that
        time constant;
    *   `pitchRamp: [RampPoint]`, where `RampPoint { t, cents }` is a
        piecewise-linear offset added on top, for peg turns;
    *   `transient: Transient?`, where `Transient { ms, levelDB }` is a
        noise burst at the onset;
    *   `noiseDBFS`;
    *   `background: [BackgroundString]`, where `BackgroundString { f0,
        levelDB }` is a string ringing along quietly;
    *   `seed`.

    No field holds a tuple or an infinity, so every type here is `Codable`.

    `public func render(_ pluck: Pluck) -> [Float]`. A preset
    `Pluck.phoneLike(f0:)` gives:
    *   a fundamental 15 dB below harmonics 2 and 3, and harmonics 4–8 at
        −20 dB;
    *   B = 5e-5, 2 s decay, a 5 ms transient, and +5 cents of glide with
        a 0.1 s time constant;
    *   48 kHz, 2.5 s, −20 dBFS, noise at −70 dBFS.

    `Pluck.clean(f0:)` is the same with `inharmonicityB = 0` and no glide,
    for accuracy checks.

    `public func sine(f0, sampleRate, duration) -> [Float]`.

    `public func pegNoise(duration, levelDB, seed) -> [Float]`: band-limited
    clicks with no pitch, for the onset tests.

    Every declaration in `TunerTestSupport` that another module uses is
    `public`: `tuner-synth`, `tuner-trace`, the test targets and the Xcode
    test target are separate modules.

    Harmonic levels for the goal-G4 cases (dB, fundamental first; `nil` =
    absent; h5–h8 are −20, except in the last row, where they are −30):

    | Case | h1 | h2 | h3 | h4 |
    |---|---|---|---|---|
    | fundamental −20 dB | −20 | 0 | −3 | −6 |
    | fundamental missing | `nil` | 0 | −3 | −6 |
    | 2nd strongest | −10 | 0 | −10 | −15 |
    | 3rd strongest | −10 | −10 | 0 | −15 |
    | 4th strongest | −10 | −15 | −10 | 0 |
    | 4th 30 dB above the rest | −30 | −30 | −30 | 0 |
*   **Why**: the synthetic signals behind suites G3, G4, G5, the lock suite
    and the scenarios.

##### 22. `Sources/TunerTestSupport/SeededRandom.swift` (Create)

*   **Proposed Changes**: `public struct SplitMix64: RandomNumberGenerator`,
    with a `seed` property.
*   **Why**: random chunk sizes and noise that repeat exactly. A failing
    test prints its seed.

##### 23. `Sources/TunerTestSupport/Scenarios.swift` (Create)

*   **Proposed Changes**: `public struct Scenario: Codable, Sendable`,
    with:
    *   `name`;
    *   `steps`: a list of `Pluck`s, pauses, and UI events (`toggleManual`,
        `swipeNext`, `tap(i)`). Every scenario starts in auto mode; manual
        scenarios begin with explicit `toggleManual` and `tap` steps;
    *   `expected: [ExpectedDisplay]`, a `Codable` enum with one case per
        `Display` case, carrying the string and a cents range where the
        case has them.

    Matching rule: the expected states must appear **in order as a
    subsequence** of the displayed states. Other states may appear between
    them. `public func matches(_ shown: [Display]) -> Bool` implements it,
    and every test that runs a scenario uses it.

    Every run of a scenario goes through `PipelineRunner` (entry 75), which
    starts with `appLaunched` and `permissionGranted`.

    `public static let all: [Scenario]` defines at least these:
    1.  auto: low E in tune;
    2.  auto: low E 30 cents flat, then gliding into tune;
    3.  auto: low E, then A 20 cents sharp (the lock moves);
    4.  auto: G 400 cents flat reads "D, tune down" (the CUJ 3 trap);
    5.  auto: a pitch in an unclear band;
    6.  manual: toggle, tap G, slack G rising from "far below" to "tune
        up" to the needle;
    7.  manual: high E plucked while low E is expected gives "not this
        string"; A plucked while low E is expected gives "far above";
    8.  manual: swipe to high E, then swipe left returns to auto;
    9.  silence gives "play a string";
    10. auto: an attack gliding up from below the right string's range
        shows "listening…", then locks the right string once settled.

    `public func render(_ scenario: Scenario, sampleRate:) ->
    RenderedScenario`, where `public struct RenderedScenario { audio:
    [Float], events: [TimedEvent] }` and `public struct TimedEvent {
    sampleOffset: Int, event: Event }`.
*   **Why**: one definition of each end-to-end case. Linux
    (`ScenarioTests`) and the Mac integration tests render it in memory; the
    UI tests use WAVs rendered from it.

##### 24. `Sources/tuner-synth/main.swift` (Create)

*   **Proposed Changes**: in milestone 1, a stub that prints its usage and
    exits with status 1, so the package builds. In milestone 2, a
    command-line tool, using `CommandLine.arguments` with no
    argument-parsing dependency.
    *   `tuner-synth tones <outdir>` writes 12 WAVs: a sine and a
        `Pluck.phoneLike` tone for each of the six exact targets, 4 s each,
        at 48 kHz.
    *   `tuner-synth pluck --f0 <hz> [--fund-db <db>] [--out <file>]` writes a
        single custom signal, to `./pluck.wav` by default.
    *   `tuner-synth ui-audio <outdir>` writes the float32 mono 48 kHz
        clips below. Each UI clip starts with 1 s of silence, and each
        expected state is held for at least 2 s so a UI test can't miss it.
        `stream-test` has no leading silence. The total must stay under
        10 MB (raised from 3 MB in milestone 2, when the clips came to
        about 5.9 MB); `make-test-audio.sh` fails if it is larger.
        `scripts/make-test-audio.sh` runs it into
        `App/FreeAsInGuitarTestAudio/`, and the output is committed.

        | File (`.wav`) | Content | Used by |
        |---|---|---|
        | `silence-2s` | 2 s of silence | CUJ 1, CUJ 4, CUJ 5 (first clip) |
        | `cuj2-low-e-then-a` | low E in tune, then A 20 cents sharp | CUJ 2 |
        | `cuj3-slack-g-auto` | G 400 cents flat, steady ("D, tune down") | CUJ 3, first clip |
        | `cuj3-slack-g-manual` | G rising from 400 cents flat to in tune over 8 s | CUJ 3, second clip |
        | `cuj5-high-e` | high E in tune | CUJ 5, second clip |
        | `stream-test` | A2 `phoneLike`, 2 s | `PipelineTests` stream test |
*   **Why**: G2's playback tones, made on the VM and played with `afplay` on
    the Mac. The audio for the Mac UI tests and the stream test. Also used
    to debug detector behaviour.

##### 25. `Sources/tuner-trace/main.swift` (Create)

*   **Proposed Changes**: a stub in milestone 1, like entry 24. In
    milestone 2:
    *   `tuner-trace <file.wav> [--chunk N]`, with N = 1024 by default. It
        runs the file through `PipelineRunner` (entry 75) in auto mode and
        prints one tab-separated line per reading: time, Hz, cents to the
        nearest string (with no limit), that string, confidence, phase,
        pluckID, lag, subharmonic multiple k, and RMS. At the end it prints
        the final `Display`.
    *   `tuner-trace --bench` (added in milestone 2) times the detector
        on 10 s of a `phoneLike` low E, 5 runs, and prints the median and
        the fastest. Until the end of milestone 3 it timed both difference
        methods.
    *   `tuner-trace --level <Hz> <file.wav>`. It measures the level of each
        of the first three harmonics of `<Hz>` with a single-frequency
        (Goertzel) filter over the whole file. The noise floor is the median
        level of the frequencies from `<Hz>` + 15 Hz to `<Hz>` + 105 Hz in
        10 Hz steps, skipping any within ±5 Hz of a harmonic. It prints each
        level, the floor, and the differences in dB. The G2 playback check
        passes if any of the three is at least 20 dB above the floor.
*   **Why**: replays debug captures from the phone on Linux. The fields match
    the debug overlay.

#### Tests (`Tests/TunerCoreTests/`)

All tests use swift-testing (`@Test`, `#expect`) and `@testable import
TunerCore`. Thresholds and targets come from `TunerConstants` and
`Tuning.standard`. Physical facts, such as interval sizes in cents, may be
literals. Tests in the full tier carry the `.slow` or `.performance` tag and
the `.fullTier` trait (see `Tags.swift`). Every test that runs audio
through `Detector` and `reduce` does so with `PipelineRunner` (entry 75),
which starts with `appLaunched` and `permissionGranted` and applies the
detector resets.

##### 26. `Tests/TunerCoreTests/MathTests.swift` (Create)

*   **Proposed Changes**:
    *   `cents` of an octave is exactly 1200 (within 1e-9).
    *   `frequency(from: r, offsetCents: cents(x, relativeTo: r))` gives
        back x.
    *   Known value: `cents(E4, relativeTo: A4)` is −500 within 1e-9.
*   **Why**: every reading depends on these.

##### 27. `Tests/TunerCoreTests/TuningTests.swift` (Create)

*   **Proposed Changes**: the six frequencies match the table in Goals to
    within 0.0001 Hz. Adjacent gaps are 500, 500, 500, 400 and 500 cents.
*   **Why**: guards the targets and the gap assumptions behind
    `matchLimitCents`.

##### 28. `Tests/TunerCoreTests/ConstantsTests.swift` (Create)

*   **Proposed Changes**:
    *   `matchLimitCents < 200`.
    *   `needleZoneCents < matchLimitCents < manualFarLimitCents`.
    *   `manualFarLimitCents < 1200 − 180`, so a string read at its octave
        never gets a "far" hint.
    *   `inTuneCents < needleZoneCents`.
    *   400 − 180 > `matchLimitCents`, so a wrong string within the G3
        range is never "tune up" or "tune down" in manual mode (G5).
    *   `minHz` sits more than `matchLimitCents` below E2.
    *   `maxHz` sits more than `matchLimitCents` above E4.
    *   `octaveCheckMargin < yinThreshold / 2`, so the subharmonic check
        can still fire on a dip that only just passed the threshold.
    *   `settleMinFrames >= 3`.
*   **Why**: the relationships the design depends on stay true after
    retuning.

##### 29. `Tests/TunerCoreTests/YINTests.swift` (Create)

*   **Proposed Changes**:
    *   `difference` matches the direct sum: on a short window whose length
        isn't a power of two (within 1e-4), and at the detector's full size
        on a noisy pluck (within 1e-6 of the largest value).
    *   `FFT`: an impulse has a flat spectrum, one bin matches the
        definition, and forward then inverse returns the input.
    *   `cumulativeMeanNormalized` is 1 at lag 0 and matches a hand-computed
        example.
    *   `firstDip` returns the local minimum of the first dip below the
        threshold, not the first lag below it.
    *   Clean sines at each target: `analyze` is within 0.1 cents.
    *   On a clean E4 sine at 48 kHz, the error after parabolic
        interpolation is below 0.1 cents and below the whole-lag error.
    *   `firstDip` returns nil on white noise.
    *   `subharmonicCheck` keeps the lag (k = 1) for a clean E4 sine, a
        clean B3 sine, and a full-harmonic E2 read at its own lag.
    *   Started from the lag of a strong harmonic, it finds the true period:
        k = 2 for an E2 with its fundamental 20 dB down and the 3rd harmonic
        kept; k = 3 for an E2 and an A2 whose 3rd harmonic is strongest;
        k = 4 for an E2 whose 4th harmonic is strongest.
    *   D3, G3, B3 and E4 with the 2nd harmonic strongest, started from the
        harmonic's lag, end at k = 2 (their own pitch), never k = 4.
    *   An E2 read at the E4 lag ends at its own period, k = 4 in total.
    *   A dip one sample off the exact multiple is still found.
    *   A clean B3 with E2 ringing at −25 dB keeps k = 1.
    *   A goal-G4 case: an E2 whose 4th harmonic is 30 dB above the rest ends at
        its own period. This fails, and is marked `withKnownIssue`; see the
        known limitation in step 4 of the detector.
*   **Why**: unit coverage for each step, including both directions of the
    subharmonic check. (A signal with only even harmonics does repeat at the
    octave above, so it is not used as a test case.)

##### 30. `Tests/TunerCoreTests/DetectorTests.swift` (Create)

*   **Proposed Changes**:
    *   The same signal gives the same settled reading within 0.1 cents:
        *   at 44.1 and 48 kHz;
        *   with chunk sizes 1, 64, 4800 and seeded random sizes;
        *   at −40 and −6 dBFS.
    *   Onset raises `pluckID` once per pluck. Re-plucking the same string
        while it rings, and plucking a second string while the first rings,
        each raise it once; peg-turning noise without a pluck doesn't; two
        rises within `onsetRefractorySeconds` count once.
    *   `reset()` keeps `pluckID`; `init(firstPluckID:)` continues from it.
    *   `process` returns `nil` until the ring buffer is full.
    *   Silence after `init` or `reset()` returns `nil`, never `noSignal`.
        Silence after a pitched reading returns the held reading, then
        `noSignal`.
    *   A note already ringing when `reset()` is called reads `.settled`
        once `settleMinFrames` frames are in the settle window.
    *   `.rough` before `settleSkipSeconds`, `.settled` after; the first
        settled reading needs `settleMinFrames` frames; the settled median
        slides once `settleSpanSeconds` of frames are collected.
    *   The hold lasts exactly `holdSeconds` of samples, then `noSignal`.
    *   A `phoneLike` signal re-rendered at f0 × 2^(2/1200) reads
        2.00 ± 0.05 cents higher.
    *   A release build processes 10 s of 48 kHz audio in under 1 s. This
        test is tagged `.performance` and runs in the full tier.
*   **Why**: the tests that need no known true frequency, plus the timing
    check.

##### 31. `Tests/TunerCoreTests/IdentificationTests.swift` (Create)

*   **Proposed Changes**: suite G3, in two parts. For each string, offsets
    from −180 to +180 cents in 10-cent steps, run through `PipelineRunner`
    in auto mode:
    *   **Identification:** `Pluck.phoneLike`, with its attack transient,
        pitch glide and slightly sharp upper harmonics. Once the pluck
        settles, it is locked on the right string until it ends.
    *   **Accuracy:** `Pluck.clean`, with no inharmonicity and no glide.
        Every settled reading from 0.75 s onward is within ±0.5 cents of
        the offset.

    The realistic signal isn't used for accuracy: its sharp harmonics and
    leftover glide make a correct detector read 0.3–0.6 cents sharp.
    Accuracy on real strings is checked on the phone in G2.
*   **Why**: G3. Tagged `.slow`.

##### 32. `Tests/TunerCoreTests/OctaveErrorTests.swift` (Create)

*   **Proposed Changes**: suite G4. For each string, with the fundamental at
    −20 dB, with it missing, and with the 2nd, 3rd or 4th harmonic
    strongest (the six profiles in the table in entry 21), and offsets
    from −180 to +180 cents in 30-cent steps, the audio runs through
    `PipelineRunner` in auto mode. No display is ever `.needle`, `.tuneUp`
    or `.tuneDown` for a string other than the plucked one. Any other state
    (`.waiting`, `.settling`, `.unclear`, `.noSignal`) is allowed. The
    pairs E2→E3, E2→B3, E2→E4 and A2→E4 are named tests. The sixth
    profile (4th harmonic 30 dB above the rest) runs as a named E2 case
    under `withKnownIssue` (the known limitation in step 4 of the
    detector).
*   **Why**: G4, the main risk in auto mode. Tagged `.slow`.

##### 33. `Tests/TunerCoreTests/ManualWrongStringTests.swift` (Create)

*   **Proposed Changes**: suite G5. For all 30 (expected, plucked) pairs with
    expected ≠ plucked, and the plucked string detuned from −180 to +180
    cents in 30-cent steps, a `Pluck.phoneLike` of the plucked string runs
    through `PipelineRunner` in manual mode on the expected string. No
    display is ever `.needle`, `.tuneUp` or `.tuneDown`. The states
    expected are `.farBelow`, `.farAbove` and `.notThisString`; `.waiting`
    and `.noSignal` are also allowed.
*   **Why**: G5. Tagged `.slow`.

##### 34. `Tests/TunerCoreTests/LockTests.swift` (Create)

*   **Proposed Changes**:
    *   A low E pluck with high E and B ringing at −25 dB keeps the E2 lock
        for the whole note.
    *   A new pluck on A moves the lock.
    *   Silence releases it.
    *   A pluck whose attack glides from the wrong string's range settles on
        the right string: no string is locked until the first settled
        reading, and the lock then stays.
    *   A missed onset (a second string started with no loudness rise)
        releases the lock once the reading leaves the match limit.
    *   A lock stays put while the pitch glides 40 cents, as a peg is
        turned.
*   **Why**: Q4 on synthetic signals. Tagged `.slow`. Real playing is checked
    on the phone in milestone 4.

##### 35. `Tests/TunerCoreTests/ClassifyAndMatchTests.swift` (Create)

*   **Proposed Changes**: table-driven tests.
    *   The boundaries at ±`needleZoneCents`, ±`matchLimitCents`,
        ±`manualFarLimitCents` and ±`inTuneCents`.
    *   A rough reading inside ±`inTuneCents` has no in-tune mark.
    *   The unclear bands, written in terms of `matchLimitCents`: from
        `matchLimitCents` to 500 − `matchLimitCents` above each lower
        string of a 500-cent gap, from `matchLimitCents` to 400 −
        `matchLimitCents` above G3, and below or above the range.
    *   The examples from CUJ 3: G −400 reads "D, tune down" and G +300
        reads "B, tune up".
*   **Why**: pins the figures in the Technical Plan.

##### 36. `Tests/TunerCoreTests/ReduceTests.swift` (Create)

*   **Proposed Changes**: table-driven tests over (state, event) → (state,
    effects). They cover:
    *   launch: `appLaunched` always returns `requestPermission`, then
        granted and denied answers;
    *   waiting: after `permissionGranted`, the display stays `.waiting`
        until the first reading (the detector sends none during silence);
    *   epochs: every result with `resetDetector` raises `epoch` by one and
        carries it; a reading with an older epoch changes nothing, in both
        modes;
    *   `openSettingsTapped` returns `openSettings` only in
        `.permissionDenied`;
    *   locking: rough readings show `.settling` and never lock; the first
        settled match locks; no match shows `.unclear` and the next settled
        reading is matched; release past the match limit, on a new
        `pluckID` and on no signal;
    *   toggling between modes, each returning `resetDetector` and showing
        `.waiting`;
    *   swipes at both ends;
    *   `tap(i)` on the current string, or with `i` out of range, changes
        nothing and returns no effect;
    *   swiping left on high E returns to auto mode;
    *   taps;
    *   swipes ignored in auto mode;
    *   every row of the listening table, each in the states where it acts
        and in every state where it must change nothing. Named cases:
        *   permission denied, then Settings opened (`backgrounded`), then
            `foregrounded` without granting: stays `.permissionDenied`, no
            `startAudio`;
        *   the same, after granting in Settings: `.listening` and
            `startAudio`;
        *   `interruptionEnded(shouldResume: true)` while in the background:
            no `startAudio`;
        *   `engineConfigurationChanged` while paused: nothing;
        *   `audioStartFailed` leaves the app paused, and `resumeTapped`
            resumes it.
*   **Why**: every CUJ step that changes `TunerState` is a row in this
    table. Expiry is covered by `ExpiryTests`, and the audio session by the
    device checklist.

##### 37. `Tests/TunerCoreTests/ExpiryTests.swift` (Create)

*   **Proposed Changes**:
    *   `daysRemaining` at 0, 0.5, 1, 6.1 and 6.9 days, and in the past
        (rounded up: 0, 1, 1, 7, 7, 0).
*   **Why**: G8's countdown, tested on Linux.

##### 38. `Tests/TunerCoreTests/ScenarioTests.swift` (Create)

*   **Proposed Changes**: for each `Scenario.all`, render the scenario at
    48 kHz and run it through `PipelineRunner` in 1024-sample chunks, with
    its scripted UI events. Check with `Scenario.matches` that the
    displayed states contain `expected` as a subsequence. Tagged `.slow`.
*   **Why**: the Linux half of the end-to-end tests. If a scenario fails
    here, the Mac tests would fail too.

##### 39. `Tests/TunerCoreTests/Tags.swift` (Create)

*   **Proposed Changes**:
    *   declares the swift-testing tags `.slow` and `.performance`, for
        Xcode's test navigator;
    *   `import Foundation`, and
        `extension Trait where Self == ConditionTrait { static var
        fullTier: Self { .enabled(if:
        ProcessInfo.processInfo.environment["TUNER_FULL"] == "1") } }`, so
        `@Test(.fullTier)` and `@Suite(.fullTier)` both work. Every slow or
        performance test or suite carries it.
*   **Why**: Swift 6.4.2 can't skip tests by tag from the command line.
    `scripts/test.sh --full` sets `TUNER_FULL=1`; without it, the
    full-tier tests are skipped. The decision is recorded as Alternative
    31. A slow test that forgets the trait runs in the fast tier, which
    makes the fast tier slower but never skips a test.

#### Scripts

Every script is a bash script marked executable (`chmod +x`), committed
with that mode. The script entries are 40, 62–68 and 76. Every script that
calls `swift` first sources `scripts/swift-env.sh` (entry 76) and calls
`"$SWIFT"`.

##### 40. `scripts/test.sh` (Create)

*   **Proposed Changes**: `test.sh [--full]`.
    *   Sources `swift-env.sh`.
    *   By default, `swift build` and `swift test` in debug. `TUNER_FULL` is
        unset, so the `.fullTier` tests are skipped (the fast tier).
    *   With `--full`, `TUNER_FULL=1 swift test -c release --skip
        Performance`, running every other test; then the performance test
        alone in release (`--filter Performance`, so nothing else competes
        for the CPU, changed in milestone 2); then the performance test
        alone in debug (`TUNER_FULL=1 swift test --filter Performance`). It must
        pass there too, which shows the `-O` flag on `TunerCore` works.
    *   Exits non-zero on any failure.
*   **Why**: the same test command on both machines (G7).

##### 62. `scripts/check-core-imports.sh` (Create)

*   **Proposed Changes**: fails if any file in `Sources/TunerCore` has an
    `import`, except `import Darwin` and `import Glibc` in `Math.swift`.
*   **Why**: keeps the core free of Foundation and Apple frameworks, so it
    builds the same on Linux.

##### 63. `scripts/hooks/pre-commit` (Create)

*   **Proposed Changes**: runs `check-core-imports.sh`, `"$SWIFT" format
    lint --strict --recursive Sources Tests` with the toolchain's
    swift-format and its default configuration (no `.swift-format` file),
    and `test.sh` (the fast tier). It never runs the full tier. Before
    committing, the agent runs `"$SWIFT" format format -i -r Sources Tests`
    so the lint passes.
*   **Why**: the commit-time check from G7. Target: under one minute on the
    VM.

##### 64. `scripts/hooks/pre-push` (Create)

*   **Proposed Changes**: reads the lines git passes on stdin, `<local ref>
    <local sha> <remote ref> <remote sha>`. For each line it lists the
    changed files with `git diff --name-only <remote sha>..<local sha>`,
    or `origin/main...<local sha>` when the remote sha is all zeros (a new
    branch). Lines for deleted refs are skipped. It runs `test.sh --full`
    once if any changed file is under `Sources/TunerCore/`,
    `Sources/TunerTestSupport/` or `Tests/`, or is `Package.swift`.
    Otherwise it does nothing.
*   **Why**: detector changes are checked by the slow suites before they
    reach the Mac, without slowing every commit.

##### 65. `scripts/install-hooks.sh` (Create)

*   **Proposed Changes**: runs `git config core.hooksPath scripts/hooks`.
    Run once on each machine. Git then runs the hooks straight from the
    repository, so edits to them take effect at once. Any hook in
    `.git/hooks` stops running.
*   **Why**: git doesn't install hooks from the repository by itself.

##### 66. `scripts/make-test-audio.sh` (Create)

*   **Proposed Changes**: runs `"$SWIFT" run -c release tuner-synth
    ui-audio App/FreeAsInGuitarTestAudio/`, then fails if the folder is
    10 MB or more. The agent runs it on Linux whenever a clip in entry 24's
    table changes, and commits the output.
*   **Why**: the UI tests and the stream test need WAV files in the app
    bundle.

##### 67. `scripts/tag-device-build.sh` (Create)

*   **Proposed Changes**:
    *   Writes today's tag name (`device-YYYYMMDD`) into
        `App/FreeAsInGuitar/BuildInfo.swift`. If that tag exists, it adds
        `-2`, `-3` and so on.
    *   Commits the file, creates a lightweight git tag, and pushes both
        with `git push origin HEAD refs/tags/<tag>`.
    *   The author runs it on the Mac before each install.
*   **Why**: every reading on the phone can be traced to a commit.

##### 68. `scripts/mac-check.sh` (Create)

*   **Proposed Changes**: `mac-check.sh [--ui] [--clean]`, for the Mac only:
    1.  Runs `scripts/check-core-imports.sh` and `scripts/test.sh` (the
        fast tier, through the Darwin math path).
    2.  Runs `xcodebuild build -project App/FreeAsInGuitar.xcodeproj
        -scheme FreeAsInGuitar -destination 'generic/platform=iOS'
        CODE_SIGNING_ALLOWED=NO -quiet`. This only compiles. Signing is
        turned off so it doesn't depend on the free account's certificate.
    3.  Picks a Simulator from `xcrun simctl list -j devices available`,
        parsed with `/usr/bin/jq`: an iPhone on the highest iOS runtime.
        Runtime keys can carry a device suffix (`…iOS-27-2-iPhone19-4`);
        at the same version the plain runtime is preferred. If no iPhone
        Simulator is found, it stops and says to check Xcode → Settings →
        Components; if the list can't be read, it prints the `jq` error. It runs `xcodebuild test`
        with `-destination id=<udid>` and
        `-only-testing:FreeAsInGuitarTests` (the integration tests). With
        `--ui`, it also runs `-only-testing:FreeAsInGuitarUITests`.
    4.  Writes `debug-captures/mac-check.log`. The log starts with a header giving the
        date, the git commit, `xcodebuild -version`, `swift --version` and
        the Simulator used. Then come the test summary and the errors and
        warnings (filtered with `grep -E "error:|warning:|failed"`), and
        the last 500 lines of the full output. The full output stays in a
        temporary file and is not committed. The repository is public, so
        the log is redacted before it is written: paths inside the
        repository become relative (`./App/...`), keeping file and line
        numbers in errors, and any line that still contains a home or temp
        folder path, the macOS username, a signing identity, a team ID or
        an email address is removed. The log ends with the number of lines
        removed.
    5.  Exits non-zero if any step failed.
    6.  Prints a reminder to copy the log to the VM.
    7.  With `--clean`, steps 2 and 3 pass `-derivedDataPath` with a new
        temporary folder, removed on exit, and the log header says
        `clean build: yes`. Xcode's own build folder is untouched. Added in
        milestone 3: after a `TunerCore` initialiser lost a parameter, the
        iOS compile passed but the Simulator test build linked an old
        `AnalysisActor.o` that still called the removed initialiser
        ("Undefined symbols"). Xcode's incremental build hadn't recompiled
        the app file after the local package changed. When the link fails
        on a missing symbol without `--clean`, the script suggests
        `--clean` and Product → Clean Build Folder (⇧⌘K) before the next
        run on the phone.
*   **Why**: `mac-check.sh` is how Mac compile results get back to the
    agent, which can't compile the iOS layer.

#### iOS app (`App/`)

The author creates the project on the Mac (entry 41). It is not committed
(Alternative 34), so each clone repeats entry 41. After that, the agent writes
Swift files into `App/FreeAsInGuitar/`. That folder is a folder-synchronized
group, so new files need no project-file edits.

The resulting paths are `App/FreeAsInGuitar.xcodeproj`,
`App/FreeAsInGuitar/`, `App/FreeAsInGuitarTests/`,
`App/FreeAsInGuitarUITests/` and `App/FreeAsInGuitarTestAudio/`.

The app and unit test targets use Swift 6 with default main-actor
isolation. These are used off the main actor and are marked `nonisolated`:

*   `AudioMessage`, `AudioSource`, `AudioInput`, `FileAudioSource` and
    `makeAudioSource`;
*   every type nested in a `nonisolated` class, such as
    `FileAudioSource.Pace`;
*   `AnalysisActor.Delivered`;
*   the stub `AudioSource` in `PipelineTests`.

The UI test target uses nonisolated default isolation, with `@MainActor` on
each test method, because `XCTestCase`'s setup methods are nonisolated.

##### 41. `App/FreeAsInGuitar.xcodeproj` (Create, author, on the Mac)

*   **Proposed Changes**: git-ignored (changed in milestone 3, Alternative
    34): the project holds the author's signing team ID and the repository
    is public. Every clone, and every fork, creates it with these steps.
    When the project's settings matter, the author copies
    `project.xcproj` to the VM (`~/from-mac/`) so the agent can check
    them. In Xcode 27.2:
    1.  File → New → Project → iOS App, with:
        *   Product Name `FreeAsInGuitar`;
        *   Interface SwiftUI, Language Swift;
        *   Testing System "Swift Testing with XCTest UI Tests", which
            creates a unit test target `FreeAsInGuitarTests` hosted in the
            app and a UI test target `FreeAsInGuitarUITests`;
        *   Storage "None".

        In Xcode 27.2, File → New → App makes an untitled project without
        these options. Instead, open the welcome window (Window → Welcome
        to Xcode), choose **Choose Template** at the bottom of the list,
        then the **iOS** tab (not Multiplatform) → App.

        Changed in milestone 3: `App/` already holds the agent's Swift
        files when the project is created, so save the new project
        **outside** the repository, with "Create Git repository"
        unchecked. Close Xcode, then move `FreeAsInGuitar.xcodeproj` to
        `App/` and the template's `Assets.xcassets` to
        `App/FreeAsInGuitar/`. Leave the template's Swift files behind
        (the repository has their replacements; see entries 70 and 71).
        Open `App/FreeAsInGuitar.xcodeproj`. `docs/device-checklist.md`
        has the steps.
    2.  Set the deployment target to iOS 17 (choose 17 in the menu; Xcode
        fills in a minor version, 17.6 with Xcode 27.2, and that is fine:
        any iOS 17.x matches `Package.swift`'s `.iOS(.v17)`). Under
        General → Supported Destinations, keep iPhone and the Mac
        destination ("Mac (Designed for iPhone)" or "(Designed for
        iPad)"), and remove any others (Alternative 32).
    3.  Set the bundle identifier to
        `io.github.dradamroe.elephant-goldfish-guitar-tuner.dev` and the
        display name to `FreeAsInGuitar`.
    4.  Choose the author's Personal Team for signing.
    5.  In the app target's Build Settings, set "Privacy - Microphone Usage
        Description" (`INFOPLIST_KEY_NSMicrophoneUsageDescription`) to "The
        tuner listens to your guitar through the microphone. Audio never
        leaves your phone." Use the build setting, not the Info tab, so
        Xcode doesn't create a separate `Info.plist` file.
    6.  Add the local package: File → Add Package Dependencies → Add
        Local… → the repository root.
        *   Link `TunerCore` to the app target.
        *   Link only `TunerTestSupport` to `FreeAsInGuitarTests`; it
            brings `TunerCore` with it. The tests use `@testable import
            FreeAsInGuitar`.
        *   Link nothing to `FreeAsInGuitarUITests`.

        If `mac-check.log` then shows duplicate-class warnings for
        `TunerCore` (one copy in the app, one in the test bundle), change
        the `TunerCore` product in `Package.swift` to `type: .dynamic`, and
        record that here.
    7.  Drag the folder `App/FreeAsInGuitarTestAudio/` into the project
        navigator and add it to the app target. Xcode 27 makes it a
        synchronized folder, and its WAVs land flat in the bundle root.
        The file source finds them with `Bundle.main.url(forResource:
        name, withExtension: "wav")`. In the app target's Release
        configuration, set `EXCLUDED_SOURCE_FILE_NAMES = *.wav`, so Release
        builds should not contain them. Milestone 5 confirms this by
        looking inside a Release `.app`.
    8.  On the app and unit test targets, set Swift Language Version →
        Swift 6 and Default Actor Isolation → MainActor explicitly. On the
        UI test target, set Swift 6 and Default Actor Isolation →
        nonisolated. On all three, set Approachable Concurrency
        (`SWIFT_APPROACHABLE_CONCURRENCY`) → Yes explicitly.
    9.  Product → Scheme → Manage Schemes, and tick "Shared" for
        `FreeAsInGuitar`, so `xcodebuild -scheme` works from a fresh
        checkout.
    10. Delete the generated `ContentView.swift` and the placeholder test
        files (entries 70 and 71). The agent writes their replacements.
*   **Why**: Xcode project files can't be edited safely from Linux. Doing it
    once by hand, with these exact settings, avoids that.

##### 42. `App/FreeAsInGuitar/FreeAsInGuitarApp.swift` (Modify; Xcode generates it)

*   **Proposed Changes**: replace the template's body with the `@main` app.
    *   If the environment has `XCTestConfigurationFilePath` (hosted unit
        tests) or `XCODE_RUNNING_FOR_PREVIEWS == "1"`, show an empty view
        and do nothing else: no audio source, no model, no `appLaunched`.
        Tests and previews build their own state.
    *   Otherwise, build the objects once, held in `@State` on the App:
        1.  `EventForwarder`, a `@MainActor final class` with `weak var
            model: TunerModel?` and `func send(_ e: Event) {
            model?.send(e) }`;
        2.  the `AudioSource`, with `makeAudioSource(arguments:
            CommandLine.arguments, onSystemEvent: { forwarder.send($0) })`;
        3.  the `AnalysisActor` and `TunerModel(source:analysis:)`;
        4.  `forwarder.model = model`, then `model.start()`.

        The forwarder breaks the cycle: the source needs the callback when
        it is created, and the model needs the source.
    *   Show `TunerScreen(model:)` (entry 48).
    *   Watch `scenePhase`: `.active` sends `foregrounded`, `.background`
        sends `backgrounded`, and `.inactive` is ignored. The first
        `.active` at launch is not sent, because `appLaunched` covers it.
    *   Send `.appLaunched` once.
*   **Why**: the composition root. It only wires components and forwards
    events.

##### 43. `App/FreeAsInGuitar/TunerModel.swift` (Create)

*   **Proposed Changes**: `@MainActor @Observable final class TunerModel`.
    *   `init(source: any AudioSource, analysis: AnalysisActor)`. It keeps
        `source` readable, so the debug button can reach a
        `FileAudioSource`.
    *   `start()` launches one `Task` that runs `analysis.run(messages:
        source.messages, deliver:)`. `deliver` calls `receive(_:)`.
    *   `state: TunerState`.
    *   `send(_ event: Event)` is synchronous. It runs `reduce`, stores the
        state and carries out the effects:
        *   `startAudio` and `stopAudio` → the `AudioSource`;
        *   `resetDetector(epoch)` → a `Task { await
            analysis.reset(epoch:) }`;
        *   `requestPermission` → a `Task` that awaits
            `source.requestPermission()` and sends `permissionGranted` or
            `permissionDenied`;
        *   `openSettings` → `UIApplication.shared.open(URL(string:
            UIApplication.openSettingsURLString)!)`.

        Every `Task` an effect starts is kept in `pendingEffects`. `func
        waitForEffects() async` awaits and clears them. Tests call it after
        each `send`, so resets happen at a known point between chunks.
    *   `receive(_ d: Delivered)` sends `.reading(d.reading, epoch:
        d.epoch)`. In debug builds it also keeps `d` for the overlay. It
        keeps `lastHz`, the last pitched reading's frequency, for the
        minimal screen (added in milestone 3).
    *   `captureSnapshot() async` passes `AnalysisActor`'s snapshot on to
        `CaptureExporter` (added in milestone 3).
    *   Sets `UIApplication.shared.isIdleTimerDisabled` to match
        `state.listening == .listening`.
*   **Why**: the only bridge between the UI and the core state. It has no
    branches beyond carrying out effects.

##### 44. `App/FreeAsInGuitar/AudioInput.swift` (Create)

*   **Proposed Changes**: `nonisolated final class AudioInput: AudioSource`,
    with `import os`.
    *   Two locks:
        *   `seq` in its own `OSAllocatedUnfairLock<Int>`, which the tap
            thread increments;
        *   the engine, the stream continuation and the observer tokens in
            an `OSAllocatedUnfairLock(uncheckedState:)`, used with
            `withLockUnchecked`, because `AVAudioEngine` and the tokens
            aren't `Sendable`.

        Either lock is held only to read or swap a value, never across an
        AVFoundation call. This rules out a deadlock between `stop()` and
        a tap callback in flight.
    *   `init(onSystemEvent: @MainActor @Sendable (Event) -> Void)`.
    *   `requestPermission() async -> Bool`, using
        `AVAudioApplication.requestRecordPermission()`.
    *   `start()`, in this order:
        1.  set the session category and mode (`.record`, `.measurement`,
            no options);
        2.  activate the session;
        3.  `setPreferredInput` with the built-in mic port from
            `availableInputs` (Apple requires an active session for this);
        4.  create a new `AVAudioEngine`, replacing any previous one;
        5.  read `inputNode.outputFormat(forBus: 0)`;
        6.  guard that its sample rate and channel count are above 0;
        7.  install the tap with `bufferSize: TunerConstants.tapBufferSize`
            (a request only) at that format;
        8.  `prepare()`;
        9.  `start()`;
        10. register the configuration-change observer for this engine.

        If any step fails, it tears down whatever had started (tap, engine,
        session) and sends `audioStartFailed` with `Task { @MainActor in
        onSystemEvent(.audioStartFailed) }`. The event arrives after the
        current `send` has finished, so it never re-enters `send`.
    *   `stop()`: removes the tap, stops the engine, deactivates the session.
    *   `messages: AsyncStream<AudioMessage>`, created with
        `.bufferingNewest(TunerConstants.analysisQueueDepth)`.
    *   The tap closure is built in a `nonisolated static func makeTap`. It
        copies `floatChannelData[0]` for `frameLength` into `[Float]` and
        yields `.chunk(seq, samples, sampleRate, hostTime)`, with `seq`
        increasing by one per chunk and never restarting, even across
        `stop()` and `start()`. Dropped chunks are detected by
        `AnalysisActor` from gaps in `seq`; there is no drop counter here.
    *   It observes:
        *   `AVAudioSession.interruptionNotification`, building
            `interruptionBegan` or `interruptionEnded(shouldResume:)`
            directly;
        *   `AVAudioEngineConfigurationChange`, sending
            `engineConfigurationChanged`. This observer is registered with
            `object: engine` after `engine.start()`, and replaced for each
            new engine;
        *   `AVAudioSession.mediaServicesWereResetNotification`, sending
            `mediaServicesReset`.

        All observers deliver on the main queue and call
        `MainActor.assumeIsolated { onSystemEvent(e) }`. Route changes are not
        observed: a new sample rate arrives with the chunks, and the overlay
        reads `currentRoute` when it redraws.
*   **Why**: the only file that talks to AVFoundation's session and engine.

##### 45. `App/FreeAsInGuitar/AudioSource.swift` (Create)

*   **Proposed Changes**: every declaration here is `nonisolated`.
    *   `enum AudioMessage: Sendable`, with one case `.chunk(seq: Int,
        samples: [Float], sampleRate: Double, hostTime: UInt64)`. `hostTime`
        is used only for the overlay's chunk interval.
    *   `protocol AudioSource: Sendable`, with `messages:
        AsyncStream<AudioMessage>`, `start()`, `stop()` and
        `requestPermission() async -> Bool`. The system-event callback is
        passed to each source's initialiser, not set afterwards.
    *   `AudioInput` and `FileAudioSource` conform to it.
    *   `func makeAudioSource(arguments: [String], onSystemEvent:
        @MainActor @Sendable (Event) -> Void) -> any AudioSource` returns a
        `FileAudioSource` only under `#if DEBUG` when
        `-audioSource file:<name1>,<name2>,…` is present: real-time pace,
        `stepThroughFiles: true`, with each name looked up as
        `Bundle.main.url(forResource: name, withExtension: "wav")`.
        Otherwise it returns `AudioInput`.
*   **Why**: the interface that lets the Mac tests replace the microphone
    with files, without touching anything downstream.

##### 46. `App/FreeAsInGuitar/FileAudioSource.swift` (Create, `#if DEBUG`)

*   **Proposed Changes**: `nonisolated final class FileAudioSource:
    AudioSource`, with its state behind an `OSAllocatedUnfairLock`.
    *   `enum Pace: Sendable { case realTime, asFastAsPossible }`.
    *   `init(urls: [URL], pace: Pace, stepThroughFiles: Bool,
        onSystemEvent:)`.
    *   `messages` buffers `.bufferingNewest(analysisQueueDepth)` at
        real-time pace, like the microphone, and `.unbounded` at
        `.asFastAsPossible`, so a slow consumer loses nothing.
    *   `start()` launches a task that reads each file with `AVAudioFile`
        (in a loop until the end of the file: in the Simulator, one read of
        the whole length came back 768 frames short), converts it to mono
        float32, and yields 1024-sample `.chunk`
        messages in order, numbered by `seq`, with `hostTime =
        mach_absolute_time()` at the moment each chunk is yielded. At
        real-time pace it sleeps for each chunk's duration. After `stop()`,
        `start()` continues from the current file.
    *   With `stepThroughFiles` (UI-test mode), it plays the first file and
        then waits. `playNextFile()` starts the next one. The debug-only
        `debugNextAudio` button calls it.
    *   `skipSequenceNumber(after n: Int)`, for tests: the chunk after the
        one numbered `n` is numbered `n + 2`, as if one chunk had been
        dropped.
    *   `requestPermission()` returns `true`.
    *   `stop()` cancels the task.
    *   `finished: AsyncStream<Void>` signals the end, for tests. After the
        last file, `messages` ends too, so a consumer's `for await` always
        finishes (changed in milestone 3: before, a test that expected more
        chunks than arrived waited forever).
*   **Why**: drives the stream test and the UI tests through the real
    pipeline.

##### 47. `App/FreeAsInGuitar/AnalysisActor.swift` (Create)

*   **Proposed Changes**: `actor AnalysisActor`.
    *   It holds a `Detector`, a capture `RingBuffer` of
        `TunerConstants.captureSeconds`, the current sample rate, the
        current `epoch`, the last `seq`, the last `hostTime` and the
        `deliver` closure.
    *   `struct Delivered: Sendable { reading, epoch, droppedChunks,
        sampleRate, chunkIntervalMs }`. `chunkIntervalMs` is the difference
        between the last two `hostTime`s, converted with
        `AVAudioTime.seconds(forHostTime:)`.
    *   `consume(_ message: AudioMessage) async` is the body of the loop:
        *   It recreates the `Detector` when the sample rate of a chunk
            changes, passing the last `pluckID` as `firstPluckID`. The
            capture buffer is recreated at the new rate too, so a capture
            never mixes two rates.
        *   When a chunk's `seq` is not the previous one plus one, it resets
            the detector and adds the gap to `droppedChunks`. The first chunk,
            and the first chunk after each `reset(epoch:)`, only set the
            baseline.
        *   It appends samples to the capture buffer and processes them.
        *   Every `Reading` that comes back is delivered as a `Delivered`
            tagged with the current epoch, with `await deliver(d)` inline,
            so `consume` returns only after the reading has reached
            `TunerModel`. There is no throttling: at most one reading comes
            back per chunk.
    *   `run(messages:, deliver: @MainActor @Sendable (Delivered) -> Void)`
        stores `deliver` and calls `consume` for each message in a single
        `for await` loop. Tests call `setDeliver(_:)` and then `consume`
        directly.
    *   `reset(epoch: Int)`: if `epoch` is greater than the stored epoch,
        it resets the detector, clears the `seq` baseline and stores the
        epoch. Otherwise it does nothing. Resets start as separate tasks
        and can arrive out of order; without this check, an old epoch
        arriving last would make every later reading stale.
    *   `captureSnapshot() -> ([Float], Double)`.
    *   For tests: `currentEpoch`, `currentPluckID` and
        `currentDroppedChunks` (added in milestone 3).
*   **Why**: a dedicated actor (Alternatives 18 and 19 rejected), with
    `AsyncStream` for in-order processing.

##### 48. `App/FreeAsInGuitar/TunerView.swift` (Create)

*   **Proposed Changes**: two views.
    *   `TunerScreen(model: TunerModel)`, a thin wrapper that passes
        `model.state` and `model.send` on.
    *   `TunerView(state: TunerState, send: @escaping (Event) -> Void)`,
        the screen itself. It never touches the model, so previews can pass
        fixed states and a `send` that does nothing.

    **Milestone 3 (minimal screen):** `TunerView` is a `VStack` of plain
    `Text`: the nearest string's name, Hz to 0.1, cents to 1, the `Display`
    case's name, and the listening state with its "Open Settings" or
    resume tap. It has no `StringRow`, `Readout`, `ExpiryLabel`,
    broken-string button, gestures or previews. Milestone 5 replaces it
    with the full screen below.

    As built in milestone 3: `TunerView` also takes `lastHz: Double?`
    (the last pitched reading's frequency, which `TunerState` doesn't
    hold), and `TunerScreen` adds the `DebugOverlay` and the
    `debugNextAudio` button. Both need the model, and `TunerView` never
    touches it.

    **Milestone 5 (full screen):** layout from top to bottom:
    1.  `StringRow`.
    2.  `Readout`, which takes most of the height.
    3.  A bottom bar with the broken-string button on the left and
        `ExpiryLabel` on the right. The button uses the `BrokenString`
        image, has the accessibility label "Manual mode" and identifier
        `manualButton`, and is drawn filled (with the trait `.isSelected`)
        while manual mode is on.

    Behaviour:
    *   In manual mode only, a `DragGesture(minimumDistance: 40)` on the
        readout area sends `swipeNext` if the horizontal translation is below
        −80 pt, or `swipePrevious` if it is above +80 pt.
    *   While paused, a tap on the readout sends `resumeTapped`.
    *   In debug builds, `DebugOverlay` sits on top. A 1×1 pt button with
        `.opacity(0.01)` and `.accessibilityIdentifier("debugNextAudio")`
        calls `(model.source as? FileAudioSource)?.playNextFile()`, under
        `#if DEBUG`. Fully hidden views (`.hidden()`, `.opacity(0)`) drop
        out of the accessibility tree, and UI tests couldn't tap it.
    *   `#Preview`s for every `Display` case in both modes. They are built
        from fixed `TunerState` values, with no audio.
*   **Why**: the only screen. Previews cover UI work without running the
    app.

##### 49. `App/FreeAsInGuitar/StringRow.swift` (Create)

*   **Proposed Changes**: six labels in an `HStack`, using
    `GuitarString.label`.
    *   Auto mode: the locked string is highlighted. The labels are not
        buttons.
    *   Manual mode: the current index is highlighted, and each label is a
        button that sends `tap(i)`.
    *   Accessibility labels such as "A string, selected"; identifiers
        `string-0` (low E) to `string-5` (high E).
*   **Why**: CUJs 2–5.

##### 50. `App/FreeAsInGuitar/Readout.swift` (Create)

*   **Proposed Changes**: one view per `Display` case, plus the listening
    states.
    *   The needle is a horizontal scale from −50 to +50 cents, with a
        marker and a numeric value to 1 cent. It turns green when
        `inTune` (settled readings only), and a rough reading (manual mode
        only) is drawn greyed.
    *   "Tune up ↑" and "Tune down ↓" show the string's name.
    *   "Far below G — tighten" and "Far above G — loosen" (manual mode).
    *   The other display states: "Not this string", "Unclear — use manual
        mode", "Listening…" (`.settling`), "Play a string" (`.waiting`), "No
        signal".
    *   From the listening state: "Paused — tap to resume", and for
        permission denied, "Mic permissions needed" and an "Open Settings"
        button, which sends `openSettingsTapped`.
    *   Every state is given as text as well as colour. The readout has the
        identifier `readout`; the resume area has `resumeButton`.
    *   The readout's accessibility label is the current state as text,
        always matching the screen (table below). Cents are rounded to whole
        numbers: "4 cents flat", "1 cent sharp", and 0 reads "in tune". UI
        tests read the label. No accessibility value is set.
    *   Spoken updates are separate: `AccessibilityNotification.Announcement`
        with the label's text, posted only when the display state changes
        or a settled reading moves by 1 cent or more, and at most once per
        second.

    Text, labels and identifiers:

    | Display state | Visible text | Accessibility label | Identifier |
    |---|---|---|---|
    | `.needle` | string name, cents, needle | "G string, 4 cents flat" / "G string, in tune" | `readout` |
    | `.tuneUp` / `.tuneDown` | "Tune up ↑" / "Tune down ↓" with the string | "D string, tune up" | `readout` |
    | `.farBelow` / `.farAbove` | "Far below G — tighten" / "Far above G — loosen" | same as text | `readout` |
    | `.notThisString` | "Not this string" | same | `readout` |
    | `.unclear` | "Unclear — use manual mode" | same | `readout` |
    | `.settling` | "Listening…" | same | `readout` |
    | `.waiting` | "Play a string" | same | `readout` |
    | `.noSignal` | "No signal" | same | `readout` |
    | paused | "Paused — tap to resume" | same | `resumeButton` |
    | permission denied | "Mic permissions needed" and "Open Settings" | same | `readout` |
*   **Why**: the display states listed in Goals and the Technical Plan.

##### 51. `App/FreeAsInGuitar/ExpiryLabel.swift` (Create)

*   **Proposed Changes**:
    *   Reads `Bundle.main.url(forResource: "embedded", withExtension:
        "mobileprovision")`.
    *   Takes the bytes between `<?xml` and `</plist>` and decodes them with
        `PropertyListSerialization`.
    *   Reads `ExpirationDate` and calls `daysRemaining`.
    *   Shows "Build expires in N days" ("1 day" when N = 1, "Build
        expires today" when N = 0).
    *   Recomputes on `foregrounded`, so an app left open overnight is
        current.
    *   Shows nothing if any step fails.
*   **Why**: G8 and CUJ 7.

##### 52. `App/FreeAsInGuitar/DebugOverlay.swift` (Create, `#if DEBUG`)

*   **Proposed Changes**:
    *   A small monospaced panel showing:
        *   Hz and cents to 0.1;
        *   confidence, phase, pluckID;
        *   mode and lock;
        *   the subharmonic multiple k;
        *   dropped chunks;
        *   sample rate, input port;
        *   the `BuildInfo.tag`;
        *   the measured chunk interval.
    *   A "Capture" button calls `CaptureExporter`.
    *   During milestone 3 a "Method" button switched between the `fft`
        and `direct` difference methods for the speed check. It was
        removed with the direct method (Alternative 36).
*   **Why**: milestone 3 debugging and Q1.

##### 53. `App/FreeAsInGuitar/CaptureExporter.swift` (Create, `#if DEBUG`)

*   **Proposed Changes**:
    1.  Gets the 5 s snapshot from `AnalysisActor`.
    2.  Writes it with `AVAudioFile` as mono float32 WAV into a temporary
        folder. The `AVAudioFile` is released before sharing, which
        flushes it (iOS 17 has no `close()`).
    3.  Writes a JSON note next to it: the mode, the locked or
        expected string, the device model (the `utsname` machine ID), the
        iOS version, the sample rate, the route, and `BuildInfo.tag`.
    4.  Presents a `UIActivityViewController` with both files.
*   **Why**: gets an odd case from the phone to the VM, where `tuner-trace`
    can replay it. The author saves both files into `debug-captures/` on
    the Mac (git-ignored) and copies them to the VM's `~/from-mac/` with
    `gcloud compute scp`.

##### 54. `App/FreeAsInGuitar/BuildInfo.swift` (Create; rewritten by `tag-device-build.sh`)

*   **Proposed Changes**: `enum BuildInfo { static let tag = "untagged" }`.
*   **Why**: the overlay and the capture note record which build made a
    reading, with no Xcode build script.

##### 55. `App/FreeAsInGuitar/Assets.xcassets/BrokenString.imageset/` (Create)

*   **Proposed Changes**: `Contents.json` plus `broken-string.svg`. The SVG
    is a single vertical line with a small gap and two short curled ends,
    marked as a template image so it takes the button's tint. "Preserve
    Vector Data" is enabled.
*   **Why**: SF Symbols has no broken-string symbol.

#### iOS test targets and test audio

##### 56. `App/FreeAsInGuitarTestAudio/` (Create, generated)

*   **Proposed Changes**: the float32 WAVs in the clip table of entry
    24, written by `scripts/make-test-audio.sh`. Milestone 3 needs only
    `stream-test`, but the script writes all six (5.86 MB), so all are
    committed then. They are committed, never
    edited by hand, and excluded from Release builds.
*   **Why**: the UI tests launch the app, which can only read audio from
    its bundle, and the stream test plays a real file. The other
    integration tests render audio in memory instead.

##### 57. `App/FreeAsInGuitarTests/PipelineTests.swift` (Create)

*   **Proposed Changes**: Swift Testing, hosted in the app (which shows an
    empty view under tests), running in the iOS Simulator. For each
    scenario in `Scenario.all`:
    1.  Render it in memory with `TunerTestSupport`. No WAV is read.
    2.  Build an `AnalysisActor` and a `TunerModel`, with a stub
        `AudioSource` (marked `nonisolated`) whose `requestPermission`
        returns `true`. Set the actor's `deliver` to `model.receive`.
    3.  Send `.appLaunched` and `.permissionGranted`, then `await
        model.waitForEffects()`.
    4.  Split the audio into 1024-sample `.chunk` messages and `await
        analysis.consume` each in turn. Before the first chunk that starts
        at or after an event's offset, call `TunerModel.send` with that UI
        event, then `await model.waitForEffects()`.
    5.  Record every distinct `state.display`, and check with
        `Scenario.matches` that `expected` is a subsequence.

    `consume` returns only after its reading reaches the model, and each
    effect is awaited before the next chunk, so the result is exact and
    repeatable.

    Extra tests:
    *   a `FileAudioSource` at `.asFastAsPossible`, playing the bundled
        `stream-test.wav`, with a deliberately slow consumer, delivers
        every chunk in order. It reads until the stream ends and reports
        how many chunks arrived. The suite has a one-minute time limit, so
        a hang becomes a failure;
    *   skipping a sequence number in `FileAudioSource` resets the detector
        and raises `droppedChunks` by one, and `pluckID` keeps increasing;
    *   a reading delivered after `reset(epoch:)` carries the new epoch;
    *   `reset(epoch: 2)` followed by `reset(epoch: 1)` leaves epoch 2, and
        readings still reach the display;
    *   `.backgrounded` and then `.foregrounded` stop and restart the source.
*   **Why**: the integration tests chosen over a package-only Mac test
    (Alternative 23). They cover the actor, the stream, effects and Swift 6
    concurrency in the app target, which the Linux tests don't reach.

##### 58. `App/FreeAsInGuitarUITests/CUJUITests.swift` (Create)

*   **Proposed Changes**: XCUITest. Each test names its WAVs and launches
    the app with `-audioSource file:<name1>,<name2>,…`. The file source
    plays the first file and waits; the test taps `debugNextAudio` to play
    the next. Tests find elements by the identifiers in entry 50 and check
    their labels, never their values. One test per CUJ that can run without
    the microphone:
    *   CUJ 2: the readout's label shows "Low E string, in tune", then an
        "A string, … sharp" label;
    *   CUJ 3: "D string, tune down" for the slack G (first clip), then tap
        `manualButton`, then tap `string-3`, then `debugNextAudio` (second
        clip), then "Far below G" → "Tune up" → needle;
    *   CUJ 4: swipe through manual mode to high E, then swipe left returns
        to auto mode;
    *   CUJ 5: "Not this string" for high E while low E is expected, and
        never a needle or "Tune up"/"Tune down" for a wrong string;
    *   CUJ 1, permission granted: "Play a string" appears. The file source
        always grants permission.

    Timing: each check waits up to 3 s for the expected label
    (`waitForExistence`), instead of fixed sleeps.
*   **Why**: the UI tests chosen over integration tests alone (Alternative
    22). They cover the screen, the gestures and the broken-string button
    before the phone.

#### Documentation

##### 59. `docs/device-checklist.md` (Create)

*   **Proposed Changes**:
    *   **Mac stage (each change):**
        *   `scripts/mac-check.sh` passes (package tests, iOS compile,
            Simulator integration tests), with the log copied to the VM;
        *   from milestone 5 onward, before each tagged install:
            `scripts/mac-check.sh --ui` passes;
        *   on the first run, the log has no duplicate-symbol warnings
            (TunerCore is linked by both the app and the test target);
        *   from milestone 5, every `#Preview` renders;
        *   milestone 3, before the first install (added in milestone 3):
            run on the Mac and in the Simulator to check the flow, following
            Stage 2 step 3 of "Linux → Mac → iPhone workflow"; optional
            after that.
    *   **First install:** Developer Mode on (which reboots), trust the
        developer certificate, wireless debugging on, the free account
        limits. Installing and trusting the build may need Wi-Fi. Check that the phone still runs iOS 27.2.1 and the Mac
        Xcode 27.2 (see "Linux → Mac → iPhone workflow"); if either has
        changed, check that Xcode supports the phone's iOS first.
    *   **Milestone 3, speed check** (run once per difference method
        while both existed, see entry 81): in the Debug build on the
        phone, let one string ring for 30 s. Pass if:
        *   the overlay's dropped chunks stay at 0;
        *   the chunk interval stays within ±10 % of its median;
        *   the Xcode build log shows `-O` on `TunerCore`'s compile line
            (checked with `scripts/check-core-optimised.sh`, added in
            milestone 3: it builds the Debug app into a temporary folder
            and checks that `-O` is the last optimisation flag).

        This confirms `TunerCore` is optimised in Debug. If it fails,
        switch to Alternative 30.
    *   **Each tagged install** (a Debug build, run from Xcode):
        *   deny the mic permission, then allow it;
        *   take a call in the middle of tuning, and decline one;
        *   if the app is left on "Paused — tap to resume", tap resumes it;
        *   connect and disconnect AirPods and wired headphones; the app
            keeps listening on the built-in mic afterwards;
        *   send the app to the background and bring it back;
        *   check that the expiry countdown is shown;
        *   record the overlay's chunk interval in the install notes.
    *   **G2 procedure:**
        *   run `tuner-synth tones` on the VM, then `afplay` each file
            through the Mac's built-in speakers at 100 % system volume,
            about 30 cm from the phone;
        *   before each tone's trials, take a debug capture of it and run
            `tuner-trace --level <target Hz>` on it: at least one of the
            target's first three harmonics must be 20 dB or more above the
            noise floor. A tone that fails is "not tested", and G2 is not
            passed while any tone is untested;
        *   5 trials per tone, recording the last settled reading of each
            trial;
        *   pass: every recorded reading shows the right string, within ±2
            cents.
    *   **G1 log:** a dated line per tuning over 7 days, with the result of
        the 5th-fret unison checks (4th fret on G) and the final low E
        harmonic against open high E.
*   **Why**: the manual Mac and iPhone checks: what the automated tests can't
    reach (microphone, session, real playing), and the acceptance procedure.

##### 60. `docs/designs/freeasinguitar.md` (Exists; this document)

*   **Proposed Changes**: none; this is the design itself. It is updated
    if the design changes during implementation.
*   **Why**: listed so that every file the work touches appears here.

##### 61. `concepts_brief.md` (Unchanged)

*   **Why**: kept as the historical input. Where this design reverses it
    (automatic detection), Alternative 1 says so.

#### Further entries

Entries 62–68 are the scripts above, and entry 76 is a script too. These
follow entry 61, so the earlier numbers stay stable. Entries 77–79 were
added during milestone 1, and 80–81 during milestone 2.

##### 69. Xcode-generated project files (Create, by Xcode)

*   **Proposed Changes**: written by Xcode in entry 41. The agent never
    edits them.
    *   Git-ignored (Alternative 34), the whole of
        `App/FreeAsInGuitar.xcodeproj/`:
        *   `project.xcproj`: Xcode 27.2 writes new projects in this JSON
            format instead of `project.pbxproj`. The author copies it to
            the VM when the agent needs to check the settings of entry 41;
        *   `project.xcworkspace/contents.xcworkspacedata`;
        *   `xcshareddata/xcschemes/FreeAsInGuitar.xcscheme` (the shared
            scheme from step 9);
        *   `Package.resolved`, if Xcode writes one.
    *   Committed: `App/FreeAsInGuitar/Assets.xcassets/Contents.json`, with
        the template's `AppIcon.appiconset/` and `AccentColor.colorset/`.
        Nothing in it is personal, and the app icon will live there.
*   **Why**: listed so every file in the repository appears here.

##### 70. `App/FreeAsInGuitar/ContentView.swift` (Delete)

*   **Why**: the template's view, replaced by `TunerView` (entry 48). It is
    deleted in entry 41, step 10.

##### 71. `App/FreeAsInGuitarTests/FreeAsInGuitarTests.swift` and `App/FreeAsInGuitarUITests/FreeAsInGuitarUITests*.swift` (Delete)

*   **Why**: the template's placeholder tests, replaced by entries 57 and
    58.

##### 72. `debug-captures/mac-check.log` (Create, generated)

*   **Proposed Changes**: written by `scripts/mac-check.sh` on the Mac and
    ignored by git (changed in milestone 3: the repository is public).
    After each run the author copies it to the VM with `gcloud compute
    scp` into `~/from-mac/`. Moved from the repository root into
    `debug-captures/` in milestone 3, at the author's request, so
    everything bound for the VM is in one folder.
*   **Why**: the channel that brings Mac compile and test results back to
    the agent.

##### 73. `debug-captures/` (Create)

*   **Proposed Changes**: a committed folder with a `README.md` of one
    line. Each capture is a WAV plus its JSON note, saved here by the
    author on the Mac. Changed in milestone 3: captures are git-ignored
    (Alternative 35) and copied to the VM's `~/from-mac/` with `gcloud
    compute scp`, so the brief's 50 MB cap on committed audio no longer
    applies to them.
    Since milestone 3 the folder also holds `mac-check.log` (entry 72).
*   **Why**: one place on the Mac for everything bound for the VM;
    `tuner-trace` on the VM reads captures from `~/from-mac/`.

##### 74. `Tests/TunerCoreTests/RingBufferTests.swift` (Create)

*   **Proposed Changes**:
    *   `count` grows to the capacity and stays there.
    *   `copyLatest` returns the newest samples, oldest first, before and
        after a wrap-around, and for chunks larger than the capacity.
    *   `removeAll` empties it.
*   **Why**: every public function has a direct test.

##### 75. `Sources/TunerTestSupport/PipelineRunner.swift` (Create)

*   **Proposed Changes**: `public struct PipelineRunner`, the one place
    where Linux code drives `Detector` and `reduce` together.
    *   `public init(sampleRate: Double)`. It creates a `Detector` and
        `TunerState.initial`, then sends `appLaunched` and
        `permissionGranted`, applying their effects.
    *   `public mutating func send(_ event: Event)`: runs `reduce`, then
        applies the effects. `resetDetector(epoch)` calls
        `detector.reset()` and stores the epoch; every other effect does
        nothing.
    *   `public mutating func feed(_ chunk: [Float])`: calls
        `detector.process`, and if a reading comes back, sends
        `.reading(r, epoch: currentEpoch)`.
    *   `public mutating func run(audio: [Float], events: [TimedEvent],
        chunk: Int = 1024) -> [Display]`: splits the audio into chunks.
        Each event is sent before the first chunk that starts at or after
        its offset. Returns every change of `display`, in order.
    *   `public var state: TunerState` and `public var lastReading:
        Reading?`, for `tuner-trace`.
*   **Why**: `tuner-trace`, `ScenarioTests` and the goal suites G3, G4, G5
    and lock would otherwise each re-implement this loop. Without applying
    `resetDetector`, every reading after `permissionGranted` would carry a
    stale epoch and be ignored.

##### 76. `scripts/swift-env.sh` (Create)

*   **Proposed Changes**: sourced by `test.sh`, the hooks and
    `make-test-audio.sh`. It exports `SWIFT`:
    `~/.local/share/swift-6.4.2/usr/bin/swift` on Linux if it exists,
    otherwise `swift` on `PATH`.
*   **Why**: one toolchain rule for every script, so a hook doesn't fail on
    the VM because the toolchain isn't on `PATH`.

##### 77. `Tests/TunerCoreTests/ReadingTests.swift` (Create)

*   **Proposed Changes**: `Reading.noSignal` has no pitch and keeps the
    `pluckID`.
*   **Why**: added in milestone 1. Every public function has a direct test.

##### 78. `Tests/TunerCoreTests/WAVTests.swift` (Create)

*   **Proposed Changes**: float32 round trip is exact; PCM16 round trip is
    within one step; unknown chunks are skipped and channel 0 is taken from
    a stereo file; a non-WAV file is rejected.
*   **Why**: added in milestone 1. Captures and test audio depend on
    `WAV.swift`, so it is tested directly.

##### 79. `Tests/TunerCoreTests/SeededRandomTests.swift` (Create)

*   **Proposed Changes**: the same seed gives the same sequence; different
    seeds differ.
*   **Why**: added in milestone 1. Failing tests are reproduced from their
    seed, which only works if this holds.

##### 80. `Tests/TunerCoreTests/GoalSupport.swift` (Create)

*   **Proposed Changes**: helpers shared by the goal suites G3, G4, G5
    and the lock suite: `Goal.run` (audio through `PipelineRunner`,
    returning each display change with its time), `Goal.audio` (0.25 s of
    silence, then the pluck), `Goal.detuned`, `Goal.string(of:)` (the
    string a display names, if any), and the offset lists `offsets10` and
    `offsets30`.
*   **Why**: added in milestone 2, so the four suites build their signals
    and read the displays the same way.

##### 81. `Sources/TunerCore/FFT.swift` (Create)

*   **Proposed Changes**: added in milestone 2.
    *   `struct FFT`: an in-place radix-2 complex FFT in Double, of a fixed
        power-of-two size, with precomputed twiddles and bit reversal.
    *   `struct DifferenceFunction`: YIN's step 2 as `d[τ] = E₀ + E(τ) −
        2·r(τ)`. `E₀` and `E(τ)` are the energies of `x[0..<W]` and
        `x[τ..<τ+W]`, from prefix sums. `r(τ) = Σ_{j<W} x[j]·x[j+τ]` comes
        from one forward FFT (the window and the whole input packed as the
        real and imaginary parts), `conj(A)·B`, and one inverse FFT. The
        size is the next power of two at or above window + maxLag (4096 at
        48 kHz), so there is no circular wrap-around. Values below
        1e-9 of the input's energy are set to 0. Where the direct sum is
        exactly 0 (a pluck only just entering the input), the FFT leaves
        rounding noise, and step 3 would turn that noise into a false dip;
        the first full-tier run found this as rough wrong-string readings in
        G5. Afterwards every frame of that case chose the same lag as the
        direct sum. It keeps its buffers between calls.
    *   `Math.swift` gains `cosd` and `sind` for the twiddles.

    The FFT's inner loop is the one place in `TunerCore` that uses unsafe
    buffer pointers. Until the end of milestone 3, `DifferenceMethod`
    (`fft` or `direct`) selected between this and the direct sum
    (`directDifference` in `YIN.swift`, with `SIMD8` loops). The author
    then kept only the FFT (Alternative 36): the enum, the `Detector`
    argument, `directDifference` and the overlay's switch were removed.
*   **Why**: the direct sum missed the Linux budget of 10 s of audio in
    under 1 s once the VM's shared CPU was throttled (see Performance).
    The FFT version needs about a tenth of the arithmetic and is more
    precise, since it works in Double.

##### 82. `scripts/play-g2-tones.sh` (Create)

*   **Proposed Changes**: added in milestone 4. Mac only. It writes the
    twelve G2 tones with `tuner-synth tones` into `debug-captures/tones/`
    (git-ignored) if they aren't there yet. Then it plays them with
    `afplay`, one at a time, in string order (sine, then pluck). Before
    each tone it waits for Return. With names as arguments
    (`sine-E2 pluck-A2`) it plays only those.
*   **Why**: the G2 procedure needed the tones made on the VM and copied
    to the Mac. The Mac builds them itself, and the pause before each tone
    leaves time to press Capture on the phone while it plays.

### Verification Plan

*   **Compilation/Build**:
    *   `scripts/test.sh` on Linux (Swift 6.4.2).
    *   `scripts/mac-check.sh` on the Mac (Xcode 27.2). It runs `swift test`
        through the Darwin path and does an `xcodebuild` compile of the iOS
        app for a generic iOS device.
    *   Each tagged install: Xcode → Run, Debug, on the iPhone.
        `Package.swift` requests `-O` for `TunerCore` in Debug; the
        milestone 3 speed check (entry 59) confirms it takes effect.
*   **Unit Tests**:
    *   Linux fast tier on every commit (debug), through the pre-commit hook.
    *   Linux full tier (release, `scripts/test.sh --full`) through the
        pre-push hook when core, test-support or test files, or
        `Package.swift`, changed, and at the end of each milestone.
*   **Static Analysis & Linting**:
    *   `scripts/check-core-imports.sh`.
    *   `swift format lint` in the pre-commit hook, using the swift-format
        that ships with the toolchain.
    *   Swift 6 strict concurrency (language mode 6) with warnings treated as
        errors in the package.
*   **Test Coverage Requirement**: no percentage target. Instead:
    *   every public function and every YIN step has at least one direct
        test;
    *   every CUJ step that changes `TunerState` is a row in `ReduceTests`;
        expiry is covered by `ExpiryTests`, and the audio session by the
        device checklist.
*   **Performance**: the `.performance` test in the full tier. 10 s of audio
    is processed in under 1 s on the VM, in a release build and again in a
    debug build. On the iPhone, the milestone 3 speed check in entry 59: 30
    s of ringing with 0 dropped chunks.
*   **E2E/Integration**:
    *   Linux: `ScenarioTests` (full tier), running the scenarios through
        `PipelineRunner` (`Detector` → `reduce`).
    *   Mac, milestone 3 onward: `PipelineTests` in the iOS Simulator,
        through `scripts/mac-check.sh`, with scenarios rendered in memory.
    *   Mac, milestone 5 onward: `CUJUITests` in the iOS Simulator, through
        `scripts/mac-check.sh --ui`.
    *   iPhone, milestone 3 onward: the device checklist for each tagged
        install.
    *   Milestone 6: the G2 procedure, then the G1 log.

--------------------------------------------------------------------------------

*Drafted with EGM*
