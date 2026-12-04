# Stage 7: Critic Review, round 1

- **Target:** `docs/designs/freeasinguitar.md`, FeatureRange lines 1–1120 (everything above `## Detailed Implementation Plan`)
- **Reviewers:** `egm-design` (feature-spec-standard), `egm-structural` (feature-spec-standard), `egm-style` (persona only)
- **GoldfishContext:** none ("no additional context")
- **Failed reviewers:** none

## Summary

| Reviewer | Blocker | Major | Nit |
| :--- | :---: | :---: | :---: |
| design | 1 | 7 | 16 |
| structural | 0 | 4 | 8 |
| style | 0 | 9 | 12 |
| **Total** | **1** | **20** | **36** |

The design critic's verdict is **not ready**. The single blocker is the octave check. It only tests 2× the lag, but a phone mic can lock onto the 3rd harmonic of low E. That reads as B3, about 2 cents sharp, so the app shows "B, in tune". Stage 5 (IC-2) found the same problem. Three reviewers now agree it needs fixing.

Themes that more than one stage raised:

1. **Harmonic misdetection** (design-1-1, design-1-6; Stage 5 IC-2; Stage 6 #1).
2. **Locking on the rough first frame, and gaps in the lock state machine** (design-1-2, design-1-3; Stage 5 IC-1, IC-5; Stage 6 #3, #4, #14).
3. **No single Risks section** (design-1-1-M1 = structural-1-1).
4. **Missing or unsourced reasons for rejecting alternatives, and lettering out of order** (structural-1-2, structural-1-3, structural-1-n2; design-1-n8–n11; style-1-9, style-1-n13; Stage 6 #17).
5. **The ear check (G1) and the generated-tone test (G2) do not measure what they claim** (style-1-1, style-1-4, style-1-5; design-1-7).
6. **Test strategy table and Mac coverage claims** (structural-1-4, design-1-n5, style-1-6).

---

## 🔴 Blocker

### design-1-1: The octave check misses 3rd- and 4th-harmonic errors that read as an in-tune wrong string
- **Where:** lines 65–69, 372–384, 130–133, 795–796.
- **Problem:** Line 66 says the phone mic picks up low E's 2nd and 3rd harmonics more strongly than the fundamental. The only defence (step 4) checks the dip at 2L, which catches factor-2 errors only. 3 × E2 = 247.22 Hz, about 2 cents sharp of B3. 3 × A2 = 330.0 Hz, about 2 cents sharp of E4. If YIN takes the dip at L0/3, checking 2L lands on 2L0/3 and never fires. The check also runs once, so a dip at L0/4 is corrected to E3 at most.
- **Fix:** Check k·L for k = 2, 3, 4 within the lag range and take the longest whose dip is deeper than the dip at L by more than the margin. Add G4 cases where the 3rd harmonic dominates (E2 read as B3, A2 read as E4) and where the 4th dominates (E2 read as E4). Name these coincidences in The Problem.
- **Overlap:** Stage 5 IC-2 (same fix); Stage 6 #1 (unit test signal wrong).

---

## 🟡 Major

### Design (egm-design)

#### design-1-2: Auto mode locks the string on the first, least reliable frame
- **Where:** lines 495–502, 664–666, 1075–1076.
- **Problem:** Matching happens once, on the first reading of a new `pluckID`, and is never revisited. That reading falls in the 250 ms window the spec marks *rough* (attack, pitch glide, most prone to octave errors). One bad frame locks the wrong string for the whole note.
- **Fix:** Either (a) lock only after N consecutive frames agree, or (b) lock early for display and re-match on the first settled reading. Add attack-glide and transient cases to G3.
- **Overlap:** Stage 5 IC-1.

#### design-1-3: The lock state machine is underspecified; "not this string" can happen in auto mode
- **Where:** lines 458, 476, 495–509, 355.
- **Problem:** (1) Line 458 says `.notThisString` is guided-only, but a locked reading that drifts past 190 cents (missed onset, octave jump, sympathetic string) returns it in auto mode and `reduce` has no rule. (2) "New `pluckID`" is undefined while nothing is locked: re-matching every reading lets the display flip within one note; matching only on change means a note ringing after leaving guided mode never shows. (3) Line 355 says `reset()` runs on mode change, but `toggleGuided` back to auto and the end of the pass on high E return no `resetDetector`.
- **Fix:** Add `lastPluckID` to `State`; state which pluckIDs are matched when unlocked; define auto mode's response to a locked reading past the limit (e.g. drop the lock, show unclear); make every mode change return `resetDetector`; add table-driven `reduce` cases.
- **Overlap:** Stage 5 IC-5; Stage 6 #14.

#### design-1-4: Audio failure modes are missing
- **Where:** lines 486–491, 521–525, 612–634.
- **Problem:** No handling for `AVAudioEngineConfigurationChange` or `mediaServicesWereResetNotification` (engine stops, tap must be reinstalled, else "no signal" forever). `sampleRateChanged` has no effect in `reduce`. No event for `engine.start()` failing. `interruptionEnded(shouldResume: false)` has no outcome and the paused screen has no resume control.
- **Fix:** Add `engineConfigurationChanged`, `mediaServicesReset`, `audioStartFailed` with transitions and effects; define `sampleRateChanged`; say `shouldResume == false` stays paused until next foreground or a tap. Add to device checklist and `reduce` tables.
- **Overlap:** Stage 6 #9.

#### design-1-5: Behaviour-driving constants have no value or definition
- **Where:** lines 372–379, 389–399, 560–564, 190–196.
- **Problem:** Octave margin, onset threshold, silence threshold and confidence floor have no value or unit. "A rise of more than the onset threshold" does not say rise from what or in what unit. Q3 does not list them.
- **Fix:** Give provisional values and units (onset as RMS rise in dB over N frames with a refractory period; silence in dBFS; floor and margin as normalised dip values). Add to Q3. Add onset tests: re-pluck while ringing, second string while first rings, peg-turn noise without a pluck.

#### design-1-6: G4 only forbids a wrong string in the needle zone
- **Where:** lines 130–133, 795–796.
- **Problem:** A harmonic error 60–190 cents from another string shows that string with a direction arrow, and the user turns the wrong peg. Same harm as cited in CUJ 3.
- **Fix:** G4: a misdetected pitch must never match a different string anywhere within ±190 cents. Only unclear or no signal are acceptable.

#### design-1-7: G2 may not be measurable as described
- **Where:** lines 108–113.
- **Problem:** Laptop speakers reproduce almost nothing at 82 Hz; the phone would hear mostly distortion harmonics, so a G2 failure could reflect the speaker. No playback device, level or room noise is specified.
- **Fix:** Name the playback device (prefer an external speaker or headphones against the phone), record the level, add a pre-check that the fundamental dominates, and say whether an E2 failure from the sine alone counts against the detector.

#### design-1-M1 (merged into structural-1-1)
No Risks & Mitigations section. See structural-1-1.

### Structural (egm-structural)

#### structural-1-1: No Risks & Mitigations section
- **Where:** whole document; risks are spread across Open Questions (181–203), the `embedded.mobileprovision` paragraph (548–550), NFRs and Alternatives' cons.
- **Problem:** The standard requires failure modes, security implications and scalability limits with mitigations.
- **Fix:** Add a section with one row per risk (risk, impact, mitigation, milestone): harmonic misdetection, locking on the attack, missed/false onsets, stalled audio engine, undocumented provisioning-profile format, weekly reinstall leading to abandonment, Mac speaker at 82 Hz, CPU/battery. Add a short security/privacy note (no network, debug-only launch argument, local file parsing) and state scalability is not applicable.
- **Raised by:** structural and design.

#### structural-1-2: Several "Reason for Rejection" fields give no reason
- **Where:** Alternatives K, M, X, H (none); C, D, W, S (partial).
- **Fix:** One sentence of trade-off for each. For X, for example: "the app-layer concurrency code is where Swift 6 failures are most likely."
- **Overlap:** design-1-n9.

#### structural-1-3: "Rejected in review (concepts brief, round N)" has no link
- **Where:** lines 906, 913, 921, 931, 938, 945, 983, 1019, 1038; line 1092.
- **Fix:** Link `../../concepts_brief.md` with the section anchor.
- **Overlap:** design-1-n8; Stage 6 #17.

#### structural-1-4: Test strategy table says "four places" but has five rows, and the Tier column mixes platforms with tiers
- **Where:** lines 766–781.
- **Fix:** Correct the count; split into a Platform column and a Tier column.
- **Overlap:** design-1-n5.

### Style (egm-style)

#### style-1-1: Lines 94–95 say generated tones are "recorded on the phone", contradicting the deferral of recordings
- **Fix:** Say the tones are played to the phone live; recordings are deferred.

#### style-1-2: "One guided pass is enough" is stated as fact
- **Fix:** Present it as the author's assumption, with what to do if it fails (re-enter guided mode).

#### style-1-3: "Harmonics are stronger than the fundamental on a phone mic" has no source
- **Fix:** Cite a source or present it as an expectation to be checked by the debug overlay.

#### style-1-4: The G1 12th-fret check tests intonation, not tuning
- **Problem:** Comparing the 12th-fret harmonic with the fretted 12th tests whether the guitar's intonation is set, not whether the strings agree. Only the low-E/high-E check tests tuning.
- **Fix:** Replace with checks between strings (fretted unisons at the 5th fret, 4th fret for G–B; or octave checks).

#### style-1-5: The harmonic tuning method's error is understated
- **Problem:** The text says about 2 cents. For the G–B major third, harmonics give a just third, about 14 cents off equal temperament.
- **Fix:** State the 14-cent G–B exception, or avoid harmonics for G–B.

#### style-1-6: Mac test coverage is overstated
- **Fix:** Say what the Mac tests do not cover (real mic, real room, device audio session).

#### style-1-7: Performance claim is unmeasured
- **Fix:** State it as an estimate with the arithmetic and a budget. See design-1-n2.

#### style-1-8: Latency is vague and the settled rule is ambiguous (750 ms vs 250 ms + 500 ms window)
- **Fix:** One definition of rough and settled, with numbers.
- **Overlap:** design-1-n4; Stage 6 #3.

#### style-1-9: Alternative A says "Rejected by author: the brief chose this"
- **Fix:** "Originally chosen in the brief; replaced during drafting because …".
- **Overlap:** design-1-n10; Stage 6 #18.

---

## 🟢 Nits

### Design
- **design-1-n1** (239–241): "half the gap to its neighbour (190 cents)" — half the gap is 250 (200 for G–B). Rewrite with 190 as the unclear limit and ~310 (210 for G/B) as where the neighbour shows. *Also style-1-n3, Stage 6 #11.*
- **design-1-n2** (1066–1070): Performance has no per-second figure or threshold (~190–560 M multiply-adds/s). Set a release budget and a Linux performance-test threshold.
- **design-1-n3** (643–647): `.bufferingNewest` drops silently; a drop marker can itself be dropped. Put a sequence number on each `Chunk`. *Also Stage 5 ZO-3, Stage 6 #7.*
- **design-1-n4** (389–397, 456, 224): Say whether the settled median is a sliding 500 ms window, whether a rough reading can show the in-tune mark, and what `settled` changes on screen.
- **design-1-n5** (772–781): "four places" vs five rows. *Merged into structural-1-4.*
- **design-1-n6** (1033–1039): Alternative T says reference files "are used instead", but they are deferred.
- **design-1-n7** (911, 919): "its author supports only Linux" and "likely unmaintained" have no linked source. *Also style-1-n1.*
- **design-1-n8**: Brief references unlinked. *Merged into structural-1-3.*
- **design-1-n9** (1001–1002): Alternative X has no trade-off. *Merged into structural-1-2.*
- **design-1-n10** (836–840): Alternative A wording. *Merged into style-1-9.*
- **design-1-n11** (826–1056): Alternatives out of order (Q, W, X, R, S, T2, T, U, V). *Also structural-1-n2, style-1-n12.*
- **design-1-n12** (310–312, 629–631, 680): Diagram routes `SystemEvent` through the stream, text routes it to `TunerModel`; line 680 names `AudioInput` instead of `AudioSource`. *Also structural-1-n7, Stage 5 ZO-1.*
- **design-1-n13** (541–550, 286–291): `daysRemaining` rounding unspecified; 6 days plus hours rounds down to 0. *Also Stage 6.*
- **design-1-n14** (616–618): Minimum iOS version (17 for `AVAudioApplication` and `@Observable`) and `NSMicrophoneUsageDescription` are missing.
- **design-1-n15** (134–137, 799–800): G5 tests only in-tune pairs; a detuned wrong string can land within 190 cents. State the limit or add detuned pairs.
- **design-1-n16** (712–713): VoiceOver label changes up to 60 times a second. Announce only on state changes or settled readings. *Also Stage 6.*

### Structural
- **structural-1-n1:** "Additional Resources" and "Future Improvements" are H3 under NFRs; make them H2.
- **structural-1-n2:** Alternative lettering out of order. *See design-1-n11.*
- **structural-1-n3:** Alternatives Q, W, X belong under the testing group, not the iOS layer group.
- **structural-1-n4:** Alternative A wording. *See style-1-9.*
- **structural-1-n5:** Number the Non-Goals NG1–NG10 so other sections can cite them.
- **structural-1-n6:** Cross-references to the workflow and milestones sections are not links.
- **structural-1-n7:** The diagram lacks `AudioSource`; line 680 says `AudioInput`. *See design-1-n12.*
- **structural-1-n8:** External projects have no URLs; cite the YIN paper with DOI 10.1121/1.1458024.
- **structural-1-n9:** CUJ 3's Given clause is too long; move the background into a note.

### Style
- **style-1-n1:** "likely unmaintained" unsourced. *See design-1-n7.*
- **style-1-n2:** "Clip-on tuners are accurate to 1–3 cents" unsourced.
- **style-1-n3:** half-gap ≠ 190. *See design-1-n1.*
- **style-1-n4:** In guided mode, an adjacent wrong string is caught only if it is near its own target; say so.
- **style-1-n5:** "FFT needs seconds" needs a qualifier (for 1-cent resolution by bin spacing alone).
- **style-1-n6:** "similar accuracy" is vague; give the figure.
- **style-1-n7:** Remove puffery words flagged by the reviewer.
- **style-1-n8:** "MIT, compatible with the App Store" — state it as the reason MIT was chosen, not as a guarantee.
- **style-1-n9:** The conditional-import rule is repeated four times; state it once and refer to it.
- **style-1-n10:** Drafting history ("we changed this during drafting") belongs in Alternatives, not the spec body.
- **style-1-n11:** Minor wording fixes flagged inline by the reviewer.
- **style-1-n12:** Drop D: say the match limit must be re-derived, not that it "would need checking".
- **style-1-n13:** Alternative lettering. *See design-1-n11.*

---

## Cross-stage overlap

| This report | Stage 5 (zoom_out_report.md) | Stage 6 (comprehension_report.md) |
| :--- | :--- | :--- |
| design-1-1 | IC-2 | #1 |
| design-1-2 | IC-1 | #3 |
| design-1-3 | IC-5 | #4, #14 |
| design-1-4 | — | #9 |
| design-1-n3 | ZO-3 | #7 |
| design-1-n12 | ZO-1 | #6 |
| style-1-8, design-1-n4 | — | #3 |
| structural-1-3 | — | #17 |
| style-1-9 | ZO-9 | #18 |
| design-1-n1 | — | #11 |
