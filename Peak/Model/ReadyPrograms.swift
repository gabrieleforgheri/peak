import Foundation

// I programmi pronti (`common/programs.json`, copiato nell'app) e come un loro giorno diventa una scheda. Gemello di
// `common/programs.ts`, provato su `common/fixtures/programs-save.json`. Un programma non contiene pesi: li sceglie chi lo salva.

/// Gli attrezzi: del catalogo, degli esercizi personalizzati e delle risposte all'allenatore: stessa lista di `EQUIPMENT` in common/docs.ts.
enum Equipment {
    static let all = ["barbell", "dumbbell", "kettlebell", "machine", "cable", "smith", "plates", "bodyweight", "band", "cardio", "other"]
}

struct ProgramRow: Codable, Hashable {
    var type: PlanRowType
    var repsMin: Int
    var repsMax: Int
    var seconds: Int?
    var distance: Double?
}

struct ProgramItem: Codable, Hashable {
    struct Note: Codable, Hashable { var it: String; var en: String; var es: String? }
    /// Id del catalogo.
    var catalog: String
    var rows: [ProgramRow]
    /// Recupero in secondi; assente = quello generale; 0 = timer spento.
    var rest: Int?
    /// Le voci con lo stesso numero, nello stesso giorno, sono un superset.
    var superset: Int?
    var note: Note?
}

struct ProgramDay: Codable, Hashable {
    var it: String
    var en: String
    var es: String?
    var icon: String?
    var items: [ProgramItem]
}

struct ReadyProgram: Codable, Hashable, Identifiable {
    struct Text: Codable, Hashable { var name: String; var description: String }
    /// Slug, per sempre lo stesso.
    var id: String
    var it: Text
    var en: Text
    /// Senza spagnolo vale l'inglese.
    var es: Text?
    var level: String
    var goal: String
    var equipment: String
    var category: [String]
    var daysPerWeek: Int
    var days: [ProgramDay]
}

enum ReadyPrograms {
    static let levels = ["beginner", "intermediate", "advanced"]
    static let goals = ["strength", "muscle", "fitness"]
    static let equipment = ["gym", "dumbbell", "bodyweight", "band"]
    static let categories = ["home", "travel", "dumbbell", "band", "bodyweight", "cardio", "gym"]

    /// I programmi copiati nell'app (`common/programs.json`, risorsa del bundle).
    static let bundled: [ReadyProgram] = Bundle.main.url(forResource: "programs", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode([ReadyProgram].self, from: $0) } ?? []

    /// Il cardio che si fa anche senza palestra.
    static let outdoorCardio: Set<String> = ["jump-rope", "outdoor-run", "walk", "cycling"]

    /// Si misura a tempo? (ogni riga ha `seconds`)
    static func isTimed(_ measure: Measure) -> Bool { [.duration, .durationWeight, .distanceDuration].contains(measure) }

    /// Minuti stimati di un giorno: una serie di ripetizioni dura 40 secondi (un riscaldamento 30), una a tempo la sua durata; dopo ogni
    /// serie il recupero (in un superset una volta per giro, il più lungo).
    static func estimateMinutes(_ items: [ProgramItem], defaultRest: Int = 90) -> Int {
        func work(_ r: ProgramRow) -> Int { r.seconds ?? (r.type == .warmup ? 30 : (r.distance ?? 0) > 0 ? 60 : 40) }
        var sec = 0
        var done = Set<Int>()
        for item in items {
            let rest = item.rest ?? defaultRest
            guard let superset = item.superset else {
                for r in item.rows { sec += work(r) + (r.type == .warmup ? min(rest, 45) : rest) }
                continue
            }
            guard done.insert(superset).inserted else { continue }
            let group = items.filter { $0.superset == superset }
            let rounds = group.map(\.rows.count).max() ?? 0
            let longest = group.map { $0.rest ?? defaultRest }.max() ?? 0
            sec += group.reduce(0) { $0 + $1.rows.reduce(0) { $0 + work($1) } } + rounds * longest
        }
        return Int((Double(sec) / 60 + 0.5).rounded(.down))
    }

    /// Un giorno del programma come righe di scheda: serie previste con id nuovi e senza peso; `sets`, `repsMin`, `repsMax` come per ogni scheda.
    static func items(_ day: ProgramDay, exerciseOf: (String) -> UUID?, lang: String, newId: () -> UUID = { UUID() }) -> [TemplateItem] {
        day.items.compactMap { item in
            guard let exercise = exerciseOf(item.catalog) else { return nil }
            let rows = item.rows.map {
                PlanRow(id: newId(), type: $0.type, repsMin: $0.repsMin, repsMax: $0.repsMax, seconds: $0.seconds, distance: $0.distance)
            }
            var out = Plan.withRows(Plan.blank(exercise), rows)
            out.rest = item.rest
            out.note = item.note.map { lang == "it" ? $0.it : lang == "es" ? $0.es ?? $0.en : $0.en }
            out.superset = item.superset
            return out
        }
    }
}
