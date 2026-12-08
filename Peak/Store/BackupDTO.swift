import Foundation

/// Formato del file di backup. `version` serve a gestire eventuali cambi futuri.
struct BackupFile: Codable {
    var version: Int
    var exportedAt: Date
    var exercises: [ExerciseDTO]
    var workouts: [WorkoutDTO]
    /// Opzionale: i backup scritti prima del peso corporeo restano leggibili.
    var bodyWeights: [BodyWeightDTO]?
    /// Opzionale: i backup scritti prima delle schede restano leggibili.
    var templates: [TemplateDTO]?
    /// Opzionale: i backup scritti prima delle schede generali restano leggibili.
    var programs: [ProgramDTO]?

    static let currentVersion = 1
}

struct ExerciseDTO: Codable {
    var uuid: UUID
    var name: String
    var muscleGroup: String
    var notes: String
    var incrementStep: Double
    var sortIndex: Int
    var isArchived: Bool
    var createdAt: Date
    /// Opzionale: i backup scritti prima dei pittogrammi restano leggibili.
    var glyph: String?
    /// Foto in base64. Opzionale per lo stesso motivo.
    var photo: String?
    /// Inquadratura della foto. Opzionale: i backup più vecchi non ce l'hanno.
    var photoOffset: Double?
    /// Opzionale: i backup più vecchi non distinguono mono e bilaterale.
    var isUnilateral: Bool?
    /// Opzionale per lo stesso motivo; assente = recupero delle impostazioni.
    var restSeconds: Int?
    /// Opzionali: i backup scritti prima del catalogo non li hanno.
    var catalogID: String?
    var isHidden: Bool?
    /// Opzionali: i backup scritti prima della figura dei muscoli non li hanno.
    var muscles: [String]?
    var view: String?
    /// Opzionale: creato a mano di proposito.
    var isCustom: Bool?
    /// Opzionali: peso sbarra e modalità di visualizzazione (assente = 0, absolute).
    var barWeight: Double?
    var weightDisplay: String?
    var plateLoaded: Bool?
    var perSide: Bool?
    /// Opzionale: come si fa il macchinario ("both", "one", "either"); assente = quello di base. Stessa chiave di server/backup.ts.
    var limbs: String?
    /// Opzionale: come si misura una serie ("reps", "weighted", "assisted", "duration"…); assente = peso x ripetizioni. Stessa chiave di server/backup.ts.
    var measure: String?
    /// Opzionale: timer di recupero spento per questo esercizio (fase 1); assente = acceso. Stessa chiave di server/backup.ts.
    var restOff: Bool?
    var records: [MaxRecordDTO]
}

struct MaxRecordDTO: Codable {
    var uuid: UUID
    var date: Date
    var weight: Double
    var reps: Int
    var isEstimated: Bool
    var note: String
    /// Opzionale: assente = a due braccia (i backup di prima restano leggibili).
    var singleArm: Bool?
    /// Opzionali, solo nei massimali "da allenamento" di un esercizio a tempo o a distanza (si ricalcolano: in importazione si ignorano).
    var seconds: Int?
    var distance: Double?
}

struct WorkoutDTO: Codable {
    var uuid: UUID
    var date: Date
    var endedAt: Date?
    var note: String
    /// Opzionale: i backup scritti prima del focus restano leggibili.
    var focus: String?
    /// Opzionale: i backup scritti prima dei nomi restano leggibili.
    var name: String?
    /// Opzionali: i backup scritti prima delle schede non li hanno.
    var template: UUID?
    var plan: [TemplateItemDTO]?
    var sets: [WorkoutSetDTO]
}

struct TemplateDTO: Codable {
    var uuid: UUID
    var name: String
    var sortIndex: Int
    var createdAt: Date
    var isHidden: Bool?
    /// Opzionali: i backup scritti prima delle schede generali non li hanno.
    var icon: String?
    var programID: UUID?
    var weekday: Int?
    var items: [TemplateItemDTO]
}

struct ProgramDTO: Codable {
    var uuid: UUID
    var name: String
    var sortIndex: Int
    var createdAt: Date
    var useDays: Bool?
}

/// Una serie prevista (stessi nomi del formato di sync); `weight` assente = si mostra l'ultimo usato.
struct PlanRowDTO: Codable {
    var id: UUID
    var type: String
    var weight: Double?
    var repsMin: Int
    var repsMax: Int
    var seconds: Int?
    var distance: Double?

    init(_ row: PlanRow) {
        id = row.id; type = row.type.rawValue; weight = row.weight; repsMin = row.repsMin; repsMax = row.repsMax
        seconds = row.seconds; distance = row.distance
    }

    var row: PlanRow {
        PlanRow(id: id, type: PlanRowType(rawValue: type) ?? .normal, weight: weight, repsMin: repsMin, repsMax: repsMax, seconds: seconds, distance: distance)
    }
}

/// Una riga di scheda. `weight` assente = si mostra l'ultimo usato. `rows`, `rest`, `note`, `superset`: facoltativi, assenti = valore
/// di base (i backup di prima restano leggibili e una riga senza di loro si scrive come prima).
struct TemplateItemDTO: Codable {
    var exerciseUUID: UUID
    var sets: Int
    var repsMin: Int
    var repsMax: Int
    var weight: Double?
    var rows: [PlanRowDTO]?
    var rest: Int?
    var note: String?
    var superset: Int?
    /// Nota solo di questo allenamento (fase 1); mai in una scheda.
    var today: String?

    init(_ item: TemplateItem) {
        exerciseUUID = item.exercise
        sets = item.sets
        repsMin = item.repsMin
        repsMax = item.repsMax
        weight = item.weight
        rows = item.rows.flatMap { $0.isEmpty ? nil : $0.map(PlanRowDTO.init) }
        rest = item.rest
        note = item.note.flatMap { $0.isEmpty ? nil : $0 }
        superset = item.superset
        today = item.today.flatMap { $0.isEmpty ? nil : $0 }
    }

    var item: TemplateItem {
        var item = TemplateItem(exercise: exerciseUUID, sets: sets, repsMin: repsMin, repsMax: repsMax, weight: weight)
        if let rows, !rows.isEmpty { item.rows = rows.map(\.row) }
        item.rest = rest
        if let note, !note.isEmpty { item.note = note }
        item.superset = superset
        if let today, !today.isEmpty { item.today = today }
        return item
    }
}

struct WorkoutSetDTO: Codable {
    var uuid: UUID
    /// Riferimento all'esercizio tramite uuid: resiste all'import su un database diverso.
    var exerciseUUID: UUID?
    var weight: Double
    var reps: Int
    var rpe: Double?
    var isWarmup: Bool
    var order: Int
    var createdAt: Date
    var isPersonalRecord: Bool
    /// Opzionale: assente = la serie conta per i record. Le versioni 1.x lo ignorano.
    var excludedFromRecords: Bool?
    /// Opzionale: assente = a due braccia.
    var singleArm: Bool?
    /// Opzionali, assenti per una serie normale: tipo ("failure" o "drop"), durata in secondi, distanza in metri.
    var type: String?
    var seconds: Int?
    var distance: Double?
}

struct BodyWeightDTO: Codable {
    var uuid: UUID
    var date: Date
    var weight: Double
    var fromHealth: Bool
}
