import AppFeature
import SwiftUI

/// Entry point for iPhone and iPad. The UI lives in the `AppFeature` module (ios/Modules); this
/// target supplies the live mobile-core engine (``LiveEngineClient``), the only code that links
/// the binary.
@main
struct SpectraApp: App {
    @State private var model = AppModel(engine: LiveEngineClient.make(), probe: AppEnvironment.probe())

    var body: some Scene {
        WindowGroup {
            AppView(model: model)
        }
    }
}
