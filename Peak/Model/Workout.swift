import Foundation
import SwiftData

/// Una sessione di allenamento.
@Model
final class Workout {
    var uuid: UUID = UUID()
    var date: Date = Date()
    /// `nil` finché la sessione è in corso.
    var endedAt: Date?
    var note: String = ""
    /// Nome dato a inizio sessione, es. "Push 1". Vuoto = si mostra la data.
    var name: String = ""
    /// Gruppi scelti a inizio sessione ("cosa alleni oggi"), come rawValue separati
    /// da virgola. Vuoto = nessun filtro.
    var focusRaw: String = ""
    /// uuid della scheda da cui è partito l'allenamento, vuoto = nessuna. La scheda può sparire: non è un legame.
    var templateRaw: String = ""
    /// La lista di oggi: copia delle righe della scheda all'avvio, poi modificata in sessione
    /// (sostituisci, togli, sposta, aggiungi). JSON di `[TemplateItem]`, vuoto = nessuna riga.
    var planRaw: String = ""

    /// Secondi di pausa già chiusi (HEVY 1.14). nil = nessuna pausa, il valore di base: non si scrive nulla.
    var paused: Int?
    /// Da quando è in pausa, solo finché lo è. nil = non in pausa.
    var pausedAt: Date?
    /// Le foto dell'allenamento (HEVY 7.x, nate nel formato 3): gli sha256 separati da virgola. Per ora solo andata e ritorno con il server
    /// e il backup, senza interfaccia. nil = nessuna.
    var photosRaw: String?
    /// Chi lo vede oltre a te: "friends", o nil = solo tu (il valore di base). Per ora solo andata e ritorno, senza interfaccia.
    var visibilityRaw: String?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.workout)
    var sets: [WorkoutSet]? = []

    init(date: Date = Date(), note: String = "") {
        self.uuid = UUID()
        self.date = date
        self.note = note
    }

    var setList: [WorkoutSet] { sets ?? [] }

    var isActive: Bool { endedAt == nil }

    var focus: Set<MuscleGroup> {
        get { Set(focusRaw.split(separator: ",").compactMap { MuscleGroup(rawValue: String($0)) }) }
        set { focusRaw = MuscleGroup.allCases.filter(newValue.contains).map(\.rawValue).joined(separator: ",") }
    }

    var plan: [TemplateItem] {
        get { TemplateItems.decode(planRaw) }
        set { planRaw = TemplateItems.encode(newValue) }
    }

    var templateUUID: UUID? { UUID(uuidString: templateRaw) }

    private var planSets: [PlanSet] {
        orderedSets.map { PlanSet(exercise: $0.exercise?.uuid, weight: $0.weight, reps: $0.reps, isWarmup: $0.isWarmup) }
    }

    /// La lista di oggi in ordine (vedi `Plan.session`). `exists`: gli esercizi che ci sono ancora.
    func items(_ mode: Plan.Mode = .view, exists: (UUID) -> Bool) -> [TemplateItem] {
        Plan.session(plan: plan, sets: planSets, exists: exists, mode: mode)
    }

    /// Le serie di lavoro fatte per esercizio.
    var doneSets: [UUID: Int] {
        Dictionary(setList.filter { !$0.isWarmup }.compactMap { $0.exercise?.uuid }.map { ($0, 1) }, uniquingKeysWith: +)
    }

    var orderedSets: [WorkoutSet] {
        setList.sorted { $0.order < $1.order }
    }

    /// Volume totale (kg × ripetizioni), riscaldamento escluso. Per gli esercizi misurati a ripetizioni, zavorra o assistenza conta
    /// anche il peso corporeo del giorno (HEVY 5.4, `BodyVolume`); tutti gli altri restano peso × ripetizioni, come sempre.
    var totalVolume: Double {
        let body = BodyVolume.bodyWeight(on: date, BodyVolume.weighIns.withLock { $0 })
        return setList.filter { !$0.isWarmup }.reduce(0) {
            $0 + BodyVolume.volume(weight: $1.weight, reps: $1.reps, measure: $1.exercise?.measure ?? .weightReps, bodyKg: body)
        }
    }

    var workingSetCount: Int {
        setList.filter { !$0.isWarmup }.count
    }

    /// Esercizi toccati nella sessione, nell'ordine in cui sono comparsi.
    var exercisesInOrder: [Exercise] {
        var seen = Set<PersistentIdentifier>()
        var result: [Exercise] = []
        for set in orderedSets {
            guard let exercise = set.exercise else { continue }
            if seen.insert(exercise.persistentModelID).inserted {
                result.append(exercise)
            }
        }
        return result
    }

    func sets(for exercise: Exercise) -> [WorkoutSet] {
        orderedSets.filter { $0.exercise?.persistentModelID == exercise.persistentModelID }
    }

    /// Gli sha256 delle foto dell'allenamento (al massimo 3, come `MAX_WORKOUT_PHOTOS`).
    var photoShas: [String] {
        get { (photosRaw ?? "").split(separator: ",").map(String.init) }
        set { photosRaw = newValue.isEmpty ? nil : newValue.prefix(3).joined(separator: ",") }
    }

    /// La durata in secondi: l'UNICA funzione (`WorkoutTime.seconds`, gemella di `workoutSeconds` in common/stats.ts). Di un
    /// allenamento in corso dipende da `now`; in pausa il tempo si ferma a quando è partita la pausa.
    func seconds(now: Date = Date()) -> Int {
        WorkoutTime.seconds(date: date, endedAt: endedAt, paused: paused ?? 0, pausedAt: pausedAt, now: now)
    }

    /// Solo per un allenamento concluso (nil finché è in corso).
    var duration: TimeInterval? {
        endedAt == nil ? nil : TimeInterval(seconds())
    }

    var isPaused: Bool { pausedAt != nil }

    /// Mette in pausa o riprende (la ripresa somma il tempo passato al totale delle pause).
    func setPaused(_ on: Bool, now: Date = Date()) {
        let state = WorkoutTime.Pause(paused: paused ?? 0, pausedAt: pausedAt)
        let next = on ? WorkoutTime.startPause(state, now: now) : WorkoutTime.endPause(state, now: now)
        paused = next.paused > 0 ? next.paused : nil
        pausedAt = next.pausedAt
    }

    /// Cambia a mano l'inizio e/o la durata (`WorkoutTime.editTimes`).
    func editTimes(date newDate: Date? = nil, seconds newSeconds: Int? = nil, now: Date = Date()) {
        let r = WorkoutTime.editTimes(date: date, endedAt: endedAt, paused: paused ?? 0, pausedAt: pausedAt, newDate: newDate, newSeconds: newSeconds, now: now)
        date = r.date
        endedAt = r.endedAt
    }
}
