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

--------------------------------------------------------------------------------

*Drafted with EGM*
