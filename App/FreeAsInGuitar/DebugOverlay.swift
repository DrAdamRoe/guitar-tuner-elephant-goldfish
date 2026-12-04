#if DEBUG
  import AVFoundation
  import SwiftUI
  import TunerCore

  /// A small monospaced panel with the values behind the display.
  struct DebugOverlay: View {
    let model: TunerModel
    @State private var exportError: String?

    var body: some View {
      VStack(alignment: .leading, spacing: 2) {
        ForEach(lines, id: \.self) { Text($0) }
        HStack {
          Button("Capture") {
            Task { exportError = await CaptureExporter.export(model: model) }
          }
          Button("Method: \(model.differenceMethod.rawValue)") {
            model.toggleDifferenceMethod()
          }
          if let exportError { Text(exportError).foregroundStyle(.red) }
        }
      }
      .font(.system(size: 10, design: .monospaced))
      .padding(6)
      .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 6))
      .padding(.horizontal)
    }

    private var lines: [String] {
      var out: [String] = []
      if let d = model.lastDelivered {
        let r = d.reading
        if let hz = r.hz, let match = matchString(hz: hz, limit: .infinity) {
          out.append(
            String(format: "%.1f Hz  %+.1f c  ", hz, match.cents) + match.string.name)
        } else {
          out.append("no pitch")
        }
        out.append(
          String(format: "conf %.2f  ", r.confidence)
            + (r.phase == .settled ? "settled" : "rough") + "  pluck \(r.pluckID)")
        out.append(
          "k \(r.debug.subharmonicK)  lag \(r.debug.lag)  rms \(Int(r.debug.rmsDBFS)) dBFS")
        out.append(
          "dropped \(d.droppedChunks)  \(Int(d.sampleRate)) Hz  chunk "
            + (d.chunkIntervalMs.map { String(format: "%.1f ms", $0) } ?? "–"))
      } else {
        out.append("no reading yet")
      }
      out.append(TunerView.modeName(model.state.mode))
      let port = AVAudioSession.sharedInstance().currentRoute.inputs.first?.portName ?? "none"
      out.append("in: \(port)  build \(BuildInfo.tag)")
      return out
    }
  }
#endif
