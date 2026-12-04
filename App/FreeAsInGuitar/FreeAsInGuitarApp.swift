import SwiftUI
import TunerCore

/// Forwards system events from the audio source to the model. Breaks the
/// cycle: the source needs this callback when it is created, and the model
/// needs the source.
@MainActor final class EventForwarder {
  weak var model: TunerModel?
  func send(_ e: Event) { model?.send(e) }
}

/// The objects the running app is built from, created once.
@MainActor final class AppObjects {
  let model: TunerModel
  private let forwarder: EventForwarder

  init() {
    let forwarder = EventForwarder()
    let source = makeAudioSource(
      arguments: CommandLine.arguments, onSystemEvent: { forwarder.send($0) })
    let model = TunerModel(source: source, analysis: AnalysisActor())
    forwarder.model = model
    self.forwarder = forwarder
    self.model = model
    model.start()
    model.send(.appLaunched)
  }
}

@main
struct FreeAsInGuitarApp: App {
  /// Hosted unit tests and previews build their own state: no audio, no
  /// model, no `appLaunched`.
  private static let isTestOrPreview: Bool = {
    let env = ProcessInfo.processInfo.environment
    return env["XCTestConfigurationFilePath"] != nil
      || env["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
  }()

  @State private var objects: AppObjects? =
    FreeAsInGuitarApp.isTestOrPreview ? nil : AppObjects()
  @State private var sawFirstActive = false
  @Environment(\.scenePhase) private var scenePhase

  var body: some Scene {
    WindowGroup {
      if let objects {
        TunerScreen(model: objects.model)
          .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
              // The first `.active` is the launch, which `appLaunched` covers.
              if sawFirstActive {
                objects.model.send(.foregrounded)
              } else {
                sawFirstActive = true
              }
            case .background:
              objects.model.send(.backgrounded)
            default:
              break
            }
          }
      } else {
        Color.clear
      }
    }
  }
}
