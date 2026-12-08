import Foundation
import SwiftData

/// Le operazioni sulla tabella delle serie dell'allenamento in corso (HEVY.md 1.2-1.9): gemella di `web/src/lib/live.ts`. La logica
/// (quali righe, che valori, chi viene dopo) sta in `SessionTable`; qui si scrivono il piano dell'allenamento e le serie.
/// Una spunta crea la serie con l'uuid della riga e la toglie: rispuntando torna lo stesso uuid. Il vecchio `sets` di una riga
/// diventa `rows` solo al primo tocco su un allenamento in corso (`touch`), mai per uno concluso e mai solo per averlo aperto.
@MainActor
enum SessionService {

    // MARK: - Letture

    static func sessionSet(_ s: WorkoutSet) -> SessionSet {
        SessionSet(uuid: s.uuid, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup, order: s.order, type: s.type,
                   seconds: s.seconds, distance: s.distance, singleArm: s.singleArm, rpe: s.rpe)
    }

    /// Le righe di un esercizio nell'ordine in cui si vedono (in un allenamento concluso solo le serie fatte).
    static func rows(_ workout: Workout, _ item: TemplateItem, _ exercise: Exercise) -> [SessionTable.Row] {
        let rows = SessionTable.tableRows(item, workout.sets(for: exercise).map(sessionSet))
        return workout.isActive ? rows : rows.filter { $0.set != nil }
    }

    /// Le serie della volta scorsa su questo esercizio (impostazione «precedente»: ultima volta in assoluto o nella stessa scheda).
    static func previous(_ workout: Workout, _ exercise: Exercise, fromTemplate: Bool) -> [PrevSession] {
        var all: [PrevSession] = []
        var workouts: [UUID: PrevWorkout] = [:]
        for s in exercise.setList {
            guard let w = s.workout else { continue }
            all.append(PrevSession(set: sessionSet(s), workout: w.uuid, exercise: exercise.uuid, createdAt: s.createdAt.timeIntervalSince1970))
            workouts[w.uuid] = PrevWorkout(uuid: w.uuid, date: w.date.timeIntervalSince1970, template: w.templateRaw, ended: !w.isActive)
        }
        let id = SessionTable.previousWorkout(exercise: exercise.uuid, current: (workout.uuid, workout.templateRaw), workouts: Array(workouts.values),
                                              sets: all, fromTemplate: fromTemplate)
        return SessionTable.previousSets(exercise: exercise.uuid, workout: id, sets: all)
    }

    /// Quale linea (due arti o uno) riprende una serie nuova: quella dell'ultima serie di lavoro, in questo allenamento o altrimenti in archivio.
    static func lastArm(_ workout: Workout, _ exercise: Exercise) -> Bool {
        guard exercise.limbs == .either else { return false }
        let last = workout.sets(for: exercise).last { !$0.isWarmup }
            ?? exercise.setList.filter { !$0.isWarmup }.max { $0.createdAt < $1.createdAt }
        return last?.singleArm == true
    }

    // MARK: - Piano e righe

    struct Ctx {
        let workout: Workout
        let items: [TemplateItem]
        let item: TemplateItem
        let sets: [WorkoutSet]
        let rows: [SessionTable.Row]
    }

    static func ctx(_ workout: Workout, _ exercise: Exercise, known: [UUID: Exercise]) -> Ctx? {
        let items = workout.items(exists: { known[$0] != nil })
        guard let item = items.first(where: { $0.exercise == exercise.uuid }) else { return nil }
        let sets = workout.sets(for: exercise)
        return Ctx(workout: workout, items: items, item: item, sets: sets, rows: SessionTable.tableRows(item, sets.map(sessionSet)))
    }

    /// L'esercizio con le sue righe aggiornate: i vecchi campi seguono (`summarizeRows`), un elenco vuoto si toglie.
    static func withRows(_ item: TemplateItem, _ rows: [PlanRow]) -> TemplateItem {
        var copy = item
        let t = Plan.summarizeRows(rows)
        copy.sets = t.sets; copy.repsMin = t.repsMin; copy.repsMax = t.repsMax; copy.weight = t.weight
        copy.rows = rows.isEmpty ? nil : rows
        return copy
    }

    private static func savePlan(_ c: Ctx, _ exercise: UUID, _ next: TemplateItem) {
        c.workout.plan = c.items.map { $0.exercise == exercise ? next : $0 }
    }

    private static func save(_ workout: Workout) {
        if let context = workout.modelContext, context.hasChanges { try? context.save() }
    }

    /// La riga da toccare: se è una di quelle «virtuali» del vecchio `sets` (mai scritte) di un allenamento in corso, il vecchio
    /// significato diventa `rows` adesso, al primo tocco. Mai per un allenamento concluso.
    private static func touch(_ c: Ctx, _ rowID: UUID) -> (item: TemplateItem, id: UUID, kind: SessionTable.Kind)? {
        guard let target = c.rows.first(where: { $0.id == rowID }) else { return nil }
        guard target.kind == .virtual, c.workout.isActive else { return (c.item, rowID, target.kind) }
        let sets = c.sets.map(sessionSet)
        let converted = SessionTable.convertRows(c.item, sets)
        guard let k = (0..<SessionTable.maxRows).first(where: { SessionTable.virtualID($0) == rowID }), sets.count + k < converted.count else { return nil }
        return (withRows(c.item, converted), converted[sets.count + k].id, .plan)
    }

    enum Change {
        case weight(Double?), reps(Int?), seconds(Int?), distance(Double?), type(PlanRowType)
    }

    private static func apply(_ changes: [Change], to r: PlanRow) -> PlanRow {
        var n = r
        for c in changes {
            switch c {
            case .type(let t): n.type = t
            case .weight(let w): n.weight = w
            case .reps(let v): n.repsMin = v ?? 0; n.repsMax = v ?? 0
            case .seconds(let s): n.seconds = (s ?? 0) > 0 ? s : nil
            case .distance(let d): n.distance = (d ?? 0) > 0 ? d : nil
            }
        }
        return n
    }

    /// Scrive i valori di una serie già fatta; un campo svuotato non cancella la serie (resta com'era).
    private static func patch(_ set: WorkoutSet, _ changes: [Change]) {
        for c in changes {
            switch c {
            case .weight(let w): if let w { set.weight = w }
            case .reps(let v): if let v { set.reps = v }
            case .seconds(let s): set.seconds = (s ?? 0) > 0 ? s : nil
            case .distance(let d): set.distance = (d ?? 0) > 0 ? d : nil
            case .type(let t):
                set.isWarmup = t == .warmup
                set.type = SetType(raw: t == .failure || t == .drop ? t.rawValue : "")
            }
        }
    }

    /// Cambia i valori o il tipo di una riga: la riga prevista, e la serie se è già spuntata (le due restano uguali, così togliendo la
    /// spunta non si perde nulla). Ricalcola i record se c'è una serie.
    static func edit(_ workout: Workout, _ exercise: Exercise, row rowID: UUID, _ changes: [Change], known: [UUID: Exercise]) {
        guard let c = ctx(workout, exercise, known: known), let t = touch(c, rowID), let target = c.rows.first(where: { $0.id == rowID }) else { return }
        if let s = target.set, let set = c.sets.first(where: { $0.uuid == s.uuid }) { patch(set, changes) }
        if workout.isActive, t.kind == .plan, let rows = t.item.rows {
            savePlan(c, exercise.uuid, withRows(t.item, rows.map { $0.id == t.id ? apply(changes, to: $0) : $0 }))
        }
        if target.set != nil, let context = workout.modelContext { RecordService.recompute(exercise, context: context) }
        save(workout)
    }

    // MARK: - La spunta

    enum Tick {
        case ticked(set: WorkoutSet, isRecord: Bool, type: PlanRowType)
        case unticked
        case missing(SessionTable.Field, UUID)
        case ignored
    }

    // un doppio tocco non deve spuntare e subito togliere (l'uuid della serie è quello della riga): si ignora il secondo
    private static var lastToggle: [UUID: (at: Date, ids: [UUID])] = [:]

    /// Spunta la riga (crea la serie con l'uuid della riga) o, se è già spuntata, toglie la spunta (cancella la serie).
    /// Un campo obbligatorio ancora vuoto non si riempie con uno 0: si dice quale, per metterci il cursore.
    static func toggle(_ workout: Workout, _ exercise: Exercise, row rowID: UUID, arm: Bool, prev: SessionTable.TickRef?, hint: SessionTable.Hint?, known: [UUID: Exercise]) -> Tick {
        let now = Date()
        if let last = lastToggle[exercise.uuid], now.timeIntervalSince(last.at) < 0.4, last.ids.contains(rowID) { return .ignored }
        guard workout.isActive, let c = ctx(workout, exercise, known: known), let target = c.rows.first(where: { $0.id == rowID }),
              let context = workout.modelContext else { return .ignored }
        if let s = target.set, let set = c.sets.first(where: { $0.uuid == s.uuid }) {
            lastToggle[exercise.uuid] = (now, [rowID])
            RecordService.delete(set, context: context)
            return .unticked
        }
        guard let row = target.row else { return .ignored }
        let measure = exercise.measure
        let tickRow = SessionTable.TickRow(type: row.type, weight: row.weight, repsMin: row.repsMin, repsMax: row.repsMax, seconds: row.seconds, distance: row.distance)
        let v = SessionTable.tickValues(measure, tickRow, prev: prev, hint: hint)
        guard case let .values(weight, reps, seconds, distance) = v else {
            if case let .missing(field) = v { return .missing(field, rowID) }
            return .ignored
        }
        guard let t = touch(c, rowID) else { return .ignored }
        let cols = SessionTable.columnsOf(measure)
        var written = apply([], to: t.item.rows?.first { $0.id == t.id } ?? row)
        if cols.contains(.weight) { written.weight = weight }
        if cols.contains(.reps) { written.repsMin = reps; written.repsMax = reps }
        if cols.contains(.seconds) { written.seconds = seconds }
        if cols.contains(.distance) { written.distance = distance }
        let list = t.item.rows.map { $0.map { $0.id == t.id ? written : $0 } } ?? [written]
        savePlan(c, exercise.uuid, withRows(t.item, list))
        let type = row.type
        let isRecord = RecordService.addSet(
            to: workout, exercise: exercise, weight: weight, reps: reps, isWarmup: type == .warmup, singleArm: arm, uuid: t.id,
            type: type == .failure ? .failure : type == .drop ? .drop : .normal, seconds: seconds, distance: distance,
            rpe: Pending.rpe(of: rowID) ?? Pending.rpe(of: t.id), context: context)
        lastToggle[exercise.uuid] = (now, [rowID, t.id])
        Pending.setRpe(nil, for: rowID)
        Pending.setRpe(nil, for: t.id)
        guard let set = workout.setList.first(where: { $0.uuid == t.id }) else { return .ignored }
        return .ticked(set: set, isRecord: isRecord, type: type)
    }

    /// Rende «vera» una riga virtuale del vecchio `sets` (le dà un id suo, scrivendo le serie previste) e ne dà l'id; per le altre è l'id che c'è.
    static func materialize(_ workout: Workout, _ exercise: Exercise, row rowID: UUID, known: [UUID: Exercise]) -> UUID? {
        guard let c = ctx(workout, exercise, known: known), let target = c.rows.first(where: { $0.id == rowID }), let t = touch(c, rowID) else { return nil }
        if t.kind != target.kind { savePlan(c, exercise.uuid, t.item); save(workout) }
        return t.id
    }

    /// L'RPE di una riga: sulla serie se è già spuntata, altrimenti si tiene da parte (anche chiudendo l'app) fino alla spunta.
    static func setRpe(_ workout: Workout, _ exercise: Exercise, row rowID: UUID, _ rpe: Double?, known: [UUID: Exercise]) {
        if let set = workout.setList.first(where: { $0.uuid == rowID }) { set.rpe = rpe; save(workout); return }
        if let id = materialize(workout, exercise, row: rowID, known: known) { Pending.setRpe(rpe, for: id) }
    }

    // MARK: - Aggiungere e togliere righe

    /// Una riga in più in fondo, con i valori dell'ultima serie di lavoro (in grigio: si spuntano o si cambiano). Solo in un allenamento in corso.
    @discardableResult
    static func addRow(_ workout: Workout, _ exercise: Exercise, known: [UUID: Exercise]) -> UUID? {
        guard workout.isActive, let c = ctx(workout, exercise, known: known) else { return nil }
        let base = c.item.rows ?? SessionTable.convertRows(c.item, c.sets.map(sessionSet))
        guard base.count < SessionTable.maxRows else { return nil }
        let last = base.last { $0.type != .warmup } ?? base.last
        let row = PlanRow(id: UUID(), type: .normal, weight: last?.weight, repsMin: last?.repsMin ?? 0, repsMax: last?.repsMax ?? 0,
                          seconds: last?.seconds, distance: last?.distance)
        savePlan(c, exercise.uuid, withRows(c.item, base + [row]))
        save(workout)
        return row.id
    }

    /// Il carico di arrivo proposto per il riscaldamento (HEVY 1.10, `warmupTarget` di web/src/lib/live.ts): il peso della prima riga che non è di
    /// riscaldamento, altrimenti la prima serie di lavoro della volta scorsa, altrimenti il massimale. In kg, totale.
    static func warmupTarget(_ workout: Workout, _ exercise: Exercise, fromTemplate: Bool, known: [UUID: Exercise]) -> Double? {
        if let c = ctx(workout, exercise, known: known),
           let first = c.rows.first(where: { SessionTable.rowType($0) != .warmup }),
           let w = first.set?.weight ?? first.row?.weight, w > 0 { return w }
        if let last = previous(workout, exercise, fromTemplate: fromTemplate).first(where: { !$0.set.isWarmup }), last.set.weight > 0 { return last.set.weight }
        return exercise.bestRecord.map(\.weight).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Mette le righe di riscaldamento (peso in kg, ripetizioni) in cima alla tabella dell'esercizio; in un allenamento concluso no.
    /// Dice quante ne ha messe (`insertWarmup` di web/src/lib/live.ts).
    @discardableResult
    static func insertWarmup(_ workout: Workout, _ exercise: Exercise, steps: [(weight: Double, reps: Int)], known: [UUID: Exercise]) -> Int {
        guard workout.isActive, let c = ctx(workout, exercise, known: known) else { return 0 }
        let base = c.item.rows ?? SessionTable.convertRows(c.item, c.sets.map(sessionSet))
        let add = steps.prefix(max(0, SessionTable.maxRows - base.count)).map { PlanRow(type: .warmup, weight: $0.weight, repsMin: $0.reps, repsMax: $0.reps) }
        guard !add.isEmpty else { return 0 }
        savePlan(c, exercise.uuid, withRows(c.item, add + base))
        save(workout)
        return add.count
    }

    /// Pausa e ripresa dell'allenamento in corso (HEVY 1.14).
    static func setPaused(_ workout: Workout, _ on: Bool) {
        guard workout.isActive else { return }
        workout.setPaused(on)
        save(workout)
    }

    /// Inizio e/o durata scritti a mano (HEVY 1.14, `WorkoutTime.editTimes`): la durata di uno in corso sposta l'inizio.
    static func editTimes(_ workout: Workout, date: Date?, seconds: Int?) {
        workout.editTimes(date: date, seconds: seconds)
        save(workout)
    }

    /// L'unità con cui si mostrano i pesi di un esercizio (HEVY 1.17): nil = quella delle impostazioni. I dati restano in kg.
    static func setUnit(_ exercise: Exercise, _ unit: WeightUnit?) {
        exercise.unitRaw = unit?.rawValue
        if let context = exercise.modelContext, context.hasChanges { try? context.save() }
    }

    /// Toglie la riga (e la serie, se spuntata). Un allenamento concluso non ha righe previste: si cancella solo la serie.
    static func removeRow(_ workout: Workout, _ exercise: Exercise, row rowID: UUID, known: [UUID: Exercise]) {
        guard let c = ctx(workout, exercise, known: known), let t = touch(c, rowID), let target = c.rows.first(where: { $0.id == rowID }) else { return }
        if workout.isActive, t.kind == .plan, let rows = t.item.rows { savePlan(c, exercise.uuid, withRows(t.item, rows.filter { $0.id != t.id })) }
        if let s = target.set, let set = c.sets.first(where: { $0.uuid == s.uuid }), let context = workout.modelContext {
            RecordService.delete(set, context: context)
        }
        Pending.setRpe(nil, for: rowID)
        save(workout)
    }

    // MARK: - Gli esercizi della lista

    /// Aggiunge esercizi alla lista: ognuno con tante righe quante serie l'ultima volta (stessi pesi, ripetizioni e tipi), o una riga vuota.
    static func addExercises(_ workout: Workout, _ exercises: [Exercise], fromTemplate: Bool, known: [UUID: Exercise]) -> [UUID] {
        var next = workout.items(exists: { known[$0] != nil })
        var added: [UUID] = []
        for ex in exercises where !next.contains(where: { $0.exercise == ex.uuid }) {
            let arm = lastArm(workout, ex)
            let prev = previous(workout, ex, fromTemplate: fromTemplate).map(\.set).filter { $0.singleArm == arm }
            next.append(withRows(Plan.blank(ex.uuid), SessionTable.prefillRows(prev)))
            added.append(ex.uuid)
        }
        if !added.isEmpty { workout.plan = next; save(workout) }
        return added
    }

    /// Toglie l'esercizio dalla lista, con le sue serie.
    static func removeExercise(_ workout: Workout, _ exercise: Exercise, known: [UUID: Exercise]) {
        guard let context = workout.modelContext else { return }
        let items = workout.items(exists: { known[$0] != nil })
        for set in workout.sets(for: exercise) { RecordService.delete(set, context: context) }
        workout.plan = Plan.removing(items, exercise.uuid)
        save(workout)
    }

    /// Al posto di un esercizio ne mette un altro: le serie già fatte si cancellano (le righe restano, da rifare con l'altro macchinario).
    static func replaceExercise(_ workout: Workout, from: Exercise, to: Exercise, known: [UUID: Exercise]) {
        guard let context = workout.modelContext else { return }
        let items = workout.items(exists: { known[$0] != nil })
        guard !items.contains(where: { $0.exercise == to.uuid }) else { return }
        for set in workout.sets(for: from) { RecordService.delete(set, context: context) }
        // le note erano per il macchinario di prima
        workout.plan = Plan.replacing(items, from: from.uuid, to: to.uuid).map { i in
            guard i.exercise == to.uuid else { return i }
            var c = i; c.note = nil; c.today = nil; return c
        }
        save(workout)
    }

    static func reorder(_ workout: Workout, order: [UUID], known: [UUID: Exercise]) {
        let items = workout.items(exists: { known[$0] != nil })
        workout.plan = order.flatMap { e in items.filter { $0.exercise == e } } + items.filter { !order.contains($0.exercise) }
        save(workout)
    }

    static func joinSuperset(_ workout: Workout, _ exercises: [UUID], known: [UUID: Exercise]) {
        workout.plan = Plan.joiningSuperset(workout.items(exists: { known[$0] != nil }), exercises)
        save(workout)
    }

    static func leaveSuperset(_ workout: Workout, _ exercise: UUID, known: [UUID: Exercise]) {
        workout.plan = Plan.leavingSuperset(workout.items(exists: { known[$0] != nil }), exercise)
        save(workout)
    }

    // MARK: - Recupero e note

    enum RestChoice: Equatable { case general, off, seconds(Int) }

    /// Il recupero di un macchinario: spento, quello generale o dei secondi. Vale per il macchinario e toglie quello scritto nella riga di oggi.
    static func setRest(_ workout: Workout, _ exercise: Exercise, _ choice: RestChoice, known: [UUID: Exercise]) {
        switch choice {
        case .off: exercise.restOff = true
        case .general: exercise.restOff = nil; exercise.restSeconds = 0
        case .seconds(let s): exercise.restOff = nil; exercise.restSeconds = s
        }
        if let c = ctx(workout, exercise, known: known), c.item.rest != nil {
            var next = c.item
            next.rest = nil
            savePlan(c, exercise.uuid, next)
        }
        save(workout)
    }

    enum NoteLevel: String, CaseIterable { case exercise, template, today }

    /// Una nota: fissata al macchinario, alla scheda (la riga di oggi e, subito, quella della scheda se la contiene ancora) o solo di oggi.
    static func setNote(_ workout: Workout, _ exercise: Exercise, _ level: NoteLevel, _ text: String, known: [UUID: Exercise]) {
        let v = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if level == .exercise { exercise.notes = v; save(workout); return }
        guard let c = ctx(workout, exercise, known: known) else { return }
        var next = c.item
        if level == .template { next.note = v.isEmpty ? nil : v } else { next.today = v.isEmpty ? nil : v }
        savePlan(c, exercise.uuid, next)
        if level == .template, let id = workout.templateUUID, let context = workout.modelContext {
            if let tpl = (try? context.fetch(FetchDescriptor<WorkoutTemplate>()))?.first(where: { $0.uuid == id }) {
                var items = tpl.items
                if let at = items.firstIndex(where: { $0.exercise == exercise.uuid }) { items[at].note = v.isEmpty ? nil : v; tpl.items = items }
            }
        }
        save(workout)
    }

    /// Come si scrive il peso di un macchinario: per lato o senza la sbarra (di base il totale).
    static func setWeightMode(_ workout: Workout, _ exercise: Exercise, perSide: Bool, relative: Bool) {
        exercise.perSide = perSide
        exercise.weightDisplay = relative ? "relative" : "absolute"
        save(workout)
    }

    /// Una serie già fatta con un arto solo o con due.
    static func setArm(_ workout: Workout, _ exercise: Exercise, row rowID: UUID, _ single: Bool) {
        guard let set = workout.setList.first(where: { $0.uuid == rowID }), let context = workout.modelContext else { return }
        set.singleArm = single
        RecordService.recompute(exercise, context: context)
        save(workout)
    }

    // MARK: - Cose tenute da parte (restano se l'app si chiude)

    /// L'RPE di una riga non ancora spuntata e il cronometro delle righe a tempo.
    enum Pending {
        private static let rpeKey = "peak.rpe"
        private static let swKey = "peak.sw"

        static func rpe(of row: UUID) -> Double? { (UserDefaults.standard.dictionary(forKey: rpeKey) as? [String: Double])?[row.uuidString] }

        static func setRpe(_ rpe: Double?, for row: UUID) {
            var all = (UserDefaults.standard.dictionary(forKey: rpeKey) as? [String: Double]) ?? [:]
            if let rpe { all[row.uuidString] = rpe } else { all.removeValue(forKey: row.uuidString) }
            UserDefaults.standard.set(all, forKey: rpeKey)
        }

        /// Quando è partito il cronometro di una riga, `nil` se non sta andando.
        static func stopwatch(of row: UUID) -> Date? {
            ((UserDefaults.standard.dictionary(forKey: swKey) as? [String: Double])?[row.uuidString]).map { Date(timeIntervalSince1970: $0) }
        }

        static func setStopwatch(_ start: Date?, for row: UUID) {
            var all = (UserDefaults.standard.dictionary(forKey: swKey) as? [String: Double]) ?? [:]
            if let start { all[row.uuidString] = start.timeIntervalSince1970 } else { all.removeValue(forKey: row.uuidString) }
            UserDefaults.standard.set(all, forKey: swKey)
        }
    }
}
