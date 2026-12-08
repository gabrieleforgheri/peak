import Foundation

// La tabella delle serie dell'allenamento in corso (HEVY.md 1.2-1.9): quali righe si vedono, cosa c'era la volta scorsa, cosa vale
// una spunta, chi viene dopo, quando parte il recupero. Solo Foundation: gemella di common/session.ts, la prova
// `scripts/check_records` sugli stessi vettori (common/fixtures/session.json). Cambia una, cambia l'altra.

/// Una serie fatta, quanto serve alla tabella (si ricava da `WorkoutSet`).
struct SessionSet: Equatable {
    var uuid: UUID
    var weight: Double
    var reps: Int
    var isWarmup: Bool
    var order: Int
    var type: SetType = .normal
    var seconds: Int?
    var distance: Double?
    var singleArm = false
    var rpe: Double?
}

/// Una serie dell'allenamento di riferimento: in più, a quale allenamento e esercizio appartiene.
struct PrevSession: Equatable {
    var set: SessionSet
    var workout: UUID
    var exercise: UUID
    var createdAt: Double
}

struct PrevWorkout {
    var uuid: UUID
    var date: Double
    var template: String
    var ended: Bool
}

enum SessionTable {

    /// Un id che si ricava da un testo breve, nell'ordine del testo: le righe «virtuali» (`v0`, `v1`…) e i vettori di prova
    /// usano id a parole, che qui diventano UUID confrontabili allo stesso modo. Un UUID vero non passa da qui.
    static func syntheticID(_ text: String) -> UUID {
        var bytes = Array(text.utf8.prefix(16))
        bytes += Array(repeating: 0, count: 16 - bytes.count)
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func byOrder(_ a: SessionSet, _ b: SessionSet) -> Bool {
        a.order != b.order ? a.order < b.order : a.uuid.uuidString < b.uuid.uuidString
    }

    // MARK: - Le righe

    enum Kind { case plan, extra, virtual }

    /// Una riga della tabella. `plan`: una serie prevista, spuntata se esiste la serie con il suo id. `extra`: una serie fatta senza
    /// riga (client vecchio, Watch, allenamento di prima delle serie previste): conta come spuntata. `virtual`: una riga che il vecchio
    /// `sets` prevede ancora, mai scritta: diventa vera al primo tocco (`convertRows`).
    struct Row: Equatable {
        var id: UUID
        var kind: Kind
        var row: PlanRow?
        var set: SessionSet?
    }

    static func virtualID(_ k: Int) -> UUID { syntheticID("v\(k)") }

    /// Le righe di un esercizio nell'ordine in cui si vedono. Con `rows`: le serie previste, ognuna con la sua serie se fatta, poi
    /// le serie senza riga per `order`. Senza `rows`: prima le serie fatte, poi tante righe ancora da fare quante ne mancano per
    /// arrivare a `sets` (il riscaldamento non conta).
    static func tableRows(_ item: TemplateItem, _ sets: [SessionSet]) -> [Row] {
        if let planned = item.rows, !planned.isEmpty {
            let byID = Dictionary(sets.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
            let used = Set(planned.map(\.id))
            var out = planned.map { Row(id: $0.id, kind: .plan, row: $0, set: byID[$0.id]) }
            for s in sets.sorted(by: byOrder) where !used.contains(s.uuid) { out.append(Row(id: s.uuid, kind: .extra, row: nil, set: s)) }
            return out
        }
        let done = sets.sorted(by: byOrder)
        var out = done.map { Row(id: $0.uuid, kind: .extra, row: nil, set: $0) }
        let missing = max(0, item.sets - done.filter { !$0.isWarmup }.count)
        for k in 0..<missing {
            let id = virtualID(k)
            out.append(Row(id: id, kind: .virtual, row: PlanRow(id: id, type: .normal, weight: item.weight, repsMin: item.repsMin, repsMax: item.repsMax), set: nil))
        }
        return out
    }

    /// Il tipo che la riga mostra: quello della serie se è fatta, altrimenti quello della serie prevista.
    static func rowType(_ r: Row) -> PlanRowType {
        if let s = r.set { return s.isWarmup ? .warmup : PlanRowType(rawValue: s.type.rawValue) ?? .normal }
        return r.row?.type ?? .normal
    }

    /// Cosa si legge nella prima colonna: R riscaldamento, C cedimento, D drop set; le serie normali si contano 1, 2, 3… saltando le altre.
    static func rowLabels(_ types: [PlanRowType]) -> [String] {
        var n = 0
        return types.map { t in
            switch t {
            case .warmup: return "R"
            case .failure: return "C"
            case .drop: return "D"
            case .normal: n += 1; return String(n)
            }
        }
    }

    private static func row(from s: SessionSet, id: UUID) -> PlanRow {
        PlanRow(id: id, type: s.isWarmup ? .warmup : PlanRowType(rawValue: s.type.rawValue) ?? .normal, weight: s.weight,
                repsMin: s.reps, repsMax: s.reps, seconds: s.seconds, distance: s.distance)
    }

    /// Il vecchio `sets` diventa vere serie previste, al primo tocco sulla tabella di quell'esercizio: una riga per ogni serie già
    /// fatta (con l'id della serie, così resta spuntata e al suo posto) e poi quelle che mancavano, con gli id dati in ordine.
    /// Mai per un allenamento concluso, né solo per averlo aperto.
    static func convertRows(_ item: TemplateItem, _ sets: [SessionSet], ids: [UUID] = []) -> [PlanRow] {
        var rows = sets.sorted(by: byOrder).map { row(from: $0, id: $0.uuid) }
        var missing = item
        missing.sets = max(0, item.sets - sets.filter { !$0.isWarmup }.count)
        rows += Plan.expandItem(missing, ids: ids)
        return Array(rows.prefix(maxRows))
    }

    /// Stesso valore di `MAX_ROWS` in common/docs.ts.
    static let maxRows = 30

    // MARK: - La volta scorsa

    /// L'allenamento di riferimento per «precedente»: l'ultimo concluso (non quello in corso) con serie di questo esercizio.
    /// `fromTemplate`: l'ultimo fatto con la stessa scheda; se l'allenamento di oggi non ha scheda vale come «in assoluto».
    static func previousWorkout(exercise: UUID, current: (uuid: UUID, template: String), workouts: [PrevWorkout], sets: [PrevSession], fromTemplate: Bool) -> UUID? {
        let has = Set(sets.filter { $0.exercise == exercise }.map(\.workout))
        var best: PrevWorkout?
        for w in workouts {
            guard w.ended, w.uuid != current.uuid, has.contains(w.uuid) else { continue }
            if fromTemplate, !current.template.isEmpty, w.template != current.template { continue }
            if let b = best, !(w.date > b.date || (w.date == b.date && w.uuid.uuidString > b.uuid.uuidString)) { continue }
            best = w
        }
        return best?.uuid
    }

    /// Le serie di quell'allenamento su questo esercizio, nell'ordine in cui le hai fatte.
    static func previousSets(exercise: UUID, workout: UUID?, sets: [PrevSession]) -> [PrevSession] {
        guard let workout else { return [] }
        return sets.filter { $0.exercise == exercise && $0.workout == workout }.sorted { a, b in
            if a.set.order != b.set.order { return a.set.order < b.set.order }
            if a.set.uuid != b.set.uuid { return a.set.uuid.uuidString < b.set.uuid.uuidString }
            return a.createdAt < b.createdAt
        }
    }

    /// Per ogni riga di oggi (riscaldamento o no, un arto o due) la serie corrispondente della volta scorsa, per posizione:
    /// l'n-esima riga di una specie con l'n-esima serie della stessa specie. Senza corrispondente, nil.
    static func previousRows(_ prev: [PrevSession], lines: [(warmup: Bool, arm: Bool)]) -> [PrevSession?] {
        var seen: [String: Int] = [:]
        return lines.map { l in
            let key = "\(l.warmup)|\(l.arm)"
            let n = seen[key, default: 0]
            seen[key] = n + 1
            let same = prev.filter { $0.set.isWarmup == l.warmup && $0.set.singleArm == l.arm }
            return n < same.count ? same[n] : nil
        }
    }

    /// Le righe di un esercizio aggiunto adesso: tante quante le serie della volta scorsa, con gli stessi pesi, ripetizioni e tipi
    /// (`prev` è già la linea giusta); mai fatto, una riga vuota. Gli id si danno in ordine, gli altri si generano.
    static func prefillRows(_ prev: [SessionSet], ids: [UUID] = []) -> [PlanRow] {
        guard !prev.isEmpty else { return [PlanRow(id: ids.first ?? UUID(), type: .normal, weight: nil, repsMin: 0, repsMax: 0)] }
        return prev.prefix(maxRows).enumerated().map { k, s in row(from: s, id: k < ids.count ? ids[k] : UUID()) }
    }

    // MARK: - Cosa vale una spunta

    enum Field: String { case weight, reps, seconds, distance }

    /// Le colonne dei valori, da sinistra a destra, per tipo di misura.
    static func columnsOf(_ measure: Measure) -> [Field] {
        switch measure {
        case .weightReps, .weighted, .assisted: return [.weight, .reps]
        case .reps: return [.reps]
        case .duration: return [.seconds]
        case .durationWeight: return [.weight, .seconds]
        case .distanceDuration: return [.distance, .seconds]
        case .weightDistance: return [.weight, .distance]
        }
    }

    struct TickRow {
        var type: PlanRowType
        var weight: Double?
        var repsMin: Int
        var repsMax: Int
        var seconds: Int?
        var distance: Double?
    }

    struct TickRef: Equatable {
        var weight: Double
        var reps: Int
        var seconds: Int?
        var distance: Double?
    }

    struct Hint { var weight: Double?; var reps: Int? }

    struct Effective: Equatable {
        var weight: Double?
        var reps: Int
        var seconds: Int
        var distance: Double
    }

    /// I valori che una riga mostra e, spuntata, scrive. Un campo vuoto prende il grigio: il consiglio di carico (solo se la riga
    /// viene da una scheda e non è di riscaldamento) o la serie della volta scorsa; le ripetizioni di una riga sono un valore solo
    /// se minimo e massimo coincidono. Il peso 0 scritto vale dove il peso è un'aggiunta o un aiuto (qualsiasi misura diversa da
    /// peso x ripetizioni); altrove è vuoto.
    static func effectiveValues(_ measure: Measure, _ row: TickRow, prev: TickRef?, hint: Hint?) -> Effective {
        let useHint = hint != nil && row.type != .warmup
        let zeroOK = measure != .weightReps
        let weight: Double?
        if let w = row.weight, w > 0 || (zeroOK && w == 0) { weight = w }
        else if useHint, let hw = hint?.weight, hw > 0 { weight = hw }
        else if let p = prev, p.weight > 0 { weight = p.weight }
        else { weight = nil }
        let exact = row.repsMin == row.repsMax && row.repsMax > 0 ? row.repsMax : 0
        let reps: Int
        if exact > 0 { reps = exact }
        else if useHint, let hr = hint?.reps, hr > 0 { reps = hr }
        else if let p = prev, p.reps > 0 { reps = p.reps }
        else { reps = 0 }
        return Effective(
            weight: weight, reps: reps,
            seconds: (row.seconds ?? 0) > 0 ? row.seconds! : (prev?.seconds ?? 0) > 0 ? prev!.seconds! : 0,
            distance: (row.distance ?? 0) > 0 ? row.distance! : (prev?.distance ?? 0) > 0 ? prev!.distance! : 0
        )
    }

    enum Tick: Equatable {
        case values(weight: Double, reps: Int, seconds: Int?, distance: Double?)
        case missing(Field)
    }

    /// I valori della serie che nasce da una spunta. Se manca un campo obbligatorio si dice quale, per metterci il cursore: non si
    /// salva mai uno 0 al suo posto. Dove il peso è un'aggiunta o un aiuto un peso vuoto vale 0; il tempo di distanceDuration è facoltativo.
    static func tickValues(_ measure: Measure, _ row: TickRow, prev: TickRef?, hint: Hint?) -> Tick {
        let cols = columnsOf(measure)
        let v = effectiveValues(measure, row, prev: prev, hint: hint)
        if cols.contains(.weight), v.weight == nil, measure == .weightReps { return .missing(.weight) }
        if cols.contains(.reps), v.reps < 1 { return .missing(.reps) }
        if cols.contains(.seconds), measure != .distanceDuration, v.seconds < 1 { return .missing(.seconds) }
        if cols.contains(.distance), v.distance <= 0 { return .missing(.distance) }
        return .values(
            weight: cols.contains(.weight) ? v.weight ?? 0 : 0, reps: cols.contains(.reps) ? v.reps : 0,
            seconds: cols.contains(.seconds) && v.seconds > 0 ? v.seconds : nil, distance: cols.contains(.distance) ? v.distance : nil
        )
    }

    // MARK: - Chi viene dopo e quando si riposa

    struct OrderRow: Equatable { var id: UUID; var done: Bool; var type: PlanRowType }
    struct OrderItem { var exercise: UUID; var superset: Int?; var rows: [OrderRow] }
    struct OrderEntry: Equatable {
        var exercise: UUID
        var rowID: UUID
        var done: Bool
        var type: PlanRowType
        var superset: Int?
        var group: Int
        var round: Int
    }

    /// Tutte le righe nell'ordine in cui si fanno. Gli esercizi di fila con lo stesso numero di superset sono un gruppo e si fanno a
    /// giri: la prima riga di ciascuno, poi la seconda di ciascuno… (chi ha meno righe salta il giro). Gli altri, uno dopo l'altro.
    static func rowOrder(_ items: [OrderItem]) -> [OrderEntry] {
        var out: [OrderEntry] = []
        var i = 0, group = 0
        while i < items.count {
            var j = i + 1
            if let s = items[i].superset { while j < items.count, items[j].superset == s { j += 1 } }
            let members = items[i..<j]
            let rounds = members.map(\.rows.count).max() ?? 0
            for round in 0..<rounds {
                for m in members where round < m.rows.count {
                    let r = m.rows[round]
                    out.append(OrderEntry(exercise: m.exercise, rowID: r.id, done: r.done, type: r.type, superset: m.superset, group: group, round: round))
                }
            }
            group += 1
            i = j
        }
        return out
    }

    /// La prossima riga da fare dopo `after`: la prima non spuntata che segue, poi dall'inizio; senza `after`, la prima.
    static func nextRow(_ order: [OrderEntry], after: UUID? = nil) -> OrderEntry? {
        let start = after.map { id in (order.firstIndex { $0.rowID == id } ?? -1) + 1 } ?? 0
        return (Array(order[start...]) + Array(order[..<start])).first { !$0.done && $0.rowID != after }
    }

    /// Dopo questa spunta parte il recupero? Non dentro un giro di superset, e non prima di un drop set dello stesso esercizio.
    static func restStarts(_ order: [OrderEntry], rowID: UUID) -> Bool {
        guard let i = order.firstIndex(where: { $0.rowID == rowID }) else { return false }
        let e = order[i]
        guard i + 1 < order.count else { return true }
        let next = order[i + 1]
        if next.group == e.group, next.round == e.round { return false }
        if next.exercise == e.exercise, next.type == .drop { return false }
        return true
    }

    /// Secondi di recupero dopo una serie. In ordine: il recupero scritto nella riga della scheda (0 = spento), il macchinario con il
    /// timer spento, il suo recupero se c'è, quello generale. Poi la percentuale dopo il riscaldamento. 0 = nessun timer.
    static func restFor(planRest: Int?, restOff: Bool, exerciseRest: Int, general: Int, isWarmup: Bool, warmupPercent: Int) -> Int {
        let base = planRest ?? (restOff ? 0 : exerciseRest > 0 ? exerciseRest : general)
        guard base > 0 else { return 0 }
        guard isWarmup else { return base }
        return warmupPercent > 0 ? max(5, Int((Double(base) * Double(warmupPercent) / 100).rounded())) : 0
    }
}
