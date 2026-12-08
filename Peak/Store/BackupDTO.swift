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
    /// Opzionale: i backup scritti prima delle misure restano leggibili. Stesso nome di server/backup.ts.
    var measurements: [MeasurementDTO]?

    static let currentVersion = 1
}

/// Una voce delle misure: i valori hanno i nomi del formato di sync (`bodyFat`, `leanMass`, `waist`…, lunghezze in cm), `photo` è la
/// foto dei progressi in base64 (come quella dei macchinari). Assente nei backup vecchi; i campi vuoti non si scrivono.
struct MeasurementDTO: Codable {
    var uuid: UUID
    var date: Date
    var values: [String: Double] = [:]
    var note: String?
    var photo: String?

    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(_ name: String) { stringValue = name }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(uuid: UUID, date: Date, values: [String: Double], note: String?, photo: String?) {
        self.uuid = uuid; self.date = date; self.values = values; self.note = note; self.photo = photo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        uuid = try c.decode(UUID.self, forKey: Key("uuid"))
        date = try c.decode(Date.self, forKey: Key("date"))
        for field in Measurements.valueFields { if let v = try c.decodeIfPresent(Double.self, forKey: Key(field)) { values[field] = v } }
        note = try c.decodeIfPresent(String.self, forKey: Key("note"))
        photo = try c.decodeIfPresent(String.self, forKey: Key("photo"))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        try c.encode(uuid, forKey: Key("uuid"))
        try c.encode(date, forKey: Key("date"))
        for (field, v) in values { try c.encode(v, forKey: Key(field)) }
        try c.encodeIfPresent(note, forKey: Key("note"))
        try c.encodeIfPresent(photo, forKey: Key("photo"))
    }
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
    /// Opzionali (formato 3): l'unità solo di questo esercizio ("kg" o "lb") e l'attrezzo di un esercizio personalizzato; assenti = di base.
    /// Stesse chiavi di server/backup.ts.
    var unit: String?
    var equipment: String?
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
    /// Opzionali (formato 3), assenti = di base. `photos`: fino a 3 JPEG in base64 (come la foto dei macchinari); `visibility`: "friends";
    /// `paused`: secondi di pausa già chiusi; `pausedAt`: da quando è in pausa. Stesse chiavi di server/backup.ts.
    var photos: [String]?
    var visibility: String?
    var paused: Int?
    var pausedAt: Date?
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
