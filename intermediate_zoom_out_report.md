# Stage 8: Intermediate Zoom Out Review

- **Target:** `docs/designs/freeasinguitar.md`, full file (2474 lines), after the Stage 7 resolution (commit 2850bf2)
- **Reviewer:** `egm-zoom-out`, standard `zoom-out-standard`
- **Context:** `concepts_brief.md`, `zoom_out_report.md` (Stage 5). External citation links were left out, with the author's approval.
- **Verdict:** 0 Blockers, 5 Majors, 8 Nits.

Most Stage 5 findings are resolved. Four of the five Majors were introduced by the Stage 7 revisions:

- the subharmonic rule as written (M1);
- the unguarded listening transitions, made worse by the new audio events (M2);
- the sample rate now being handled in three places (M3);
- a G2 pre-check that the harmonic-rich tone can never pass (M5).

The fifth (M4) asks whether the provisional lock is needed at all.

**Context check:** passes. The objective, the motivation and the root problem are clear (lines 9–107).

**Reuse search:** the repository has no `.swift` or `.sh` files yet, so there is nothing to reuse.

---

## Status of Stage 5 findings

| ID | Status | Evidence |
|---|---|---|
| IC-1 (lock on the least reliable reading) | Resolved, with a residual issue | Provisional and final lock at 576–598. The goal suites run through `Detector` → `reduce` (942–944, 1905–1909, 1914–1919). The residual issue is M4: the highlight can move more than once. |
| IC-2 (only 2× checked) | Partly resolved | The 2/3/4× check is at 409–429 and 1596–1599. Picking the *largest* qualifying k creates a new failure (M1). |
| IC-3 (one limit for two purposes) | Resolved | `guidedFarLimitCents`, Alternative 7, G5 restated. Residual Nit N4. |
| IC-4 (Mac stage started by hand) | Open (deferred to Stage 9) | 1416–1430, 2042–2060. |
| IC-5 (`pluckID` restarts) | Resolved | 391–393, 1611–1613, 1893, 2214, 2358. |
| ZO-1 (duplicate and contradicting plans) | Mostly resolved | All nine contradictions fixed. The new claim that the constants table is the only place values appear is false (N1). |
| ZO-2 (reading throttle) | Resolved | 807–809, 2218–2219. |
| ZO-3 (drop counter outside the stream) | Resolved, with a residual issue | In-band `seq`. Residual issue N2: what `seq` does across a restart is not stated. |
| ZO-4 (committed scenario-WAV pipeline) | Open (deferred) | Also in the **Technical Plan** (899–904), not only the Implementation Plan. `Scenario: Codable` with tuple fields is still not encodable (1755, 1799–1800). The in-memory route is already wired (1481–1482, 2093). |
| ZO-5 (Mac commits the log and BuildInfo) | Open (deferred) | 1402, 1428–1430, 2037–2040, 2060, 2393–2394. |
| ZO-6 (`RingBuffer` "never allocates") | Open (deferred) | 1583 vs 1591–1592; the capture buffer is still separate (796, 2209). |
| ZO-7 (SystemEvent mirror enums) | Resolved | 640–644, 1719–1725. The function that was kept may be unneeded (M3). |
| ZO-8 (release tier in the pre-commit hook) | Open (deferred) | The file-name trigger list is also in the **Technical Plan** (911–914, 934–938). |
| ZO-9 (document upkeep) | Partly resolved | Status and alternative numbering are fixed. File 60 still says "Create, at finalisation" (2427–2430). |

---

## New findings

### M1 (Major): "Largest k" in the subharmonic check reads the 2nd harmonic of D, G, B and high E an octave too low

- **Where:**
  - 412–419, the rule;
  - 1596–1599, `subharmonicCheck` with k = 4, 3, 2;
  - tests at 1871–1877.
- **Issue:** take a reading where YIN stopped at L on a strong 2nd harmonic, so the true period is 2L.
  - A sound that repeats every 2L also repeats every 4L, so the dips at 2L and 4L are both deep. Both beat the dip at L by the margin.
  - "Largest k" then picks 4L, an octave too low.
  - At 48 kHz with a largest lag of 738:

    | String | 4L | Reads as |
    |---|---|---|
    | D3 | 654 | 73.4 Hz |
    | G3 | 490 | 98 Hz |
    | B3 | 389 | 123.5 Hz |
    | E4 | 291 | 164.8 Hz |

  - Each of these is about 200 cents from any string. Auto mode shows "unclear", which fails G3. Guided mode shows "not this string" for the string being tuned.
- **Why it matters:** this rule brings back the octave-too-low error that YIN's first-dip rule exists to prevent. It breaks G3 for four of the six strings whenever the 2nd harmonic dominates, which is the phone-mic case named in Problem 1.
- **Suggestion:**
  - Pick the *smallest* qualifying k, move to k·L, and repeat from there until nothing qualifies:
    - E2 read at E4 goes 145.6 → 291 → 582;
    - D3 read at D4 goes 163.5 → 327 and stops.
  - Add YIN tests for D3, G3, B3 and E4 with the 2nd harmonic strongest.
  - Look for the dip within ±1–2 samples of k·L instead of at the exact index.
  - State why this order was chosen.

### M2 (Major): Listening transitions ignore the current listening state

- **Where:** 624–636, the "Both modes" rules; CUJ 1; CUJ 6; the Battery NFR (1316).
- **Issue:**
  - `foregrounded`, `interruptionEnded(true)` and `resumeTapped` set `.listening` and start audio from any state, including `.permissionDenied` and `.permissionUnknown`.
  - Concrete path:
    1. Permission is denied.
    2. The author taps "Open Settings", which sends `backgrounded`.
    3. They return without granting permission.
    4. `foregrounded` starts the engine. The permission-denied screen is lost.
  - `engineConfigurationChanged` and `mediaServicesReset` restart audio unconditionally, including while paused or in the background.
  - `interruptionEnded(true)` while the app is in the background also starts audio there.
- **Why it matters:** this is a gap in the one function G7 says holds all the logic. `ReduceTests` has no rows that cross listening states.
- **Suggestion:**
  - Add guards: pause events act only from `.listening`; resume events act only from `.paused`; engine-restart events act only from `.listening`.
  - Or make `foregrounded` behave like `appLaunched`: it re-requests permission, which also handles a grant made in Settings.
  - Add the cross-state rows to `ReduceTests`.

### M3 (Major): Sample-rate changes are handled three ways

- **Where:** 389–390, 569, 634–644, 762–764, 794–795, 1719–1725, 2163–2164, 2213–2214.
- **Issue:** a rate change is now handled by three paths:
  1. Route change → `sampleRateEvent` → `sampleRateChanged` → `resetDetector`, through the main actor.
  2. `engineConfigurationChanged` → restart. This reinstalls the tap at the new format.
  3. `AnalysisActor` recreates the detector when a chunk arrives at a new rate, in order with the audio.

  Path 3 covers the detector and path 2 covers the engine. Path 1's reset also reaches the actor out of order with the chunks, which is the flaw ZO-3 removed for drops.
- **Suggestion:** remove the route-change observation, `sampleRateChanged`, `sampleRateEvent` and `SampleRate.swift`. If the overlay's input-port field needs route changes, observe them there only.

### M4 (Major): The provisional lock may not be worth its cost

- **Where:** 99–101, 243–247, 576–598, 831–833, 1073–1084, 1282, 1319–1320, 1692, 2251–2252, 2297.
- **Issue:**
  - The provisional lock costs:
    - an `isFinal` flag;
    - two highlight styles;
    - a three-branch rule;
    - two alternatives;
    - a risk row.

    It knowingly shows the wrong string and direction for about 250 ms.
  - The text says the highlight "can change once". But step 2's third bullet lets a rough reading more than 190 cents away release and re-match the lock, so it can move several times during an attack glide.
  - **Not considered:** during the rough period, show only a greyed needle or "listening", with no string, and lock once on the first settled reading. Alternative 9, waiting for N agreeing readings, is a different option.
  - No goal or CUJ requires the string label within 250 ms. The in-tune mark already waits for a settled reading.
- **Suggestion:**
  - Either adopt "lock on the first settled reading only", which removes `isFinal` and the outline style, or record it as a rejected alternative with a reason.
  - If the provisional lock stays, correct the "once" claims.

### M5 (Major): The G2 pre-check can't pass for the harmonic-rich tone

- **Where:** 127–131, 1287, 2415–2418; the tone definition at 1758–1760 and 1808–1810; `tuner-trace` at 905–907 and 1823–1826.
- **Issue:**
  - The harmonic-rich tone is `Pluck.phoneLike`. Its fundamental is 15 dB below the 2nd and 3rd harmonics by design, so "the tone's own frequency must be the strongest component" never holds for it.
  - `tuner-trace` prints detector frames, not a spectrum, so it can't report which component is strongest.
  - Requiring k = 1 lets the detector decide whether the detector's test counts, which is circular.
- **Suggestion:**
  - Check the playback, not the detector. For example, give `tuner-trace` an option that reports the level at the target frequency against the noise floor (one Goertzel bin), and require a stated margin.
  - Or apply the pre-check to the sine tones only.

### N1 (Nit): "The table is the only place the starting values are listed" is false

- **Issue:** the values are repeated at 437–448, 507–510, 264–265, 470, 546, 2263, 1858 and 1954–1955.
- **Tunables missing from the table:**
  - the 50 ms onset lookback;
  - the 5 s capture length;
  - the 40 and 80 pt swipe distances;
  - the 1024-sample chunk request.
- **Suggestion:** use constant names in prose, or soften the claim. Add `onsetLookbackSeconds` to the table.

### N2 (Nit): What `seq` does across a stop and start, and on the first chunk, is not stated

- **Issue:** if `seq` restarts at 0 on `start()`, every resume counts as a drop.
- **Suggestion:** state that `seq` never restarts for the life of the source, and that the first chunk after `reset()` sets the baseline.

### N3 (Nit): `confidenceFloor` can never fire

- **Issue:** confidence = 1 − the normalised dip at the chosen lag. A lag is only chosen below `yinThreshold` (0.15), so confidence is always above 0.85, which is above the 0.8 floor.
- **Suggestion:** remove `confidenceFloor`, or explain how it interacts with `yinThreshold`.

### N4 (Nit): The upper bound on the far limit is not stated or tested

- **Issue:** the far hints stay safe only while `guidedFarLimitCents` is below 1200 − 180 = 1020 cents. Above that, a correct string read at its octave would say "far above, loosen".
- **Suggestion:** state the bound, and add `guidedFarLimitCents < 1200 − 180` to `ConstantsTests`.

### N5 (Nit): `mediaServicesReset` is either incomplete or not needed

- **Issue:** after a media-services reset, Apple's guidance is to recreate the audio objects. A restart on the existing engine is likely to fail.
- **Suggestion:** have `start()` recreate the `AVAudioEngine` in this case, or drop the event and rely on relaunching the app.

### N6 (Nit): `scenePhase` and the idle timer each have two owners

- **Issue:**
  - `scenePhase` is claimed by `TunerView` (857–858) and by the App file (2114).
  - The idle timer is claimed by `TunerView` (856) and by `TunerModel` (2129–2130).
- **Suggestion:** name one owner for each.

### N7 (Nit): Review-process IDs appear in the alternatives

- **Issue:** 1061–1062 and 1073 cite "Stage 5 IC-3" and "Stage 7".
- **Suggestion:** give the reason itself, or say "rejected in design review".

### N8 (Nit): Sentence order in Problem 1

- **Issue:** the "Milestone 4 checks this" sentence (71–72) was inserted before "A naive detector then…", so "then" now refers to the wrong sentence.
- **Suggestion:** move the milestone sentence to the end of the item.

---

## Checked, no finding

- **Scope:** the revisions did not widen it beyond the Goals and Non-Goals. The new Risks & Mitigations section is proportionate.
- **Far hints:** these and the second limit are justified by the new-string case in CUJ 3.
- **Audio failure events:** `engineConfigurationChanged` and `audioStartFailed`, with "paused — tap to resume", are justified. The problems are the missing guards (M2) and `mediaServicesReset` (N5).
- **Throttle and drops:** removing the throttle, and detecting drops through `seq`, are both sound.
- **Alternatives:** the numbering and cross-references are correct.
