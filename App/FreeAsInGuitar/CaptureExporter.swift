#if DEBUG
  import AVFoundation
  import TunerCore
  import UIKit

  /// Exports the last 5 s of audio and a JSON note through the share sheet,
  /// for replay with `tuner-trace` on the VM.
  enum CaptureExporter {
    /// Returns an error message, or nil on success.
    static func export(model: TunerModel) async -> String? {
      let (samples, sampleRate) = await model.captureSnapshot()
      guard !samples.isEmpty, sampleRate > 0 else { return "nothing captured yet" }

      let stamp = ISO8601DateFormatter().string(from: Date())
        .replacingOccurrences(of: ":", with: "-")
      let dir = FileManager.default.temporaryDirectory
      let wav = dir.appendingPathComponent("capture-\(stamp).wav")
      let note = dir.appendingPathComponent("capture-\(stamp).json")
      do {
        try writeWAV(samples, sampleRate: sampleRate, to: wav)
        try JSONSerialization.data(
          withJSONObject: noteFields(model: model, sampleRate: sampleRate),
          options: [.prettyPrinted, .sortedKeys]
        ).write(to: note)
      } catch {
        return "capture failed: \(error.localizedDescription)"
      }
      present([wav, note])
      return nil
    }

    /// Mono float32 WAV. The `AVAudioFile` is released when this returns,
    /// which flushes it (iOS 17 has no `close()`).
    private static func writeWAV(_ samples: [Float], sampleRate: Double, to url: URL) throws {
      let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: sampleRate,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 32,
        AVLinearPCMIsFloatKey: true,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false,
      ]
      let file = try AVAudioFile(
        forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32,
        interleaved: false)
      guard
        let buffer = AVAudioPCMBuffer(
          pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(samples.count)),
        let channel = buffer.floatChannelData?[0]
      else { throw CocoaError(.fileWriteUnknown) }
      samples.withUnsafeBufferPointer { src in
        channel.update(from: src.baseAddress!, count: samples.count)
      }
      buffer.frameLength = AVAudioFrameCount(samples.count)
      try file.write(from: buffer)
    }

    private static func noteFields(model: TunerModel, sampleRate: Double) -> [String: Any] {
      let mode: String
      let string: String
      switch model.state.mode {
      case .auto(let lock):
        mode = "auto"
        string = lock?.string.name ?? "none"
      case .manual(let index):
        mode = "manual"
        string = Tuning.standard[index].name
      }
      let route = AVAudioSession.sharedInstance().currentRoute.inputs
        .map { "\($0.portType.rawValue):\($0.portName)" }
      return [
        "mode": mode,
        "string": string,
        "device": machineID(),
        "iOS": UIDevice.current.systemVersion,
        "sampleRate": sampleRate,
        "route": route,
        "build": BuildInfo.tag,
        "differenceMethod": model.differenceMethod.rawValue,
      ]
    }

    /// The hardware model, such as "iPhone16,1".
    private static func machineID() -> String {
      var info = utsname()
      uname(&info)
      return withUnsafeBytes(of: &info.machine) { bytes in
        String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
      }
    }

    private static func present(_ items: [URL]) {
      let root = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
        .first(where: \.isKeyWindow)?.rootViewController
      guard var top = root else { return }
      while let presented = top.presentedViewController { top = presented }
      let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
      sheet.popoverPresentationController?.sourceView = top.view
      top.present(sheet, animated: true)
    }
  }
#endif
