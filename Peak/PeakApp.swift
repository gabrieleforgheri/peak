import SwiftUI
import SwiftData

@main
struct PeakApp: App {
    @State private var settings: AppSettings
    private let container: ModelContainer

    init() {
        Lang.useEnglishNumbers() // prima di tutto: dopo, la lingua dei numeri è già decisa
        let settings = AppSettings()
        _settings = State(initialValue: settings)
        container = AppStore.sharedContainer()
        // i pulsanti della Live Activity possono svegliare l'app in secondo piano, senza la vista: si registrano qui
        LiveActivityActions.register(container: container, settings: settings)
        Diagnostics.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .tint(settings.accentColor)
                .preferredColorScheme(.dark)
                .task {
                    Insights.shared.configure(container: container, settings: settings)
                    WatchBridge.shared.activate(container: container, settings: settings)
                }
        }
        .modelContainer(container)
    }
}
