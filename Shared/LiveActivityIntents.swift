import AppIntents
import Foundation

/// I pulsanti della Live Activity (HEVY 8.1). Il sistema li esegue nel processo dell'app (`LiveActivityIntent`), anche se è in secondo
/// piano: lì `LiveActions.perform` lo imposta `LiveActivityActions.register` all'avvio. Nell'estensione resta `nil` e non serve.
enum LiveAction: Sendable {
    case shiftRest(Int)
    case skipRest
    case completeSet
}

@MainActor
enum LiveActions {
    static var perform: ((LiveAction) -> Void)?
}

/// −15 s / +15 s sul recupero; 0 = salta.
struct RestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Recupero"
    @Parameter(title: "Secondi") var seconds: Int

    init() {}
    init(seconds: Int) { self.seconds = seconds }

    @MainActor
    func perform() async throws -> some IntentResult {
        LiveActions.perform?(seconds == 0 ? .skipRest : .shiftRest(seconds))
        return .result()
    }
}

/// Spunta la serie prevista mostrata nella Live Activity, con il peso e le ripetizioni scritti lì.
struct CompleteSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Serie fatta"

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        LiveActions.perform?(.completeSet)
        return .result()
    }
}
