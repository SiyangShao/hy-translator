import SwiftUI

@main
struct HyTranslatorApp: App {
    @StateObject private var controller: ServerController

    init() {
        let initial = AppSettingsStore.load()
        _controller = StateObject(wrappedValue: ServerController(initialSettings: initial))
    }

    var body: some Scene {
        Window("HY Translator", id: "main") {
            ContentView()
                .environmentObject(controller)
                .onAppear {
                    controller.applyAndStart(controller.activeSettings)
                }
        }
        .windowResizability(.contentMinSize)
    }
}
