import Foundation

// La parte pura (solo Foundation) delle righe di scheda e del piano di un allenamento: così `scripts/check_records`
// la compila e la prova sugli stessi vettori di `common/` (common/fixtures/plan.json), senza SwiftData.
// I modelli `WorkoutTemplate` e `Workout` che le contengono stanno in WorkoutTemplate.swift e Workout.swift.

/// Il tipo di una serie prevista. Stessi valori di `ROW_TYPES` in common/docs.ts.
enum PlanRowType: String, Codable {
    case warmup, normal, failure, drop
}

/// Una serie prevista di un esercizio in scheda (o nel piano di un allenamento). Peso in kg, `nil` = si mostra l'ultimo usato;
/// `seconds` in secondi, `distance` in metri. Stesso formato di `PlanRow` in common/docs.ts.
struct PlanRow: Codable, Hashable, Identifiable {
    var id: UUID
    var type: PlanRowType = .normal
    var weight: Double?
    var repsMin: Int = 0
    var repsMax: Int = 0
    var seconds: Int?
    var distance: Double?

    init(id: UUID = UUID(), type: PlanRowType = .normal, weight: Double? = nil, repsMin: Int = 0, repsMax: Int = 0,
         seconds: Int? = nil, distance: Double? = nil) {
        self.id = id; self.type = type; self.weight = weight; self.repsMin = repsMin; self.repsMax = repsMax
        self.seconds = seconds; self.distance = distance
    }

    /// Un tipo sconosciuto (di un client più nuovo) si legge come normale: una riga strana non deve far perdere tutta la scheda.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        type = (try? c.decode(PlanRowType.self, forKey: .type)) ?? .normal
        weight = try c.decodeIfPresent(Double.self, forKey: .weight)
        repsMin = try c.decodeIfPresent(Int.self, forKey: .repsMin) ?? 0
        repsMax = try c.decodeIfPresent(Int.self, forKey: .repsMax) ?? 0
        seconds = try c.decodeIfPresent(Int.self, forKey: .seconds)
        distance = try c.decodeIfPresent(Double.self, forKey: .distance)
    }
}

/// Una riga di scheda. Serie e ripetizioni 0 = non indicato; peso in kg, `nil` = si mostra l'ultimo usato.
/// Stesso formato del documento `template` del server (`TemplateItem` in common/docs.ts).
///
/// I campi dopo `weight` sono facoltativi e restano `nil` se hanno il valore di base: una riga senza di loro si
/// codifica byte per byte come prima (l'hash della sincronizzazione ne dipende). `rest` 0 NON è il valore di base
/// (timer spento) e si tiene; `note` vuota si toglie.
struct TemplateItem: Codable, Hashable, Identifiable {
    var exercise: UUID
    var sets: Int = 0
    var repsMin: Int = 0
    var repsMax: Int = 0
    var weight: Double?
    /// Le serie previste. nil = «`sets` serie uguali» (una scheda vecchia).
    var rows: [PlanRow]?
    /// Recupero in secondi. nil = quello dell'esercizio o delle impostazioni; 0 = timer spento.
    var rest: Int?
    var note: String?
    /// Le righe con lo stesso numero (1...20) sono un superset.
    var superset: Int?
    /// Una nota solo per questo allenamento: non passa in una scheda né in un allenamento nuovo (`Plan.withoutToday`).
    var today: String?

    var id: UUID { exercise }
}

/// Conversioni delle righe: JSON per il disco e per il backup, dizionari per i documenti del server.
enum TemplateItems {
    static func encode(_ items: [TemplateItem]) -> String {
        guard !items.isEmpty, let data = try? JSONEncoder().encode(items) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func decode(_ raw: String) -> [TemplateItem] {
        guard !raw.isEmpty, let items = try? JSONDecoder().decode([TemplateItem].self, from: Data(raw.utf8)) else { return [] }
        return items
    }

    /// Il documento del server: le chiavi di sempre sono sempre presenti (`weight` nullo se non scritto), quelle nuove
    /// (`rows`, `rest`, `note`, `superset`) solo se hanno un valore: senza, il documento è identico a quello di prima.
    static func json(_ items: [TemplateItem]) -> [[String: Any]] {
        items.map { item in
            var d: [String: Any] = ["exercise": item.exercise.uuidString, "sets": item.sets, "repsMin": item.repsMin, "repsMax": item.repsMax,
                                    "weight": item.weight.map { $0 as Any } ?? NSNull()]
            if let rows = item.rows, !rows.isEmpty { d["rows"] = rows.map(rowJSON) }
            if let rest = item.rest { d["rest"] = rest }
            if let note = item.note, !note.isEmpty { d["note"] = note }
            if let superset = item.superset { d["superset"] = superset }
            if let today = item.today, !today.isEmpty { d["today"] = today }
            return d
        }
    }

    private static func rowJSON(_ r: PlanRow) -> [String: Any] {
        var d: [String: Any] = ["id": r.id.uuidString, "type": r.type.rawValue, "weight": r.weight.map { $0 as Any } ?? NSNull(),
                                "repsMin": r.repsMin, "repsMax": r.repsMax]
        if let seconds = r.seconds { d["seconds"] = seconds }
        if let distance = r.distance { d["distance"] = distance }
        return d
    }

    /// Dal documento del server. Una riga rotta si salta, le altre restano.
    static func parse(_ value: Any?) -> [TemplateItem] {
        (value as? [[String: Any]] ?? []).compactMap { d in
            guard let id = (d["exercise"] as? String).flatMap(UUID.init(uuidString:)) else { return nil }
            func int(_ k: String) -> Int { (d[k] as? NSNumber)?.intValue ?? 0 }
            var item = TemplateItem(exercise: id, sets: int("sets"), repsMin: int("repsMin"), repsMax: int("repsMax"),
                                    weight: (d["weight"] as? NSNumber)?.doubleValue)
            let rows = (d["rows"] as? [[String: Any]] ?? []).compactMap(parseRow)
            if !rows.isEmpty { item.rows = rows }
            item.rest = (d["rest"] as? NSNumber)?.intValue
            if let note = d["note"] as? String, !note.isEmpty { item.note = note }
            item.superset = (d["superset"] as? NSNumber)?.intValue
            if let today = d["today"] as? String, !today.isEmpty { item.today = today }
            return item
        }
    }

    private static func parseRow(_ d: [String: Any]) -> PlanRow? {
        guard let id = (d["id"] as? String).flatMap(UUID.init(uuidString:)) else { return nil }
        return PlanRow(
            id: id, type: (d["type"] as? String).flatMap(PlanRowType.init(rawValue:)) ?? .normal,
            weight: (d["weight"] as? NSNumber)?.doubleValue,
            repsMin: (d["repsMin"] as? NSNumber)?.intValue ?? 0, repsMax: (d["repsMax"] as? NSNumber)?.intValue ?? 0,
            seconds: (d["seconds"] as? NSNumber)?.intValue, distance: (d["distance"] as? NSNumber)?.doubleValue
        )
    }

    /// Questo documento del server (`items` o `plan`) porta dei campi nuovi? Serve alla prima sincronizzazione dopo
    /// l'aggiornamento (vedi `SyncService.refreshBeforePush`).
    static func hasNewFields(_ value: Any?) -> Bool {
        (value as? [[String: Any]] ?? []).contains { $0["rows"] != nil || $0["rest"] != nil || $0["note"] != nil || $0["superset"] != nil || $0["today"] != nil }
    }
}

/// Una serie vista dal piano: basta l'esercizio, il carico, le ripetizioni e se è di riscaldamento.
struct PlanSet {
    var exercise: UUID?
    var weight: Double
    var reps: Int
    var isWarmup: Bool
}

/// La lista degli esercizi di un allenamento e il suo rapporto con la scheda di partenza.
/// Stessi conti di `common/plan.ts`.
enum Plan {
    /// `view`: le righe fuori piano sono vuote. `targets`: prendono ciò che si è fatto (per aggiornare la
    /// scheda senza toccare gli obiettivi scritti). `done`: ogni riga con serie prende ciò che si è fatto.
    enum Mode { case view, targets, done }

    static func blank(_ exercise: UUID) -> TemplateItem { TemplateItem(exercise: exercise) }

    /// La nota di oggi vale solo per l'allenamento in corso: non entra in una scheda né in un allenamento nuovo.
    static func withoutToday(_ item: TemplateItem) -> TemplateItem {
        guard item.today != nil else { return item }
        var copy = item
        copy.today = nil
        return copy
    }

    /// Serie di lavoro, ripetizioni min–max e peso più alto (kg) di un esercizio.
    static func item(from sets: [PlanSet], exercise: UUID) -> TemplateItem {
        let work = sets.filter { $0.exercise == exercise && !$0.isWarmup && $0.reps > 0 }
        guard !work.isEmpty else { return blank(exercise) }
        let reps = work.map(\.reps)
        return TemplateItem(
            exercise: exercise,
            sets: min(20, work.count),
            repsMin: min(100, reps.min()!),
            repsMax: min(100, reps.max()!),
            weight: min(2000, work.map(\.weight).max()!)
        )
    }

    /// La lista di oggi, in ordine: le righe del piano il cui esercizio esiste ancora, poi gli esercizi con
    /// serie che nel piano non ci sono.
    static func session(plan: [TemplateItem], sets: [PlanSet], exists: (UUID) -> Bool, mode: Mode = .view) -> [TemplateItem] {
        var out: [TemplateItem] = []
        var seen = Set<UUID>()
        for p in plan where !seen.contains(p.exercise) && exists(p.exercise) {
            seen.insert(p.exercise)
            switch mode {
            case .done:
                let done = item(from: sets, exercise: p.exercise)
                out.append(withoutToday(done.sets > 0 ? withTargets(p, done) : p))
            case .targets: out.append(withoutToday(p))
            case .view: out.append(p)
            }
        }
        for s in sets {
            guard let id = s.exercise, !seen.contains(id), exists(id) else { continue }
            seen.insert(id)
            out.append(mode == .view ? blank(id) : item(from: sets, exercise: id))
        }
        return out
    }

    static func adding(_ list: [TemplateItem], _ exercise: UUID) -> [TemplateItem] {
        list.contains { $0.exercise == exercise } ? list : list + [blank(exercise)]
    }

    static func removing(_ list: [TemplateItem], _ exercise: UUID) -> [TemplateItem] {
        droppingLoneSupersets(list.filter { $0.exercise != exercise }) // il compagno rimasto da solo perde il numero
    }

    /// Al posto di `from` mette `to`: stesse serie e ripetizioni, il peso torna «ultimo usato» (era per l'altro macchinario), anche nelle serie previste.
    static func replacing(_ list: [TemplateItem], from: UUID, to: UUID) -> [TemplateItem] {
        guard !list.contains(where: { $0.exercise == to }) else { return list }
        return list.map { item in
            guard item.exercise == from else { return item }
            var copy = item
            copy.exercise = to
            copy.weight = nil
            copy.rows = copy.rows.map { $0.map { var r = $0; r.weight = nil; return r } }
            return copy
        }
    }

    static func moving(_ list: [TemplateItem], _ exercise: UUID, by step: Int) -> [TemplateItem] {
        guard let i = list.firstIndex(where: { $0.exercise == exercise }) else { return list }
        let j = i + step
        guard list.indices.contains(j) else { return list }
        var out = list
        out.swapAt(i, j)
        return out
    }

    /// La lista di oggi è diversa da quella della scheda (esercizi o ordine)? Gli obiettivi non contano.
    static func differs(today: [TemplateItem], template: [TemplateItem], exists: (UUID) -> Bool) -> Bool {
        today.map(\.exercise) != template.filter { exists($0.exercise) }.map(\.exercise)
    }

    /// Cosa è cambiato rispetto alla scheda: esercizi aggiunti o tolti, esercizi in un altro ordine, serie fatte in più (solo dove la scheda ne prevede).
    struct Changes: Equatable, Decodable {
        var added: Int
        var removed: Int
        var moved: Bool
        var extraSets: Int
        var isEmpty: Bool { added == 0 && removed == 0 && !moved && extraSets == 0 }
    }

    /// Il confronto di fine allenamento (6.8), gemello di `planChanges` in common/plan.ts (fixture plan.json, `changes`). `done`: serie di
    /// lavoro fatte per esercizio. Le serie in meno non contano: chi si ferma prima non deve sentirsi chiedere di accorciare la scheda.
    static func changes(today: [TemplateItem], template: [TemplateItem], exists: (UUID) -> Bool, done: [UUID: Int]) -> Changes {
        let template = template.filter { exists($0.exercise) }
        let inTemplate = Set(template.map(\.exercise)), inToday = Set(today.map(\.exercise))
        return Changes(
            added: today.filter { !inTemplate.contains($0.exercise) }.count,
            removed: template.filter { !inToday.contains($0.exercise) }.count,
            moved: today.map(\.exercise).filter(inTemplate.contains) != template.map(\.exercise).filter(inToday.contains),
            extraSets: template.filter { $0.sets > 0 && inToday.contains($0.exercise) }.reduce(0) { $0 + max(0, done[$1.exercise, default: 0] - $1.sets) }
        )
    }

    /// La scheda aggiornata: la lista di oggi (esercizi, ordine, recupero, nota, superset). Gli esercizi che c'erano già tengono gli
    /// obiettivi della scheda: le righe di oggi portano i numeri fatti, non quelli previsti. Dove si sono fatte più serie del previsto
    /// vale il numero fatto (le righe previste, ormai vecchie, cadono). Gemello di `updatedTemplateItems` (fixture plan.json, `update`).
    static func updatedItems(today: [TemplateItem], template: [TemplateItem], done: [UUID: Int]) -> [TemplateItem] {
        let before = Dictionary(template.map { ($0.exercise, $0) }, uniquingKeysWith: { $1 })
        return today.map { item in
            guard let was = before[item.exercise] else { return item }
            var kept = item
            kept.sets = was.sets; kept.repsMin = was.repsMin; kept.repsMax = was.repsMax; kept.weight = was.weight; kept.rows = was.rows
            let n = done[item.exercise, default: 0]
            guard was.sets > 0, n > was.sets else { return kept }
            return withTargets(kept, Targets(sets: min(20, n), repsMin: was.repsMin, repsMax: was.repsMax, weight: was.weight))
        }
    }

    // MARK: - Serie previste (stessi conti e stessi vettori di common/plan.ts, fixture common/fixtures/plan.json)

    /// Gli obiettivi di una riga: i campi di una volta.
    struct Targets: Equatable {
        var sets: Int
        var repsMin: Int
        var repsMax: Int
        var weight: Double?
    }

    /// I campi di una volta ricavati dalle serie previste, per i client vecchi e il Watch: `sets` = serie non di riscaldamento
    /// (al massimo 20), `repsMin` = la più piccola `repsMin` diversa da 0 e `repsMax` = la più grande `repsMax` (al massimo 100,
    /// 0 se non ce n'è), `weight` = il peso più alto fra le righe non di riscaldamento, altrimenti nil.
    static func summarizeRows(_ rows: [PlanRow]) -> Targets {
        let work = rows.filter { $0.type != .warmup }
        let mins = work.map(\.repsMin).filter { $0 > 0 }
        let weights = work.compactMap(\.weight)
        return Targets(
            sets: min(20, work.count),
            repsMin: min(100, mins.min() ?? 0),
            repsMax: min(100, work.map(\.repsMax).max() ?? 0),
            weight: weights.max().map { min(2000, $0) }
        )
    }

    /// Una riga senza `rows` letta come `sets` serie uguali. `ids`: gli id da dare, in ordine; quelli che mancano si generano.
    static func expandItem(_ item: TemplateItem, ids: [UUID] = []) -> [PlanRow] {
        (0..<max(0, item.sets)).map { k in
            PlanRow(id: k < ids.count ? ids[k] : UUID(), type: .normal, weight: item.weight, repsMin: item.repsMin, repsMax: item.repsMax)
        }
    }

    /// Copia di un piano (da scheda ad allenamento, o dalla scheda di un amico): tutto uguale, ma le serie previste hanno id
    /// nuovi, presi da `newId` in ordine. Senza, due allenamenti dalla stessa scheda creerebbero serie con lo stesso uuid.
    static func withNewRowIds(_ items: [TemplateItem], newId: () -> UUID = { UUID() }) -> [TemplateItem] {
        items.map { item in
            var copy = item
            copy.today = nil
            copy.rows = item.rows?.map { var r = $0; r.id = newId(); return r }
            return copy
        }
    }

    /// L'obiettivo di una riga cambiato dall'editor di oggi (serie, ripetizioni, peso): le righe `rows` sarebbero vecchie e
    /// cadono, mentre recupero, nota e superset restano. Se l'obiettivo è lo stesso la riga non si tocca.
    static func withTargets(_ item: TemplateItem, _ t: TemplateItem) -> TemplateItem {
        withTargets(item, Targets(sets: t.sets, repsMin: t.repsMin, repsMax: t.repsMax, weight: t.weight))
    }

    static func withTargets(_ item: TemplateItem, _ t: Targets) -> TemplateItem {
        if item.sets == t.sets && item.repsMin == t.repsMin && item.repsMax == t.repsMax && item.weight == t.weight { return item }
        var copy = item
        copy.rows = nil
        copy.sets = t.sets; copy.repsMin = t.repsMin; copy.repsMax = t.repsMax; copy.weight = t.weight
        return copy
    }

    /// L'esercizio con le sue serie previste: i vecchi campi seguono (`summarizeRows`); senza serie `rows` si toglie. Fixture program-days.json.
    static func withRows(_ item: TemplateItem, _ rows: [PlanRow]) -> TemplateItem {
        let t = summarizeRows(rows)
        var copy = item
        copy.sets = t.sets; copy.repsMin = t.repsMin; copy.repsMax = t.repsMax; copy.weight = t.weight
        copy.rows = rows.isEmpty ? nil : rows
        return copy
    }

    /// La serie che «Aggiungi serie» mette in fondo: i valori dell'ultima, come serie normale; senza righe, una vuota.
    static func nextRow(_ rows: [PlanRow], id: UUID = UUID()) -> PlanRow {
        guard var row = rows.last else { return PlanRow(id: id) }
        row.id = id
        row.type = .normal
        return row
    }

    // MARK: - Schede e giorni: dove finisce un giorno spostato (`placeDays` in common/plan.ts, fixture program-days.json)

    struct DayPlace: Equatable { var id: String; var program: String; var weekday: Int; var sortIndex: Int }

    /// Il giorno della settimana che un giorno spostato in un'altra scheda può tenere: solo se quella ha giorni fissi e nessun altro lo ha già.
    static func weekday(_ weekday: Int, useDays: Bool, taken: [Int]) -> Int { useDays && weekday >= 0 && !taken.contains(weekday) ? weekday : -1 }

    /// Dopo un riordino: `order` è l'elenco piatto delle schede (intestazioni) e dei loro giorni, come si vede. Ogni giorno va nella scheda
    /// dell'intestazione sopra di lui (prima della prima, nella prima scheda); `sortIndex` è la sua posizione fra i giorni.
    static func placeDays(order: [String], days: [(id: String, program: String, weekday: Int)], programs: [(id: String, useDays: Bool)]) -> [DayPlace] {
        let progs = Dictionary(programs.map { ($0.id, $0.useDays) }, uniquingKeysWith: { $1 })
        let byId = Dictionary(days.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        var current = programs.first?.id ?? ""
        var placed: [(id: String, program: String)] = []
        for id in order {
            if progs[id] != nil { current = id } else if byId[id] != nil { placed.append((id, current)) }
        }
        var taken: [String: [Int]] = [:]
        for p in placed where byId[p.id]!.program == p.program { taken[p.program, default: []].append(byId[p.id]!.weekday) }
        return placed.enumerated().map { index, p in
            let d = byId[p.id]!
            if d.program == p.program { return DayPlace(id: p.id, program: p.program, weekday: d.weekday, sortIndex: index) }
            let w = weekday(d.weekday, useDays: progs[p.program] ?? false, taken: taken[p.program] ?? [])
            taken[p.program, default: []].append(w)
            return DayPlace(id: p.id, program: p.program, weekday: w, sortIndex: index)
        }
    }

    // MARK: - Superset: le righe di fila con lo stesso numero (1...20). Stessi conti di `common/plan.ts`, fixture plan.json.

    /// Un gruppo che resta con una riga sola non è più un superset: gli si toglie il numero.
    private static func droppingLoneSupersets(_ list: [TemplateItem]) -> [TemplateItem] {
        var count: [Int: Int] = [:]
        for i in list { if let n = i.superset { count[n, default: 0] += 1 } }
        return list.map { i in
            guard let n = i.superset, count[n, default: 0] <= 1 else { return i }
            var copy = i
            copy.superset = nil
            return copy
        }
    }

    /// Mette `exercises` (due o più) nello stesso superset. Il numero è quello del primo di loro che già ne ha uno, altrimenti il più
    /// piccolo libero; entrano nel gruppo anche gli altri che avevano quel numero. Il gruppo si ricompone di fila, al posto del primo
    /// dei suoi membri; i gruppi che perdono righe e restano con una sola perdono il numero. Meno di due esercizi in lista: niente.
    static func joiningSuperset(_ list: [TemplateItem], _ exercises: [UUID]) -> [TemplateItem] {
        let chosen = list.filter { exercises.contains($0.exercise) }
        guard chosen.count >= 2 else { return list }
        let used = Set(list.compactMap(\.superset))
        guard let n = chosen.compactMap(\.superset).first ?? (1...20).first(where: { !used.contains($0) }) else { return list }
        func inGroup(_ i: TemplateItem) -> Bool { i.superset == n || exercises.contains(i.exercise) }
        let group = list.filter(inGroup).map { i -> TemplateItem in var c = i; c.superset = n; return c }
        let first = list.firstIndex(where: inGroup) ?? 0
        let rest = list.filter { !inGroup($0) }
        return droppingLoneSupersets(Array(rest.prefix(first)) + group + Array(rest.dropFirst(first)))
    }

    /// Toglie l'esercizio dal suo superset: va subito dopo gli altri del gruppo, senza numero; se ne resta uno solo perde il numero anche lui.
    static func leavingSuperset(_ list: [TemplateItem], _ exercise: UUID) -> [TemplateItem] {
        guard let i = list.firstIndex(where: { $0.exercise == exercise }), let n = list[i].superset else { return list }
        var me = list[i]
        me.superset = nil
        var rest = list
        rest.remove(at: i)
        let last = rest.lastIndex { $0.superset == n }
        let at = last.map { $0 + 1 } ?? i
        rest.insert(me, at: at)
        return droppingLoneSupersets(rest)
    }

    /// Le righe `local` (fatte da un'app che non conosce i campi nuovi, e quindi senza) riprendono da `server` recupero, nota,
    /// superset e serie previste, senza toccare ciò che hanno già. Come sul server (`keepNew` in server/store.ts): le righe si
    /// abbinano per esercizio, l'n-esima con l'n-esima, e le serie previste solo se l'obiettivo è invariato.
    static func fillingNewFields(_ local: [TemplateItem], from server: [TemplateItem]) -> [TemplateItem] {
        var used: [UUID: Int] = [:]
        return local.map { item in
            let n = used[item.exercise, default: 0]
            used[item.exercise] = n + 1
            guard let old = server.filter({ $0.exercise == item.exercise }).dropFirst(n).first else { return item }
            var out = item
            if out.rest == nil { out.rest = old.rest }
            if out.note == nil { out.note = old.note }
            if out.superset == nil { out.superset = old.superset }
            if out.today == nil { out.today = old.today }
            let sameTargets = item.sets == old.sets && item.repsMin == old.repsMin && item.repsMax == old.repsMax && item.weight == old.weight
            if out.rows == nil, sameTargets { out.rows = old.rows }
            return out
        }
    }
}
