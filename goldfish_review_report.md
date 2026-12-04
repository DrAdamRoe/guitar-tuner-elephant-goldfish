# Goldfish Annotated Review Report

**Status: resolved** (applied 2026-12-04, Stage 7 round 1)

**Author decisions:**

*   R2: (b), a provisional lock confirmed by the first settled reading.
    Option (a) is recorded as Alternative 9.
*   R9: (b), guided "far below / far above" hints up to
    `guidedFarLimitCents` (700). Option (a) is recorded as Alternative 7.
*   R7: tones played loud through the Mac's built-in speakers, about 30 cm
    from the phone, with no headphones. The capture pre-check is kept.
*   R16: (a), 5th-fret unisons (4th fret on G) plus the low E 5th-fret
    harmonic against open high E as the final check.

**Applied:** every PROPOSE FIX item (R1–R47, R49–R51), with the matching
Implementation Plan entries updated. R48 was declined. Alternatives are now
numbered 1–28 instead of lettered, because there are more than 26.

**Target:** `docs/designs/freeasinguitar.md` (FeatureRange, lines 1–1120)

**Inputs:**

*   `critic_report.md` (Stage 7): design, structural and style reviewers.
*   The Stage 5 (`zoom_out_report.md`) and Stage 6 (`comprehension_report.md`) findings that touch the FeatureRange.

Findings that several reviewers raised are merged into one item. Each item lists every source ID.

**Scope rules:**

*   **Edits that reach into the Implementation Plan.** A few fixes change behaviour that the Implementation Plan also describes, such as the octave check, the lock, `Reading` and the constants table. For those, the edit also updates the matching Implementation Plan entry. Without that, the fix would create a new contradiction, which is ZO-1.
*   **Deferred to Stage 9.** These findings concern only the Implementation Plan, so they wait for Stage 9:
    *   ZO-4 (scenario-WAV pipeline);
    *   ZO-5 (Mac commits);
    *   ZO-6 (`RingBuffer`);
    *   ZO-8 (pre-commit tier);
    *   IC-4 (automating the Mac stage);
    *   Stage 6 #1, the test signal itself (the rule is fixed in R1);
    *   Stage 6 #5 ("option A/B");
    *   Stage 6 #8 (test synchronisation; its throttling part is fixed in R24);
    *   Stage 6 #15 (Mac package step);
    *   ZO-9's file-60 and "no code" wording.

**Counts:**

| Category | Items |
| :--- | :---: |
| PROPOSE FIX | 47 |
| PROPOSE FIX, author choice needed | 4 (R2, R7, R9, R16) |
| CONTEST, partly | 2 (R5, R28; a fix is still proposed) |
| DECLINE | 1 (R48) |
| ESCALATE | 0 |

## Author choices needed

These four have more than one reasonable answer. I do not pick one.

*   **R2, how auto mode locks a string.**
    *   **(a) Wait for agreement.** Lock only after N consecutive readings, for example 4 (about 20 ms), match the same string. Nothing is highlighted until then.
    *   **(b) Lock provisionally, then confirm.** Lock on the first rough reading and draw the highlight as provisional. On the first settled reading of the same pluck, about 250 ms in, match again; that result replaces the lock and becomes final. The highlight can move once per pluck.
    *   **How each fails.** (a) still locks wrong if the whole attack is misread, for example during a long glide. (b) can briefly show the wrong string, and a "tune up" hint from a wrong provisional lock, for about 250 ms.
*   **R9, guided mode with a very slack string.**
    *   **(a) Keep one limit (current).** More than 190 cents from the selected string shows "not this string", even for the string being tuned.
    *   **(b) Split the limit.** Guided mode gets its own wider direction limit. Beyond 190 cents it shows "far below G, tighten" or "far above G, loosen", not "not this string".
    *   **How each fails.** (a) gives no direction while a new string is brought up to pitch. (b) gives wrong direction if a different string is plucked by mistake, for example plucking D while G is selected shows "tighten". It also changes G5 and CUJ 5.
*   **R7, the G2 playback device.** Which speaker you'll play the test tones through, at what volume, and whether the room setup is fixed. The proposal assumes headphones held against the phone's bottom microphone.
*   **R16, the G1 checks by ear.** The proposal replaces the 12th-fret check with fretted unisons. Confirm that you'll use them.

---

## Prioritized Findings & AI Suggestions

### [R1] [`egm-design`, Stage 5 IC-2, Stage 6 #1] - Severity: Blocker
*   **Affected Scope:** [Lines 63–69, 126–133, 372–384, 790–796](docs/designs/freeasinguitar.md#L63-L796) (The Problem; Goals G3/G4; Detector step 4; Test strategy)
*   **Discrepancy Description:** The octave check only tests 2L. 3 × E2 = 247.22 Hz is +1.96 cents from B3, and 3 × A2 = 330.0 Hz is +1.95 cents from E4. Both read as an in-tune wrong string. Checking 2L from a lag of L0/3 lands on 2L0/3, so the check never fires. A dip at L0/4 (E4) is corrected to E3 at most.
*   **Rationale:** G4 forbids exactly this, and the document itself says the 3rd harmonic can dominate.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** I checked the arithmetic: 1200 × log2(247.2207 / 246.9417) = 1.96 cents. The defect is real.
*   ***Proposed Edit:***
    *   **Location:** Detector step 4. Replace it with:
        > **Subharmonic check.** Before accepting lag L, look at the normalised dip at 2L, 3L and 4L, keeping only multiples inside the search range. A sound that truly repeats every L samples also repeats at every multiple, so those dips are about as deep as the dip at L. If the true period is k·L and YIN stopped early on a strong harmonic, the dip at k·L is clearly *deeper*. Take the largest k whose dip is lower than the dip at L by more than the octave-check margin, and use k·L. If none qualifies, keep L.
    *   **Location:** Detector step 4, test cases. Add:
        *   E2 with the 3rd harmonic strongest must read E2, not B3;
        *   A2 with the 3rd harmonic strongest must read A2, not E4;
        *   E2 with the 4th harmonic strongest must read E2, not E4;
        *   a clean B3 with E2 ringing quietly must stay B3.
    *   **Location:** The Problem, item 1. Replace "high E is exactly 4 × low E" with:
        > high E is exactly 4 × low E, and 3 × low E (247.2 Hz) is 2 cents from B, 3 × A (330.0 Hz) is 2 cents from high E. A reading on the wrong harmonic can look like a different string, in tune.
    *   **Location:** Test strategy, the G4 suite. Name the 2×, 3× and 4× cases.
    *   **Location:** `Reading.debug`. Change "whether the octave check fired" to "the multiple k chosen (1 if none)".
    *   **Propagated to the Implementation Plan:**
        *   `YIN.swift` (file 11), `octaveCheck`, returns k·L.
        *   `OctaveErrorTests` (file 32) gets the cases above.
        *   The YIN unit test signal changes to "fundamental 20 dB down, odd harmonics kept" (Stage 6 #1).

### [R2] [`egm-design`, Stage 5 IC-1, Stage 6 #2] - Severity: Major
*   **Affected Scope:** [Lines 493–503, 663–666, 1074–1076](docs/designs/freeasinguitar.md#L493-L1076) (reduce, locking rule; AnalysisActor; Latency)
*   **Discrepancy Description:** The lock is set on the first rough reading, taken during the attack, and is never revisited. G3 and G4 test `matchString` on settled readings, not the lock path.
*   **Rationale:** One bad attack frame locks the wrong string for the whole note, and the goal suites would not catch it.
*   ***AI Suggestion:*** PROPOSE FIX (author choice needed: (a) or (b), see the top of this report)
*   ***Justification:*** Three independent reviewers found this.
*   ***Proposed Edit:***
    *   **Location:** Locking rule, step 1.
        *   For (a): "matching starts when N consecutive readings of the pluck give the same string".
        *   For (b): "the first reading's match is provisional, and the first settled reading's match replaces it and is final".
    *   **Location:** Latency NFR. Reword to match the chosen option.
    *   **Location:** Test strategy. G3, G4 and Steady lock run through `Detector` → `reduce` and check the locked string. Add attack-glide and transient cases to G3.
    *   **Location:** TunerView. For (b), the provisional highlight is drawn as an outline, the final one as filled.
    *   **Propagated to the Implementation Plan:**
        *   `TunerState.Lock` gets `provisional: Bool` under (b), or a candidate counter under (a).
        *   `ReduceTests`, `LockTests` and `IdentificationTests` are updated to match.

### [R3] [`egm-design`, Stage 5 IC-5, Stage 6 #4, #14] - Severity: Major
*   **Affected Scope:** [Lines 353–356, 404–413, 458–460, 476–517](docs/designs/freeasinguitar.md#L353-L517) (Detector; Reading; classify; reduce)
*   **Discrepancy Description:** The lock rules leave four gaps:
    *   `.notThisString` can be returned in auto mode, and `reduce` has no rule for it.
    *   "New `pluckID`" is undefined while nothing is locked.
    *   A reset or a new `Detector` can restart `pluckID`.
    *   Leaving guided mode returns no `resetDetector`.

    `nil` also means both "no hop finished" and "no signal".
*   **Rationale:** These gaps let the display flip during a note, keep a stale lock, or show stale readings.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** These are gaps in the specification. Nothing in the document resolves them.
*   ***Proposed Edit:***
    *   **Location:** Locking rule. Replace it with:
        1.  While nothing is locked, each reading is matched. The first match locks that string for the reading's `pluckID`. A reading with no match shows `.unclear` and locks nothing.
        2.  A reading with the locked `pluckID` is classified against the locked string. If it is more than the match limit from that string, it releases the lock and is matched afresh. This covers a missed onset.
        3.  A reading with a different `pluckID` releases the lock and is matched afresh.
        4.  A no-signal reading releases the lock.
    *   **Location:** Detector. Add: "`pluckID` never restarts. `reset()` keeps it, and a detector recreated after a sample-rate change starts from the previous detector's last `pluckID`."
    *   **Location:** Guided mode. Add: "Every mode change (`toggleGuided` either way, and `swipeNext` on high E) sets `display` to `.waiting` and returns `resetDetector`."
    *   **Location:** classify table. Change "(only reachable in guided mode)" to "(guided mode; in auto mode a locked reading this far off releases the lock, see the locking rule)".
    *   **Location:** Reading and Event.
        *   `Reading.hz` is `Double?`, where `nil` means no signal.
        *   The detector's "no hop finished" `nil` from `process` never reaches `reduce`.
        *   The event is `reading(Reading)`.
    *   **Propagated to the Implementation Plan:** `Detector` (file 12) gets an `init(sampleRate:firstPluckID:)`, and `AnalysisActor` (file 47) passes the last ID on.

### [R4] [`egm-design`, Stage 6 #9] - Severity: Major
*   **Affected Scope:** [Lines 276–284, 486–491, 519–525, 612–634, 700](docs/designs/freeasinguitar.md#L276-L700) (CUJ 6; reduce; AudioInput; TunerView)
*   **Discrepancy Description:** Several audio failures have no defined handling:
    *   engine configuration change;
    *   media services reset;
    *   `engine.start()` failure;
    *   `interruptionEnded(shouldResume: false)`.

    `sampleRateChanged` also has no defined effect.
*   **Rationale:** Some of these leave the app stuck on "no signal" or "paused" with no way out.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. AVAudioEngine stops on a configuration change, and the tap must be reinstalled.
*   ***Proposed Edit:***
    *   **Location:** Event list. Add `engineConfigurationChanged`, `mediaServicesReset`, `audioStartFailed` and `resumeTapped`.
    *   **Location:** "Both modes" rules. Add:
        *   `engineConfigurationChanged` and `mediaServicesReset` return `stopAudio`, `startAudio` and `resetDetector`. `startAudio` sets up the session again and reinstalls the tap at the current format.
        *   `sampleRateChanged` returns `resetDetector`. `AnalysisActor` recreates the detector at the new rate when the next chunk arrives.
        *   `audioStartFailed` and `interruptionEnded(shouldResume: false)` set `.paused`. The app stays paused until `foregrounded` or `resumeTapped`; both return `startAudio` and `resetDetector`.
    *   **Location:** TunerView. Change "paused" to "paused — tap to resume". The tap sends `resumeTapped`.
    *   **Location:** AudioInput, Notifications. Add `AVAudioEngineConfigurationChange` and `mediaServicesWereResetNotification`. If `start()` throws, it sends `audioStartFailed`.
    *   **Location:** CUJ 6. Add: "If the system says not to resume, the screen stays paused until the author taps it or reopens the app."
    *   **Propagated to the Implementation Plan:** `ReduceTests`, and the device checklist (unplug headphones, a call that ends without resuming).

### [R5] [`egm-design`] - Severity: Major
*   **Affected Scope:** [Lines 190–199, 389–400, 552–573](docs/designs/freeasinguitar.md#L190-L573) (Q3; Detector step 6–7; Constants)
*   **Discrepancy Description:** The octave margin, onset threshold, silence threshold and confidence floor have no value or unit. The onset "rise" has no reference point. These are missing from Q3.
*   **Rationale:** The lock and the subharmonic check depend on them.
*   ***AI Suggestion:*** CONTEST (partly), with a fix.
*   ***Justification:*** The values exist, but in the Implementation Plan (file 9: margin 0.1, onset 6 dB rise vs. the previous 50 ms, silence −50 dBFS, floor 0.8). The reviewer only had the FeatureRange. A reader of the spec still can't find them, and there is no refractory period. Stage 5 ZO-1 asks for one table, not two.
*   ***Proposed Edit:***
    *   **Location:** Technical Plan → Constants. Replace the list with the single table of all constants, giving the value, unit, meaning and the milestone that retunes it. Add a row: `onsetRefractory`: 100 ms (no new onset within 100 ms of the last one).
    *   **Location:** Detector step 6. Change to: "A frame whose loudness is at least 6 dB (`onsetRiseDB`) above the quietest frame of the previous 50 ms marks a new pluck, unless one was marked in the last 100 ms."
    *   **Location:** Q3. Change to "every value in the Constants table".
    *   **Location:** Test strategy. Add onset cases:
        *   re-plucking the same string while it rings gives a new `pluckID`;
        *   plucking a second string while the first rings gives a new `pluckID`;
        *   peg-turning noise without a pluck gives none.
    *   **Propagated to the Implementation Plan:** file 9's table is replaced by "the table in Technical Plan → Constants".

### [R6] [`egm-design`] - Severity: Major
*   **Affected Scope:** [Lines 130–133, 795–796](docs/designs/freeasinguitar.md#L130-L796) (G4; Octave errors suite)
*   **Discrepancy Description:** G4 forbids a wrong string only in the needle zone. A wrong string with "tune up" or "tune down" is equally harmful.
*   **Rationale:** It sends the author in the wrong direction, the harm CUJ 3 describes.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   **Location:** G4. Change to:
        > **G4. A harmonic error never shows a different string.** In synthetic tests with a weak fundamental or a dominant 2nd, 3rd or 4th harmonic, no string is ever matched to a different string. The only acceptable wrong outcomes are "unclear" and "no signal".
    *   **Location:** Octave errors suite. Change it to the same wording.

### [R7] [`egm-design`] - Severity: Major
*   **Affected Scope:** [Lines 108–113](docs/designs/freeasinguitar.md#L108-L113) (G2)
*   **Discrepancy Description:** Laptop speakers barely reproduce 82 Hz. No device, level or check is specified.
*   **Rationale:** A G2 failure could reflect the speaker, not the detector.
*   ***AI Suggestion:*** PROPOSE FIX (author choice needed: the device)
*   ***Justification:*** Valid. The device itself is outside the document.
*   ***Proposed Edit:***
    *   **Location:** G2. Replace "Play them from the Mac at about 30 cm" with:
        > Play them from the Mac through [DEVICE], held against the phone's bottom microphone, at [VOLUME]. Before the trials for each tone, take a debug capture and run it through `tuner-trace`: the fundamental must be the strongest component in the capture for the sine, and the subharmonic multiple k must be 1. If this check fails, the trial counts as a playback failure, not a detector failure.

### [R8] [`egm-structural`, `egm-design`] - Severity: Major
*   **Affected Scope:** whole document
*   **Discrepancy Description:** There is no Risks & Mitigations section. Risks are spread out, and several are never stated.
*   **Rationale:** The feature-spec standard requires one.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   **Location:** A new `## Risks & Mitigations`, placed before Non-Functional Requirements, as a table (Risk | Impact | Mitigation | Milestone) with these rows:
        *   harmonic misdetection (R1);
        *   wrong lock on the attack (R2);
        *   missed or false onsets (R5);
        *   stalled audio engine (R4);
        *   the undocumented `embedded.mobileprovision` format (countdown hidden if parsing fails);
        *   the weekly reinstall leading to the app being abandoned (paid account fallback, Alternative U);
        *   G2 playback not reproducing 82 Hz (R7);
        *   CPU and battery (performance test; engine stops in background).
    *   **Location:** The same section. Add a security and privacy paragraph: no network; the file-source launch argument exists only in debug builds; the only file parsed is the app's own provisioning profile. Then a line saying scalability is not applicable, because there is one user on one device.

### [R9] [Stage 5 IC-3] - Severity: Major
*   **Affected Scope:** [Lines 231–250, 449–469](docs/designs/freeasinguitar.md#L231-L469) (CUJ 3; classify)
*   **Discrepancy Description:** One constant serves both auto mode's match limit and guided mode's "not this string" limit. A slack new string shows "not this string" while it is the selected string.
*   **Rationale:** This is the case guided mode exists for.
*   ***AI Suggestion:*** PROPOSE FIX (author choice needed: (a) or (b), see the top of this report)
*   ***Justification:*** CUJ 3 currently describes (a), which you approved during drafting. The reviewer's point is that (a) gives no direction for the very case guided mode exists for.
*   ***Proposed Edit:***
    *   For (a): add one sentence to CUJ 3 saying the author tightens by ear until a direction appears, and record IC-3 as an accepted trade-off.
    *   For (b): make these changes:
        *   split the constant into `matchLimitCents` (190) and `guidedFarLimitCents`;
        *   add `.farBelow` and `.farAbove` displays;
        *   reword G5 and CUJ 5 so that a wrong string more than `guidedFarLimitCents` away still shows "not this string".

### [R10] [`egm-structural`, `egm-design` n9] - Severity: Major
*   **Affected Scope:** [Lines 857–866, 897–906, 924–945, 988–1020](docs/designs/freeasinguitar.md#L857-L1020) (Alternatives C, D, H, K, M, W, X, S)
*   **Discrepancy Description:** Several "Reason for Rejection" fields give no reason, or only a partial one.
*   **Rationale:** The standard requires the trade-off.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. Several reasons only repeat "Rejected in review".
*   ***Proposed Edit:*** add one sentence of trade-off to each.
    *   **C:** "an invisible lock state costs more than a mode with a visible button".
    *   **D:** "auto mode already does a second pass with no swipes".
    *   **H:** "it can't be tested on Linux and can't host the subharmonic check".
    *   **K:** "too slow for a live needle at 82 Hz, and the wrong octave with a weak fundamental".
    *   **M:** "neither measures pitch".
    *   **W:** "the screen and gestures are where the CUJs live, so they need an automated check before each install".
    *   **X:** "the app-layer concurrency code is where Swift 6 failures are most likely".
    *   **S:** see R17.

### [R11] [`egm-structural`, `egm-design` n8, Stage 6 #17] - Severity: Major
*   **Affected Scope:** [Lines 906–1038, 1092](docs/designs/freeasinguitar.md#L906-L1092) (Alternatives; Additional Resources)
*   **Discrepancy Description:** "Rejected in review (concepts brief, round N)" has no link, and `concepts_brief.md` has no path.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Link each instance as `[concepts brief, Alternatives Weighed](../../concepts_brief.md#alternatives-weighed)`.
    *   In Additional Resources, give the path `../../concepts_brief.md`.

### [R12] [`egm-structural`, `egm-design` n5] - Severity: Major
*   **Affected Scope:** [Lines 772–781](docs/designs/freeasinguitar.md#L772-L781) (Test strategy)
*   **Discrepancy Description:** The text says "four places", but the table has five rows. The Tier column mixes platforms and tiers.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:***
    *   Change the text to "Tests run at five levels."
    *   Change the columns to Platform | Tier | Build | What | When.
    *   The Platform values are Linux, Linux, macOS, iOS Simulator and iOS Simulator.
    *   The Tier values are Fast, Full, Fast (Darwin math), Integration and UI.

### [R13] [`egm-style` M1] - Severity: Major
*   **Affected Scope:** [Lines 94–95](docs/designs/freeasinguitar.md#L94-L95) (Proposed solution)
*   **Discrepancy Description:** The text says the tones are "recorded on the phone", but recordings are deferred.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** This is a leftover from before the deferral.
*   ***Proposed Edit:*** Replace it with "Synthetic test signals of known frequency, tested on Linux, and generated tones played live to the phone (G2)."

### [R14] [`egm-style` M2] - Severity: Major
*   **Affected Scope:** [Lines 34–36](docs/designs/freeasinguitar.md#L34-L36) (Overview)
*   **Discrepancy Description:** "One guided pass is enough" is stated as a fact.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** It is your decision from drafting, not a measured result.
*   ***Proposed Edit:*** "The design assumes that one guided pass brings every string close enough for auto mode. If it doesn't, the author opens guided mode again (CUJ 4)."

### [R15] [`egm-style` M3] - Severity: Major
*   **Affected Scope:** [Lines 65–67](docs/designs/freeasinguitar.md#L65-L67) (The Problem, item 1)
*   **Discrepancy Description:** "The phone mic picks up the 2nd and 3rd harmonics more strongly" has no source.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** I have no measured source for this phone.
*   ***Proposed Edit:*** "Small phone microphones are less sensitive at low frequencies, so on low E (82 Hz) the 2nd and 3rd harmonics may be louder than the note itself. Milestone 4 checks this on the iPhone with debug captures."

### [R16] [`egm-style` M4] - Severity: Major
*   **Affected Scope:** [Lines 101–107](docs/designs/freeasinguitar.md#L101-L107) (G1)
*   **Discrepancy Description:** Comparing the 12th-fret harmonic with the fretted 12th note tests the guitar's intonation, not its tuning.
*   ***AI Suggestion:*** PROPOSE FIX (author choice needed: confirm the replacement checks)
*   ***Justification:*** Valid. That comparison is the standard intonation check and says nothing about whether the strings agree with each other.
*   ***Proposed Edit:*** Replace the check list with:
    > Checks use unisons and octaves only:
    > *   each string fretted at the 5th fret against the next open string (the 4th fret on G against open B);
    > *   the 5th-fret harmonic of low E against open high E.

### [R17] [`egm-style` M5] - Severity: Major
*   **Affected Scope:** [Lines 1014–1020](docs/designs/freeasinguitar.md#L1014-L1020) (Alternative S)
*   **Discrepancy Description:** The text says the harmonic method is "about 2 cents off per string pair". The common G–B harmonic comparison gives a pure major third, which is about 14 cents off.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** I checked: a pure fourth is 498.04 cents (−1.96), and a pure major third is 386.31 cents (−13.69).
*   ***Proposed Edit:*** Change the Cons to:
    > it tunes pure intervals. Pure fourths are about 2 cents narrower than equal-tempered ones, and the errors add up across strings; the G–B comparison gives a pure major third, about 14 cents off. A correct app would sound wrong.

    Change the Reason to:
    > Rejected in review: a correct result would fail the check. G1 uses unisons and octaves, which equal temperament keeps exact.

### [R18] [`egm-style` M6] - Severity: Major
*   **Affected Scope:** [Lines 608–610](docs/designs/freeasinguitar.md#L608-L610) (AudioSource)
*   **Discrepancy Description:** The text claims the Mac tests cover everything except the mic and AVAudioSession. That overstates it.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid.
*   ***Proposed Edit:*** "The Mac tests don't cover the microphone hardware, AVAudioSession handling, the real permission prompt, real interruptions and route changes, the phone's chunk timing, or performance on the phone. The device checklist and the debug overlay cover those."

### [R19] [`egm-style` M7, `egm-design` n2] - Severity: Major
*   **Affected Scope:** [Lines 1065–1071](docs/designs/freeasinguitar.md#L1065-L1071) (Performance)
*   **Discrepancy Description:** The performance claim is unmeasured and gives no per-second figure or budget.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. The arithmetic: window 2048 × up to 738 lags (65 Hz at 48 kHz) ≈ 1.5 M multiply-adds per hop, × 187.5 hops/s ≈ 280 M per second. This is an estimate.
*   ***Proposed Edit:*** "Estimate: about 1.5 million multiply-adds per hop, about 280 million per second at 48 kHz. Budgets: the Linux performance test processes 10 s of audio in under 1 s in a release build; on the iPhone, a 60 s release-build run shows no dropped chunks in the overlay."

### [R20] [`egm-style` M8, `egm-design` n4, Stage 6 #3] - Severity: Major
*   **Affected Scope:** [Lines 223–225, 389–397, 456, 1074–1079](docs/designs/freeasinguitar.md#L223-L1079) (CUJ 2; Detector step 6; classify; Latency)
*   **Discrepancy Description:** The settled timing is contradictory: 750 ms in one place, 250 ms in another. It isn't stated whether the median slides, whether a rough reading can show the in-tune mark, or what "settled" changes on screen.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** The Implementation Plan pseudocode already implements a sliding median from 250 ms. Make the spec say so.
*   ***Proposed Edit:***
    *   **Location:** Detector step 6. Change to:
        > For the first 250 ms (`settleSkip`) after a pluck, readings are *rough* and report the frame's own frequency. After that, readings are *settled* and report the median of the frames since `settleSkip`, up to the last 500 ms (`settleSpan`). The window fills by 750 ms, then slides, so it follows the peg as it turns.
    *   **Location:** classify. Add: "The in-tune mark is shown only on settled readings. Rough readings draw the needle greyed."
    *   **Location:** Latency. Change to: "The first settled reading arrives about 250 ms after a pluck, plus the chunk interval (Q1); the median covers a full 500 ms from about 750 ms."

### [R21] [`egm-style` M9, `egm-design` n10, `egm-structural` n4, Stage 6 #18] - Severity: Major
*   **Affected Scope:** [Lines 836–840](docs/designs/freeasinguitar.md#L836-L840) (Alternative A)
*   **Discrepancy Description:** "Rejected by author: the brief chose this" reads as if the brief's choice were the reason for rejection.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "Originally chosen in the concepts brief; replaced by the author during drafting because automatic detection gives a better everyday flow, and the detector already searches the full range. The walkthrough is kept as guided mode for badly detuned or new strings."

### [R22] [Stage 5 ZO-1, Stage 6 #6, #12, `egm-design` n12, `egm-structural` n7] - Severity: Major
*   **Affected Scope:** [Lines 305–335, 404–413, 449–460, 527–550, 577–671](docs/designs/freeasinguitar.md#L305-L671) (diagram; Reading; classify; SystemEvent; Expiry; iOS layer)
*   **Discrepancy Description:** The Technical Plan and the Implementation Plan disagree on several interfaces:
    *   `Reading.hz`, the `classify` signature, `daysRemaining`, the route-change mapping and capture;
    *   whether system events go through the stream or a callback;
    *   `AudioMessage`, which is never defined, and `hostTime`;
    *   the `.waiting` display;
    *   which component owns lifecycle events.

    The diagram also shows `AudioInput` where the `AudioSource` protocol belongs.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. The agent will implement from this document.
*   ***Proposed Edit:*** Align the Technical Plan with the Implementation Plan, and keep exact signatures in the Implementation Plan only.
    *   **Diagram:**
        *   the box becomes "AudioSource (AudioInput or FileAudioSource)", emitting `Chunk` only;
        *   a separate arrow goes from AudioSource to TunerModel, labelled "system events (callback)".
    *   **Reading:** `hz: Double?` (see R3).
    *   **classify:** it takes `settled`. The full `Display` list is `.needle`, `.tuneUp`, `.tuneDown`, `.notThisString`, `.unclear`, `.waiting` ("play a string") and `.noSignal`. "Paused" and the permission screens come from `listening`, not `display`.
    *   **AudioMessage:** defined once, as `.chunk(seq, samples, sampleRate, hostTime)`. `hostTime` is used only to measure the chunk interval for the overlay (Q1). `seq` is explained in R23.
    *   **Lifecycle:** `backgrounded` and `foregrounded` come only from the app's `scenePhase`. `AudioInput` no longer observes the app's lifecycle.
    *   **Signatures:** the Technical Plan drops the exact signatures for `daysRemaining`, the route-change mapping and capture, and describes their behaviour instead.

### [R23] [Stage 5 ZO-3, `egm-design` n3, Stage 6 #7] - Severity: Major
*   **Affected Scope:** [Lines 636–647](docs/designs/freeasinguitar.md#L636-L647) (AudioMessage stream)
*   **Discrepancy Description:** The drop counter lives outside the ordered stream. A drop marker could itself be dropped. The drop has no observable path through the `AudioSource` seam.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. A sequence number on each chunk is the only signal that can't be lost.
*   ***Proposed Edit:*** "Each chunk carries a sequence number. When `AnalysisActor` sees a gap in the numbers, it resets the detector and adds the gap to the overlay's drop count. `FileAudioSource` can skip a number to test this."
    *   **Propagated to the Implementation Plan:** files 44, 45 and 47. The `PipelineTests` drop case becomes "skip one sequence number, and the detector resets".

### [R24] [Stage 5 ZO-2, Stage 6 #8 (part)] - Severity: Major
*   **Affected Scope:** [Lines 604, 663–666](docs/designs/freeasinguitar.md#L604-L666) (AnalysisActor)
*   **Discrepancy Description:** The throttle to 60 readings per second is unneeded. `process` returns at most one reading per chunk, which is about 47 per second at 1024-sample chunks and fewer at 100 ms. The throttle also complicates the tests.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** Valid. Removing it also removes the wall-clock dependence that Stage 6 #8 flagged.
*   ***Proposed Edit:*** Delete the throttling paragraph and "and the throttling" from line 604. Add: "Each reading is sent to `TunerModel`. At most one reading comes back per chunk."
    *   **Propagated to the Implementation Plan:** file 47 and the `PipelineTests` throttling case.

### [R25] [Stage 5 ZO-7] - Severity: Nit
*   **Affected Scope:** [Lines 527–537](docs/designs/freeasinguitar.md#L527-L537) (SystemEvent mapping)
*   **Discrepancy Description:** The mirror enums contain almost no logic.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** The interruption mapping is one-to-one. The only decision is whether the sample rate really changed.
*   ***Proposed Edit:*** Replace the section with:
    > `AudioInput` builds interruption events directly. One pure function, `sampleRateEvent(old:new:) -> Event?`, returns `sampleRateChanged` only when the rate actually changed. It is tested on Linux.

### [R26] [Stage 6 #10] - Severity: Major
*   **Affected Scope:** [Lines 207–216, 476–491](docs/designs/freeasinguitar.md#L207-L491) (CUJ 1; reduce)
*   **Discrepancy Description:** The permission state on launch is unclear. Nothing is saved between launches, yet the Implementation Plan has a "granted at launch" branch.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Add to "Both modes":
    > Every launch sends `appLaunched`, which returns `requestPermission`. After the first time, the system answers at once without a prompt. `permissionGranted` sets `.listening` and returns `startAudio`.
    *   **Propagated to the Implementation Plan:** file 17 and `ReduceTests`.

### [R27] [`egm-design` n13, Stage 6 #16, #18 (part)] - Severity: Nit
*   **Affected Scope:** [Lines 152–154, 286–291, 539–550](docs/designs/freeasinguitar.md#L152-L550) (G8; CUJ 7; Expiry)
*   **Discrepancy Description:** The rounding of `daysRemaining` is unspecified; rounding down gives 0 where CUJ 7 expects 1. The 7-day free signing limit is never stated.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   **G8.** Add: "Free personal signing expires 7 days after the build is signed."
    *   **Expiry.** Add: "Days are rounded up, so 6 days and some hours after signing shows '1 day'. Under 24 hours it shows 'expires today'."
    *   **Propagated to the Implementation Plan:** file 19 changes from rounding down to rounding up.

### [R28] [`egm-design` n14] - Severity: Nit
*   **Affected Scope:** [Lines 614–619](docs/designs/freeasinguitar.md#L614-L619) (AudioInput)
*   **Discrepancy Description:** The minimum iOS version and `NSMicrophoneUsageDescription` are missing.
*   ***AI Suggestion:*** CONTEST (partly), with a fix.
*   ***Justification:*** Both are in the Implementation Plan (lines 1826 and 1831), which the reviewer didn't see. One line in the spec still helps the reader.
*   ***Proposed Edit:*** Add to the start of iOS layer: "Minimum iOS 17, for `AVAudioApplication` and `@Observable`. The app declares `NSMicrophoneUsageDescription`."

### [R29] [`egm-design` n15, `egm-style` n4] - Severity: Nit
*   **Affected Scope:** [Lines 134–137, 467–469, 799–800](docs/designs/freeasinguitar.md#L134-L800) (G5; classify; suite)
*   **Discrepancy Description:** G5 covers only wrong strings that are themselves in tune.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Justification:*** The smallest gap between strings is 400 cents. A wrong string detuned 180 cents towards the expected one is therefore still 220 cents away, more than 190.
*   ***Proposed Edit:***
    *   **G5.** Change to "for all 30 pairs, with the plucked string anywhere within ±180 cents of its own target".
    *   **Suite.** Add the detuned cases.
    *   **Line 467.** Change to "an adjacent wrong string within 180 cents of its own target is always at least 220 cents away".

### [R30] [`egm-design` n16, Stage 6 #18 (part)] - Severity: Nit
*   **Affected Scope:** [Lines 712–713](docs/designs/freeasinguitar.md#L712-L713) (VoiceOver)
*   **Discrepancy Description:** The VoiceOver label changes up to 60 times a second, and the two sections use different formats.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "The readout's accessibility label changes only when the display state changes or a settled reading moves by 1 cent or more, and at most once per second. The format is 'G string, 4 cents flat'."

### [R31] [`egm-design` n1, `egm-style` n3, Stage 6 #11] - Severity: Nit
*   **Affected Scope:** [Lines 239–241](docs/designs/freeasinguitar.md#L239-L241) (CUJ 3)
*   **Discrepancy Description:** "Half the gap (190 cents)" is wrong. Half the gap is 250 cents, or 200 for G–B.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "A string more than 190 cents (the match limit) off shows 'unclear'. More than about 310 cents off (210 between G and B), it shows the neighbouring string."

### [R32] [`egm-design` n6] - Severity: Nit
*   **Affected Scope:** [Lines 1033–1039](docs/designs/freeasinguitar.md#L1033-L1039) (Alternative T)
*   **Discrepancy Description:** The text says "Committed reference files are used instead", but they are deferred.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "Committed reference files would be used instead, once recordings are added (Future Improvements)."

### [R33] [`egm-design` n7, `egm-style` n1] - Severity: Nit
*   **Affected Scope:** [Lines 911, 919](docs/designs/freeasinguitar.md#L911-L919) (Alternatives I, J)
*   **Discrepancy Description:** "Likely unmaintained" and "its author supports only Linux" have no source.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   **I.** "Tied to AVFoundation and Accelerate, so they can't be tested on Linux."
    *   **J.** "Written in C++, so calling it from Swift needs C++ interop setup on both platforms."

### [R34] [`egm-design` n11, `egm-structural` n2, n3, `egm-style` n13, Stage 5 ZO-9, Stage 6 #18] - Severity: Nit
*   **Affected Scope:** [Lines 822–1056](docs/designs/freeasinguitar.md#L822-L1056) (Alternatives)
*   **Discrepancy Description:** The alternatives are lettered out of order, and Q, W and X sit under "iOS layer".
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   Add a group "Testing", holding Q, W, X, T2 and T.
    *   Reletter all alternatives in document order.
    *   Update every reference to them, including line 2144 and Future Improvements.

### [R35] [`egm-structural` n1] - Severity: Nit
*   **Affected Scope:** [Lines 1090, 1099](docs/designs/freeasinguitar.md#L1090-L1099)
*   **Discrepancy Description:** Additional Resources and Future Improvements are H3s under the NFR section.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Make both H2.

### [R36] [`egm-structural` n5] - Severity: Nit
*   **Affected Scope:** [Lines 159–179](docs/designs/freeasinguitar.md#L159-L179) (Non-Goals)
*   **Discrepancy Description:** The Non-Goals have no IDs.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Number them NG1–NG10.

### [R37] [`egm-structural` n6] - Severity: Nit
*   **Affected Scope:** [Lines 176, 198, 203](docs/designs/freeasinguitar.md#L176-L203)
*   **Discrepancy Description:** Cross-references to the workflow and milestones sections are plain text.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Link them to `#linux--mac--iphone-workflow` and `#build-order-milestones`.

### [R38] [`egm-structural` n8] - Severity: Nit
*   **Affected Scope:** [Lines 887–945, 1094–1097](docs/designs/freeasinguitar.md#L887-L1097)
*   **Discrepancy Description:** The external projects have no URLs, and the YIN paper has no DOI.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Add the links:
    *   YIN paper: https://doi.org/10.1121/1.1458024
    *   aubio: https://aubio.org
    *   AudioKit: https://github.com/AudioKit/AudioKit
    *   Beethoven: https://github.com/vadymmarkov/Beethoven
    *   Pitchy: https://github.com/vadymmarkov/Pitchy
    *   sevagh/pitch-detection: https://github.com/sevagh/pitch-detection

### [R39] [`egm-structural` n9] - Severity: Nit
*   **Affected Scope:** [Lines 235–241](docs/designs/freeasinguitar.md#L235-L241) (CUJ 3)
*   **Discrepancy Description:** The Given clause is too long.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:***
    *   The Given becomes "a newly fitted G string is about 400 cents (four frets) flat, and auto mode shows 'D, tune down'".
    *   The explanation moves to a note after Then.

### [R40] [`egm-style` n2] - Severity: Nit
*   **Affected Scope:** [Line 1009](docs/designs/freeasinguitar.md#L1009) (Alternative R)
*   **Discrepancy Description:** The "1–3 cents" figure for clip-on tuners has no source.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "the author doesn't own one, and its own accuracy would need checking."

### [R41] merged into R29.

### [R42] [`egm-style` n5] - Severity: Nit
*   **Affected Scope:** [Line 928](docs/designs/freeasinguitar.md#L928) (Alternative K)
*   **Discrepancy Description:** "Needs seconds of audio" has no qualifier.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "With bin spacing alone, 2 cents at 82 Hz (0.1 Hz) needs about 10 s of audio. Interpolating between bins shortens this, but harmonics bias the result."

### [R43] [`egm-style` n6] - Severity: Nit
*   **Affected Scope:** [Line 935](docs/designs/freeasinguitar.md#L935) (Alternative L)
*   **Discrepancy Description:** "Similar accuracy" has no source.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "A related autocorrelation method with a different normalisation."

### [R44] [`egm-style` n7] - Severity: Nit
*   **Affected Scope:** [Lines 889, 897, 1016](docs/designs/freeasinguitar.md#L889-L1016)
*   **Discrepancy Description:** Puffery: "mature and widely used", "widely used", "widely known".
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Replace with facts:
    *   aubio: "three YIN variants; builds on Linux, macOS and iOS".
    *   AudioKit: "a ready-made pitch tap".
    *   The harmonic method: "a common way to tune by ear".

### [R45] [`egm-style` n8] - Severity: Nit
*   **Affected Scope:** [Lines 51–52](docs/designs/freeasinguitar.md#L51-L52)
*   **Discrepancy Description:** "MIT-licensed, so it can go on the App Store" reads as a guarantee.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "The source is MIT-licensed, which allows an App Store release later."

### [R46] [`egm-style` n9] - Severity: Nit
*   **Affected Scope:** [Lines 48–50, 142–144, 299–301, 762–763](docs/designs/freeasinguitar.md#L48-L763)
*   **Discrepancy Description:** The import rule is stated four times.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Keep the full rule in G7 and in the hook. The Overview and Components sections say "uses no frameworks (see G7)".

### [R47] [`egm-style` n10] - Severity: Nit
*   **Affected Scope:** [Lines 547–549, 1114–1115](docs/designs/freeasinguitar.md#L547-L1115)
*   **Discrepancy Description:** Drafting history appears in the spec body.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Delete "The brief had proposed a build timestamp…" (Alternative P already records it) and "The concepts brief and the draft's earlier versions described this".

### [R48] [`egm-style` n11] - Severity: Nit
*   **Discrepancy Description:** Minor wording.
*   ***AI Suggestion:*** DECLINE
*   ***Justification:*** The reviewer named no specific lines beyond the other items. The edits above cover the flagged passages.

### [R49] [`egm-style` n12] - Severity: Nit
*   **Affected Scope:** [Lines 1116–1117](docs/designs/freeasinguitar.md#L1116-L1117) (Other tunings)
*   **Discrepancy Description:** The text understates what another tuning would need.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "the tuning is a data list, but each new tuning needs its gap table and match limit re-derived (drop D has a 700-cent gap at the bottom), plus a picker."

### [R50] [Stage 5 ZO-9 (part)] - Severity: Nit
*   **Affected Scope:** [Line 4](docs/designs/freeasinguitar.md#L4)
*   **Discrepancy Description:** "Status: Proposed" during review.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** "Status: In review".

### [R51] [Stage 6 #13] - Severity: Nit
*   **Affected Scope:** [Lines 721–722](docs/designs/freeasinguitar.md#L721-L722) (Debug overlay)
*   **Discrepancy Description:** The overlay's "which rule fired" has no data path.
*   ***AI Suggestion:*** PROPOSE FIX
*   ***Proposed Edit:*** Remove it. The `Display` value already shows the result, and the overlay shows the subharmonic multiple k (R1).
