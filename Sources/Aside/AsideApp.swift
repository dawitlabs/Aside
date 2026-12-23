import SwiftUI

@main
struct AsideApp: App {
    @State private var model = AsideApp.makeModel()

    var body: some Scene {
        WindowGroup { RootView().environment(model) }
    }

    private static func makeModel() -> AppModel {
        #if DEBUG
        if let staged = ScreenCheck.model() { return staged }
        #endif
        return AppModel(folder: .applicationSupportDirectory.appending(path: "Aside", directoryHint: .isDirectory))
    }
}
