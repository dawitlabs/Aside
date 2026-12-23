import SwiftUI

@main
struct AsideApp: App {
    @State private var model = AsideApp.makeModel()

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            RootView().environment(model).preferredColorScheme(ScreenCheck.scheme)
            #else
            RootView().environment(model)
            #endif
        }
    }

    private static func makeModel() -> AppModel {
        #if DEBUG
        if let staged = ScreenCheck.model() { return staged }
        #endif
        return AppModel(folder: .applicationSupportDirectory.appending(path: "Aside", directoryHint: .isDirectory), shared: .documentsDirectory)
    }
}
