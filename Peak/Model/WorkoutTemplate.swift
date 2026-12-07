import Foundation
import SwiftData

/// Una scheda: nome e righe in ordine. Le righe stanno in un JSON (come `Workout.focusRaw`):
/// niente seconda tabella e il documento sincronizzato è lo stesso testo.
@Model
final class WorkoutTemplate {
    var uuid: UUID = UUID()
    var name: String = ""
    var itemsRaw: String = ""
    var sortIndex: Int = 0
    var createdAt: Date = Date()
    /// Nascosta agli amici.
    var isHidden: Bool = false
    /// Icona del giorno (nome di `TemplateIcon`); vuoto = dedotta dal nome.
    var iconRaw: String = ""
    /// uuid della scheda che lo contiene; vuoto = fuori da ogni scheda (si adotta in «La mia scheda»).
    var programRaw: String = ""
    /// Giorno fisso della settimana, 0 = lunedì … 6 = domenica; −1 = nessuno.
    var weekday: Int = -1

    init(name: String, items: [TemplateItem] = [], sortIndex: Int = 0) {
        self.uuid = UUID()
        self.name = name
        self.sortIndex = sortIndex
        self.itemsRaw = TemplateItems.encode(items)
    }

    var items: [TemplateItem] {
        get { TemplateItems.decode(itemsRaw) }
        set { itemsRaw = TemplateItems.encode(newValue) }
    }
}

/// La scheda generale: un contenitore di giorni (`WorkoutTemplate`). Con `useDays` ogni giorno può avere un giorno fisso della settimana.
@Model
final class WorkoutProgram {
    var uuid: UUID = UUID()
    var name: String = ""
    var sortIndex: Int = 0
    var createdAt: Date = Date()
    var useDays: Bool = false

    init(name: String, sortIndex: Int = 0) {
        self.uuid = UUID()
        self.name = name
        self.sortIndex = sortIndex
    }

    /// Stesso uuid del web (`DEFAULT_PROGRAM` in actions.ts): «La mia scheda» è la stessa su ogni dispositivo.
    static let defaultUUID = UUID(uuidString: "00000000-0000-4000-8000-5045414B0001")!
}

// Le righe di scheda (`TemplateItem`, `PlanRow`), le loro conversioni e il piano (`Plan`) stanno in PlanItems.swift: sono la
// parte pura, che `scripts/check_records` compila senza SwiftData.

extension Plan {
    /// «2/4 serie · 8–10 rip · 60 kg»: solo i campi compilati; senza peso scritto, l'ultimo usato.
    static func targetLine(_ item: TemplateItem, done: Int, lastKilograms: Double?, settings: AppSettings) -> String {
        var parts: [String] = []
        if item.sets > 0 { parts.append("\(done)/\(item.sets) serie") }
        if item.repsMax > 0 {
            parts.append(item.repsMin == item.repsMax ? "\(item.repsMax) rip" : "\(item.repsMin)–\(item.repsMax) rip")
        }
        if let weight = item.weight { parts.append(Fmt.weight(weight, unit: settings.unit)) }
        else if let last = lastKilograms { parts.append("ultimo \(Fmt.weight(last, unit: settings.unit))") }
        return parts.joined(separator: " · ")
    }
}
