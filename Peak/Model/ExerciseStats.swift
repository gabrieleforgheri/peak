import Foundation

/// La pagina dell'esercizio (HEVY.md fase 2): un punto per allenamento per ogni metrica, i record personali, il peso
/// migliore per ripetizioni e il livello di forza. Gemello di `common/exercise-stats.ts`: stessi risultati, provati sugli
/// stessi vettori (`common/fixtures/exercise-stats.json`) da `scripts/check_records.sh`.
///
/// Conta come per i massimali di sempre: solo le serie che non sono riscaldamento, non sono escluse dai record e valgono per il
/// tipo di misura. La linea a un braccio è separata: chi chiama passa solo le serie di UNA linea.
/// Pesi in kg, distanze in metri, tempi in secondi: la conversione è solo nella vista.
enum ExerciseStats {

    /// Una serie con la data del suo allenamento: ciò che serve qui.
    struct Entry {
        var uuid: String
        var workout: String
        var workoutDate: Date
        var createdAt: Date
        var order: Int = 0
        var isWarmup = false
        var noRecord = false
        var weight: Double
        var reps: Int
        var seconds: Int?
        var distance: Double?
        var perf: MaxRanking.Perf { .init(weight: weight, reps: reps, seconds: seconds, distance: distance) }
    }

    /// Un massimale scritto a mano: partecipa solo al `best`.
    struct Manual { var uuid: String; var date: Date; var weight: Double; var reps: Int }

    enum Metric: String, Codable, CaseIterable {
        case maxWeight, oneRm, bestSetVolume, sessionVolume, totalReps, maxReps, minAssist
        case maxSeconds, totalSeconds, maxDistance, totalDistance, bestSpeed

        /// Somma dell'allenamento (non il valore di una serie).
        var isSession: Bool { self == .sessionVolume || self == .totalReps || self == .totalSeconds || self == .totalDistance }
        var kind: Kind {
            switch self {
            case .maxWeight, .oneRm, .minAssist: return .weight
            case .bestSetVolume, .sessionVolume: return .volume
            case .totalReps, .maxReps: return .reps
            case .maxSeconds, .totalSeconds: return .seconds
            case .maxDistance, .totalDistance: return .meters
            case .bestSpeed: return .kmh
            }
        }
    }
    /// Come si scrive il valore: kg (nell'unità scelta), kg x rip. (volume), numero, secondi, metri, km/h.
    enum Kind { case weight, volume, reps, seconds, meters, kmh }

    /// Le metriche di un tipo di misura; la prima è quella mostrata di base.
    static func metrics(for measure: Measure) -> [Metric] {
        switch measure {
        case .weightReps, .weighted: return [.maxWeight, .oneRm, .bestSetVolume, .sessionVolume, .totalReps]
        case .reps: return [.maxReps, .totalReps]
        case .assisted: return [.minAssist, .maxReps, .totalReps]
        case .duration: return [.maxSeconds, .totalSeconds]
        case .durationWeight: return [.maxWeight, .maxSeconds, .totalSeconds]
        case .distanceDuration: return [.maxDistance, .bestSpeed, .totalDistance]
        case .weightDistance: return [.maxWeight, .maxDistance, .totalDistance]
        }
    }

    /// Il valore di una serie per una metrica "per serie"; nil se la serie non la produce (es. velocità senza tempo).
    private static func score(_ metric: Metric, _ s: Entry) -> Double? {
        let seconds = Double(s.seconds ?? 0), distance = s.distance ?? 0
        switch metric {
        case .maxWeight, .minAssist: return s.weight
        case .oneRm: return OneRepMax.estimate(weight: s.weight, reps: s.reps)
        case .bestSetVolume: return s.weight * Double(s.reps)
        case .maxReps: return Double(s.reps)
        case .maxSeconds: return seconds > 0 ? seconds : nil
        case .maxDistance: return distance > 0 ? distance : nil
        case .bestSpeed: return distance > 0 && seconds > 0 ? (distance / seconds) * 3.6 : nil
        default: return nil
        }
    }

    /// Il contributo di una serie a una metrica "somma dell'allenamento".
    private static func part(_ metric: Metric, _ s: Entry) -> Double {
        switch metric {
        case .sessionVolume: return s.weight * Double(s.reps)
        case .totalReps: return Double(s.reps)
        case .totalSeconds: return Double(s.seconds ?? 0)
        case .totalDistance: return s.distance ?? 0
        default: return 0
        }
    }

    private static func usable(_ measure: Measure, _ s: Entry) -> Bool {
        !s.isWarmup && !s.noRecord && MaxRanking.counts(measure, s.perf)
    }

    private static func byTime(_ a: Entry, _ b: Entry) -> Bool {
        let ta = RecordRules.floorSeconds(a.createdAt), tb = RecordRules.floorSeconds(b.createdAt)
        if ta != tb { return ta < tb }
        if a.order != b.order { return a.order < b.order }
        return a.uuid < b.uuid
    }

    private static func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }

    // MARK: un punto per allenamento

    struct WorkoutPoint: Codable, Equatable { var workout: String; var date: Double; var value: Double }

    /// Un punto per ogni allenamento in cui la metrica esiste, dal più vecchio al più recente. `date` in millisecondi.
    static func metricSeries(_ sets: [Entry], _ metric: Metric, measure: Measure = .weightReps) -> [WorkoutPoint] {
        var per: [String: (date: Double, value: Double?)] = [:]
        let lowerIsBetter = metric == .minAssist
        for s in sets where usable(measure, s) {
            var cur = per[s.workout] ?? (date: ms(s.workoutDate), value: nil)
            if metric.isSession {
                cur.value = (cur.value ?? 0) + part(metric, s)
            } else if let v = score(metric, s), cur.value == nil || (lowerIsBetter ? v < cur.value! : v > cur.value!) {
                cur.value = v
            }
            per[s.workout] = cur
        }
        var out: [WorkoutPoint] = []
        for (workout, p) in per {
            if let v = p.value, metric.isSession ? v > 0 : true { out.append(.init(workout: workout, date: p.date, value: v)) }
        }
        return out.sorted { $0.date != $1.date ? $0.date < $1.date : $0.workout < $1.workout }
    }

    // MARK: record personali

    struct PersonalRecord: Codable, Equatable {
        /// "best" (il massimale di sempre) o il nome di una `Metric`.
        var kind: String
        var value: Double
        var date: Double
        /// La serie da cui viene (nil per un massimale a mano e per i record di allenamento intero).
        var set: String?
        var workout: String?
        var weight: Double
        var reps: Int
        var seconds: Int?
        var distance: Double?
    }

    private static func extras(_ measure: Measure) -> [Metric] {
        switch measure {
        case .weightReps, .weighted: return [.oneRm, .bestSetVolume, .sessionVolume]
        case .reps: return [.totalReps]
        case .assisted: return [.maxReps]
        case .duration: return [.totalSeconds]
        case .durationWeight: return [.maxSeconds]
        case .distanceDuration: return [.bestSpeed, .totalDistance]
        case .weightDistance: return [.maxDistance]
        }
    }

    /// Che cosa misura il numero di `best`: il peso, le ripetizioni, la durata o la distanza.
    static func bestKind(_ measure: Measure) -> Metric {
        switch measure {
        case .reps: return .maxReps
        case .duration: return .maxSeconds
        case .distanceDuration: return .maxDistance
        case .assisted: return .minAssist
        default: return .maxWeight
        }
    }

    private struct Event {
        var t: Int64; var manual: Bool; var order: Int; var uuid: String; var date: Date
        var workout: String?; var set: String?; var perf: MaxRanking.Perf
    }

    /// I record della linea passata: il massimale di sempre (stesse regole e stesso ordine di `RecordRules`) e gli altri del tipo.
    static func personalRecords(_ sets: [Entry], measure: Measure = .weightReps, manual: [Manual] = []) -> [PersonalRecord] {
        var out: [PersonalRecord] = []
        let valid = sets.filter { usable(measure, $0) }.sorted(by: byTime)

        var events = manual.map { Event(t: RecordRules.floorSeconds($0.date), manual: true, order: 0, uuid: $0.uuid, date: $0.date, workout: nil, set: nil, perf: .init(weight: $0.weight, reps: $0.reps)) }
        events += valid.map { Event(t: RecordRules.floorSeconds($0.createdAt), manual: false, order: $0.order, uuid: $0.uuid, date: $0.createdAt, workout: $0.workout, set: $0.uuid, perf: $0.perf) }
        events.sort { a, b in
            if a.t != b.t { return a.t < b.t }
            if a.manual != b.manual { return a.manual }
            if a.order != b.order { return a.order < b.order }
            return a.uuid < b.uuid
        }
        var best: Event?
        for e in events where MaxRanking.beats(measure, e.perf, than: best?.perf) { best = e }
        if let best {
            let value: Double
            switch bestKind(measure) {
            case .maxSeconds: value = Double(best.perf.seconds ?? 0)
            case .maxDistance: value = best.perf.distance ?? 0
            case .maxReps: value = Double(best.perf.reps)
            default: value = best.perf.weight
            }
            out.append(.init(kind: "best", value: value, date: ms(best.date), set: best.set, workout: best.workout, weight: best.perf.weight, reps: best.perf.reps, seconds: best.perf.seconds, distance: best.perf.distance))
        }

        for metric in extras(measure) {
            if metric.isSession {
                var top: WorkoutPoint?
                for p in metricSeries(valid, metric, measure: measure) where top == nil || p.value > top!.value { top = p }
                if let top { out.append(.init(kind: metric.rawValue, value: top.value, date: top.date, set: nil, workout: top.workout, weight: 0, reps: 0)) }
                continue
            }
            var win: (s: Entry, v: Double)?
            for s in valid {
                if let v = score(metric, s), win == nil || v > win!.v { win = (s, v) }
            }
            if let win {
                out.append(.init(kind: metric.rawValue, value: win.v, date: ms(win.s.createdAt), set: win.s.uuid, workout: win.s.workout, weight: win.s.weight, reps: win.s.reps, seconds: win.s.seconds, distance: win.s.distance))
            }
        }
        return out
    }

    // MARK: peso migliore per ripetizioni

    struct RepsRow: Codable, Equatable { var reps: Int; var weight: Double; var set: String; var workout: String; var date: Double }

    /// Per ogni numero di ripetizioni fatte davvero, il peso più alto sollevato. Solo per i tipi con peso x ripetizioni. A parità, la serie più vecchia.
    static func repsTable(_ sets: [Entry], measure: Measure = .weightReps) -> [RepsRow] {
        guard measure.hasOneRm else { return [] }
        var rows: [Int: RepsRow] = [:]
        for s in sets.filter({ usable(measure, $0) }).sorted(by: byTime) {
            if let cur = rows[s.reps], !(s.weight > cur.weight + MaxRanking.epsilon) { continue }
            rows[s.reps] = .init(reps: s.reps, weight: s.weight, set: s.uuid, workout: s.workout, date: ms(s.createdAt))
        }
        return rows.values.sorted { $0.reps < $1.reps }
    }

    /// Il miglior 1RM stimato fra le serie valide e i massimali a mano; 0 se non c'è (o il tipo non ha 1RM).
    static func bestOneRm(_ sets: [Entry], measure: Measure = .weightReps, manual: [Manual] = []) -> Double {
        guard measure.hasOneRm else { return 0 }
        var top = 0.0
        for s in sets where usable(measure, s) { top = max(top, OneRepMax.estimate(weight: s.weight, reps: s.reps)) }
        for m in manual { top = max(top, OneRepMax.estimate(weight: m.weight, reps: m.reps)) }
        return top
    }

    // MARK: livello di forza

    /// `common/strength.json`: soglie NOSTRE e approssimative, in multipli del peso corporeo, per l'1RM. Per ogni alzata e sesso una
    /// riga per fascia d'età (`ageBands` = età minima): [intermedio, avanzato, élite]. Sotto la prima soglia si è principianti.
    struct StrengthTable: Decodable {
        var ageBands: [Int]
        var lifts: [String: [String: [[Double]]]]
    }

    enum Level: String, Codable, CaseIterable { case beginner, intermediate, advanced, elite }

    struct StrengthResult: Codable, Equatable {
        struct Next: Codable, Equatable { var level: Level; var kg: Double }
        var level: Level
        /// 1RM diviso il peso corporeo.
        var ratio: Double
        /// Il livello dopo e quanti kg di 1RM servono per arrivarci; nil se si è già élite.
        var next: Next?
    }

    private static func round2(_ x: Double) -> Double { (x * 100 + 0.5).rounded(.down) / 100 }

    /// nil se manca qualcosa (alzata non prevista, sesso o anno di nascita non scelti, peso corporeo, nessuna serie). `year` = l'anno di oggi.
    static func strengthLevel(_ table: StrengthTable, lift: String, sex: String, birthYear: Int, year: Int, bodyKg: Double, oneRmKg: Double) -> StrengthResult? {
        guard sex == "m" || sex == "f", let rows = table.lifts[lift]?[sex], birthYear >= 1900, bodyKg > 0, oneRmKg > 0 else { return nil }
        let age = year - birthYear
        var band = 0
        for (i, from) in table.ageBands.enumerated() where age >= from { band = i }
        guard band < rows.count else { return nil }
        let need = rows[band]
        let ratio = oneRmKg / bodyKg
        let idx = need.filter { ratio >= $0 }.count
        let levels = Level.allCases
        return .init(level: levels[idx], ratio: round2(ratio), next: idx < need.count ? .init(level: levels[idx + 1], kg: round2(need[idx] * bodyKg)) : nil)
    }
}
