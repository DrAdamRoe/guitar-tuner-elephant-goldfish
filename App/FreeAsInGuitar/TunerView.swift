import SwiftUI
import TunerCore

/// Passes the model's state and `send` to `TunerView`. In debug builds it
/// adds the overlay and the hidden button that plays the next test file.
struct TunerScreen: View {
  let model: TunerModel

  var body: some View {
    TunerView(state: model.state, lastHz: model.lastHz, send: { model.send($0) })
      #if DEBUG
        .overlay(alignment: .top) {
          DebugOverlay(model: model)
        }
        .overlay(alignment: .bottomTrailing) {
          // Not `.hidden()` or `.opacity(0)`: those drop out of the
          // accessibility tree, and UI tests couldn't tap it.
          Button("Next audio") {
            (model.source as? FileAudioSource)?.playNextFile()
          }
          .frame(width: 1, height: 1)
          .opacity(0.01)
          .accessibilityIdentifier("debugNextAudio")
        }
      #endif
  }
}

/// The screen, drawn only from `state`. Milestone 3's minimal screen: plain
/// text. Milestone 5 replaces it with the full screen (design doc, entry 48).
struct TunerView: View {
  let state: TunerState
  /// The last pitched reading's frequency, for the minimal screen.
  let lastHz: Double?
  let send: (Event) -> Void

  var body: some View {
    VStack(spacing: 16) {
      switch state.listening {
      case .permissionUnknown:
        Text("Waiting for the microphone…")
      case .permissionDenied:
        Text("Mic permissions needed")
        Button("Open Settings") { send(.openSettingsTapped) }
      case .paused:
        Button("Paused — tap to resume") { send(.resumeTapped) }
          .accessibilityIdentifier("resumeButton")
      case .listening:
        listening
      }
    }
    .font(.title2.monospacedDigit())
    .padding()
  }

  @ViewBuilder private var listening: some View {
    if let lastHz, let match = matchString(hz: lastHz, limit: .infinity) {
      Text(match.string.label).font(.largeTitle)
      Text(String(format: "%.1f Hz", lastHz))
      Text(String(format: "%+.0f cents", match.cents))
    } else {
      Text("–").font(.largeTitle)
      Text("– Hz")
      Text("– cents")
    }
    Text(Self.caseName(state.display))
      .foregroundStyle(.secondary)
      .accessibilityIdentifier("readout")
    Text(Self.modeName(state.mode))
      .font(.footnote)
      .foregroundStyle(.secondary)
  }

  static func caseName(_ display: Display) -> String {
    switch display {
    case .needle(let s, let c, let inTune, let settled):
      "needle \(s.name) \(String(format: "%+.1f", c))\(inTune ? " in tune" : "")"
        + (settled ? "" : " (rough)")
    case .tuneUp(let s): "tuneUp \(s.name)"
    case .tuneDown(let s): "tuneDown \(s.name)"
    case .farBelow(let s): "farBelow \(s.name)"
    case .farAbove(let s): "farAbove \(s.name)"
    case .notThisString(let s): "notThisString \(s.name)"
    case .unclear: "unclear"
    case .settling: "settling"
    case .waiting: "waiting"
    case .noSignal: "noSignal"
    }
  }

  static func modeName(_ mode: Mode) -> String {
    switch mode {
    case .auto(let lock): "auto" + (lock.map { ", locked \($0.string.name)" } ?? "")
    case .manual(let index): "manual, \(Tuning.standard[index].name)"
    }
  }
}
