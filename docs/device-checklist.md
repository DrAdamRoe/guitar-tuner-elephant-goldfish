# Device checklist

The manual Mac and iPhone checks: what the automated tests can't reach (the
microphone, the audio session, real playing), and the acceptance procedure.
The design is in [designs/freeasinguitar.md](designs/freeasinguitar.md); the
workflow is its section "Linux → Mac → iPhone workflow".

## Once per clone: create the Xcode project

The project is not committed (design doc, Alternative 34), so every clone
or fork does this once.

Follow entry 41 of the design doc, with one change to step 1: `App/`
already exists, because the agent has written the Swift files into it.

1.  In Xcode 27.2, open the welcome window (Window → Welcome to Xcode) and
    choose **Choose Template** at the bottom of the list, then the **iOS**
    tab (not Multiplatform) → App. (File → New → App makes an untitled
    project without the options.) Use the settings in entry 41 step 1, but
    save it **outside** the repository (for example in `~/tmp/`). Untick
    "Create Git repository" if you can; if you forget, it doesn't matter,
    because that folder is left behind. The project file is
    `project.xcproj` (Xcode 27.2's JSON format), not `project.pbxproj`.
2.  Close Xcode. From the new project folder, move into the repository:
    *   `FreeAsInGuitar.xcodeproj` → `App/FreeAsInGuitar.xcodeproj`;
    *   `FreeAsInGuitar/Assets.xcassets` → `App/FreeAsInGuitar/Assets.xcassets`.

    Don't copy the template's `ContentView.swift`, `FreeAsInGuitarApp.swift`
    or the placeholder test files: the repository has the replacements
    (`FreeAsInGuitarApp.swift`, `TunerView.swift`, `PipelineTests.swift`).
    If the template made `FreeAsInGuitarUITests/`, create an empty
    `App/FreeAsInGuitarUITests/` so the synchronized group finds its folder;
    the UI tests come in milestone 5.
3.  Open `App/FreeAsInGuitar.xcodeproj`. The three folders are synchronized
    groups, so Xcode picks up the files already there.
4.  Carry on with entry 41 steps 2–9.
5.  Run `scripts/mac-check.sh`. It writes `debug-captures/mac-check.log`.
    Commit only
    `App/FreeAsInGuitar/Assets.xcassets/` (the project folder is
    git-ignored). Copy the log and the project file to the VM, so the agent
    can check them:

    ```sh
    gcloud compute scp debug-captures/mac-check.log App/FreeAsInGuitar.xcodeproj/project.xcproj \
      <user>@<instance>:~/from-mac/ --zone <zone>
    ```

    `<user>` is your username on the VM. `gcloud compute instances list`
    shows the instance name and its zone.

## Mac stage (each change)

- [ ] `scripts/mac-check.sh` passes (package tests, iOS compile, Simulator
      integration tests); the log is copied to the VM with `gcloud compute
      scp` (see step 5 above).
- [ ] From milestone 5, before each tagged install: `scripts/mac-check.sh
      --ui` passes.
- [ ] If the Simulator tests fail to link with "Undefined symbols" naming
      a function the source no longer has (seen in milestone 3 after a
      `TunerCore` signature changed), the build reused old files. Run
      `scripts/mac-check.sh --clean`, which builds into a new, temporary
      folder. Before the next run on the phone, also clean Xcode's own build
      folder: Product → Clean Build Folder (⇧⌘K).
- [ ] First run only: the log has no duplicate-symbol warnings (`TunerCore`
      is linked by both the app and the test target). If it has, see entry
      41 step 6.
- [ ] From milestone 5: every `#Preview` renders.
- [ ] Milestone 3, before the first install: run on the Mac and in the
      Simulator (next section). Optional after that.

## Milestone 3: run on the Mac and in the Simulator (before the first install)

This catches crashes, a missing permission text or a broken capture before
the phone. Readings on the Mac are not evidence of accuracy (design doc,
NG9): its microphone and audio path aren't the phone's.

1.  In Xcode, choose the **FreeAsInGuitar** scheme. In the destination menu
    next to it, choose **My Mac (Designed for iPhone)**. Press ⌘R.
    If it is listed under "Incompatible" as "My Mac (mismatched
    platform)", add **Mac (Designed for iPhone)** under the app target's
    General → Supported Destinations (a project made from the
    Multiplatform template lacks it).
2.  Allow microphone access when macOS asks.
3.  Check:
    - [ ] the minimal screen appears (string, Hz, cents, state);
    - [ ] playing a string near the Mac changes the readings;
    - [ ] the debug overlay updates;
    - [ ] "Capture" opens the share sheet with a WAV and a JSON note.
4.  Stop (⌘.), choose an iPhone Simulator (for example iPhone 18 Pro) as
    the destination, and repeat. The Simulator uses the Mac's microphone;
    macOS may ask again for Simulator.

If the app crashes or a check fails, send the Xcode console output (the
bottom pane, ⇧⌘C) to the agent, with any personal paths removed.

## First install

- [ ] Check that the phone still runs iOS 27.2.1 and the Mac Xcode 27.2. If
      either changed, check that Xcode supports the phone's iOS first.
- [ ] Connect the phone by cable, unlock it and trust the Mac. Choose it in
      Xcode's destination menu (Xcode 27.2 has no Window → Devices and
      Simulators). Keep it unlocked while Xcode shows "iPhone needs to be
      unlocked…" and then "Copying OS library" (several minutes, once). If
      the unlock message stays, quit and reopen Xcode with the phone
      connected and unlocked.
- [ ] Developer Mode on (Settings → Privacy & Security; the phone reboots).
- [ ] Trust the developer certificate (Settings → General → VPN & Device
      Management → your Apple ID → Trust). The entry appears only after the
      first install, which stops at "Untrusted Developer". This may need
      Wi-Fi.
- [ ] Wireless debugging on, if wanted.
- [ ] Free account limits: each install lasts 7 days.
- [ ] If a reinstall hangs (Xcode stays on "Debugging on iPhone" and the
      app icon on the phone stays on "Installing"): stop Xcode (⌘.), remove
      the stalled app on the phone (touch and hold the icon → Remove App),
      then run again. Stopping, reconnecting the cable and restarting Xcode
      did not help (milestone 3). After the app is removed, the microphone
      prompt appears again.

## Milestone 3: speed check

In milestone 3 the detector had two difference methods, `fft` and `direct`
(the original sum, about 3 times the work), and the check ran once with
each. Both passed; only `fft` is kept (design doc, Alternative 36). The
results stay here for reference.

On the Mac: `swift run -c release tuner-trace --bench` prints the timing
for 10 s of audio.

| Machine | fft | direct |
|---|---|---|
| Linux VM (e2-medium) | 0.22 s | 0.73 s |
| Mac (Apple silicon, Xcode 27.2) | 0.060 s | 0.169 s |

| Phone, 30 s ringing string (`device-20261207-2`) | fft | direct |
|---|---|---|
| iPhone 15, iOS 27.2.1: dropped / chunk interval | 0 / 100 ms steady | 0 / 100 ms steady |

In the Debug build on the phone, let one string ring for 30 s. Pass if:

- [ ] the overlay's dropped chunks stay at 0;
- [ ] the chunk interval stays within ±10 % of its median;
- [ ] `TunerCore` is compiled with `-O`: run `scripts/check-core-optimised.sh`
      on the Mac (it prints PASSED or FAILED).

This confirms `TunerCore` is optimised in Debug. If it fails, switch to
Alternative 30 of the design doc. The chunk interval was 100 ms on the
iPhone 15 (design doc, Q1: accepted for now).

Also for milestone 3: the minimal screen shows Hz, cents and the nearest
string; the overlay updates; "Capture" opens the share sheet with a WAV and
a JSON note. AirDrop a capture to the Mac, save it in `debug-captures/`
(git-ignored: the repository is public) and copy it to the VM, so the agent
can replay it with `tuner-trace`:

```sh
gcloud compute scp debug-captures/capture-* <user>@<instance>:~/from-mac/ --zone <zone>
```

## Each tagged install (a Debug build, run from Xcode)

Run `scripts/tag-device-build.sh` first.

- [ ] Deny the mic permission, then allow it.
- [ ] Take a call in the middle of tuning, and decline one.
- [ ] If the app is left on "Paused — tap to resume", a tap resumes it.
- [ ] Connect and disconnect AirPods and wired headphones; the app keeps
      listening on the built-in mic afterwards.
- [ ] Send the app to the background and bring it back.
- [ ] The expiry countdown is shown (from milestone 5).
- [ ] Record the overlay's chunk interval in the install notes.

## G2 procedure (accuracy on known tones)

1.  On the Mac: `scripts/play-g2-tones.sh`. It writes the twelve tones
    into `debug-captures/tones/` the first time, then plays them one at a
    time, waiting for Return before each.
2.  For each of the six targets, sine and pluck:
    1.  Play it through the Mac's built-in speakers at 100 % system
        volume, about 30 cm from the phone.
    2.  Before its trials, take a debug capture of it and run `tuner-trace
        --level <target Hz> <capture.wav>` on the VM. At least one of the
        first three harmonics must be 20 dB or more above the noise floor.
        A tone that fails is "not tested"; G2 is not passed while any tone
        is untested.
    3.  5 trials, recording the last settled reading of each.
3.  Pass: every recorded reading shows the right string, within ±2 cents.

In milestone 4 one capture per tone is enough: the agent replays each with
`tuner-trace --level` (the 20 dB check) and `tuner-trace` (the readings),
and retunes the detector constants from them. The 5 recorded trials per
tone are milestone 6. Copy the captures with `gcloud compute scp
debug-captures/capture-* <user>@<instance>:~/from-mac/ --zone <zone>`.

## G1 log

A dated line per tuning over 7 days, with the result of the 5th-fret unison
checks (4th fret on G) and the final low E 5th-fret harmonic against open
high E.

| Date | Unisons | Harmonic check | Notes |
|---|---|---|---|
