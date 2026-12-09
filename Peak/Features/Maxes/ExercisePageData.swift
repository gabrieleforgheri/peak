import Foundation

/// I numeri della pagina dell'esercizio, calcolati una volta per ogni cambio dei dati e fuori dal corpo della vista:
/// un punto per allenamento per ogni metrica, i record, il peso migliore per ripetizioni, il miglior 1RM (`ExerciseStats`).
struct ExercisePageData: Sendable {
    var series: [ExerciseStats.Metric: [ExerciseStats.WorkoutPoint]] = [:]
    var records: [ExerciseStats.PersonalRecord] = []
    var reps: [ExerciseStats.RepsRow] = []
    var oneRm: Double = 0

    static let empty = ExercisePageData()

    static func make(entries: [ExerciseStats.Entry], manual: [ExerciseStats.Manual], measure: Measure) -> ExercisePageData {
        var out = ExercisePageData()
        for metric in ExerciseStats.metrics(for: measure) { out.series[metric] = ExerciseStats.metricSeries(entries, metric, measure: measure) }
        out.records = ExerciseStats.personalRecords(entries, measure: measure, manual: manual)
        out.reps = ExerciseStats.repsTable(entries, measure: measure)
        out.oneRm = ExerciseStats.bestOneRm(entries, measure: measure, manual: manual)
        return out
    }
}

extension Exercise {
    /// Le serie di una linea (a due arti, o a un arto) nella forma di `ExerciseStats`, con l'allenamento a cui appartengono.
    func statEntries(oneLimb: Bool) -> [ExerciseStats.Entry] {
        setList.compactMap { s in
            guard let w = s.workout, s.isOneLimbLine == oneLimb else { return nil }
            return ExerciseStats.Entry(uuid: s.uuid.uuidString, workout: w.uuid.uuidString, workoutDate: w.date, createdAt: s.createdAt, order: s.order,
                                       isWarmup: s.isWarmup, noRecord: s.excludedFromRecords, weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance)
        }
    }

    /// I massimali scritti a mano di una linea: partecipano solo al massimale di sempre e al 1RM.
    func statManual(oneLimb: Bool) -> [ExerciseStats.Manual] {
        recordList.filter { !$0.isEstimated && isOneLimbLine($0.singleArm) == oneLimb }
            .map { ExerciseStats.Manual(uuid: $0.uuid.uuidString, date: $0.date, weight: $0.weight, reps: $0.reps) }
    }

    /// Gli allenamenti in cui questo esercizio compare, per uuid: serve ad aprirli da un punto del grafico o da un record.
    var workoutsByID: [String: Workout] {
        Dictionary(setList.compactMap(\.workout).map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

/// I passaggi di «Come si fa» (`common/howto.json`, lo stesso file del web), letti dal pacchetto la prima volta che servono.
enum HowTo {
    private struct Entry: Decodable { let it: [String]; let en: [String]; let es: [String]? }

    private static let all: [String: Entry] = {
        guard let url = Bundle.main.url(forResource: "howto", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return list
    }()

    /// I passaggi di una voce del catalogo nella lingua dell'app; vuoto se la voce non ne ha.
    static func steps(for catalogID: String) -> [String] {
        guard let entry = all[catalogID] else { return [] }
        return Lang.isItalian ? entry.it : Lang.isSpanish ? entry.es ?? entry.en : entry.en
    }
}

/// Le soglie del livello di forza (`common/strength.json`): nostre e indicative.
enum StrengthTables {
    static let table: ExerciseStats.StrengthTable? = {
        guard let url = Bundle.main.url(forResource: "strength", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ExerciseStats.StrengthTable.self, from: data)
    }()
}
