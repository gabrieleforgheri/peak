import SwiftUI
import SwiftData

@main
struct PeakApp: App {
    @State private var settings: AppSettings
    private let container: ModelContainer

    init() {
        Lang.useEnglishNumbers() // prima di tutto: dopo, la lingua dei numeri è già decisa
        _settings = State(initialValue: AppSettings())
        container = AppStore.sharedContainer()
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
