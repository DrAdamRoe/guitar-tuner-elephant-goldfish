An app to tune a guitar with an iOS app. This is of course just an itch to strach to replace enshittified apps that do the same job, but it's also to keep learning how to code with agents. This time, I'll try Google's [Elephant-Goldfish Model](https://egm.dev/).

# FreeAsInGuitar

A personal iPhone guitar tuner for standard tuning (E2 A2 D3 G3 B3 E4, A4 = 440 Hz). No ads, no account, no network.

*   **Auto mode** (the default): pluck any string. The tuner works out which string it is and shows a needle in cents.
*   **Manual mode** (the broken-string button): for a new string or a badly detuned guitar. You go string by string from low E, and the tuner says "far below, tighten", "tune up", or "not this string" instead of guessing.

The full design, including goals, the pitch detector and the build plan, is in [docs/designs/freeasinguitar.md](docs/designs/freeasinguitar.md). It is the single source of truth. `design_draft.md` and the `*_report.md` files are the history of the design review and are out of date.

**Status:** milestone 3 of 6 (first iPhone build). The app's Swift files, a minimal screen with a debug overlay and capture, and the Simulator integration tests are written but not yet compiled: the Xcode project is created on the Mac (see [docs/device-checklist.md](docs/device-checklist.md)).

## Repository layout

| Path | What it is |
|---|---|
| `Package.swift` | SwiftPM package. Builds on Linux and in Xcode. |
| `Sources/TunerCore/` | The pitch detector, string matching and the app's state logic. Pure Swift with no Foundation; the only import is the C math library, in `Math.swift`. The iOS app links only this. |
| `Sources/TunerTestSupport/` | Test signals, WAV reading and writing, scenarios. Used by the tests and tools, never shipped. |
| `Sources/tuner-synth/`, `Sources/tuner-trace/` | Command-line tools: `tuner-synth` makes test tones and the UI-test clips; `tuner-trace` replays a WAV through the detector, or measures harmonic levels (`--level`). |
| `Tests/TunerCoreTests/` | swift-testing tests. |
| `scripts/` | Test, check and hook scripts. |
| `App/` | The Xcode project for the iOS app (from milestone 3). |
| `docs/` | Design doc, and the device checklist (from milestone 3). |

## Running the tests

On Linux (Swift 6.4.2, which the scripts find at `~/.local/share/swift-6.4.2` if it is there) or on a Mac with Xcode 27.2:

```sh
scripts/install-hooks.sh     # once per machine
scripts/test.sh              # fast tier: a few seconds
scripts/test.sh --full       # full tier: release build, every test
```

Test tiers:

*   **Fast:** runs on every commit, through the `pre-commit` hook. The hook also runs `scripts/check-core-imports.sh` and `swift format lint`. Format first with `swift format format -i -r Sources Tests Package.swift`.
*   **Full:** the slow goal suites and the performance test. They run only when `TUNER_FULL=1`, which `--full` sets. The `pre-push` hook runs this tier when the core, the test support, the tests or `Package.swift` change.

On the Mac, `scripts/mac-check.sh` (from milestone 3) also compiles the iOS app and runs the Simulator tests. See the design doc's "Linux → Mac → iPhone workflow".

## The iOS app (from milestone 3)

The Xcode project is created once by hand on the Mac, following entry 41 of the design doc's implementation plan. Builds go on the iPhone with free signing (a Personal Team), so each install lasts 7 days; the app shows the days left. The design doc's device checklist covers installing and testing on the phone.

## Licence

MIT; see [LICENSE](LICENSE). Third-party code, if any is ever adapted, is listed in [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES).
