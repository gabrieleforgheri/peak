import ActivityKit
import Foundation
import SwiftData

/// La sessione in corso sulla schermata di blocco e nella Dynamic Island.
/// Una sola alla volta: se ne esiste già una, si aggiorna quella.
enum WorkoutActivity {

    private static var current: Activity<WorkoutActivityAttributes>? {
        Activity<WorkoutActivityAttributes>.activities.first
    }

    private static func state(for workout: Workout, unit: WeightUnit) -> WorkoutActivityAttributes.ContentState {
        let p = pending(in: workout)
        return .init(
            exercise: p?.exercise.displayName ?? workout.orderedSets.last?.exercise?.displayName ?? "",
            sets: workout.workingSetCount,
            volume: Fmt.volume(workout.totalVolume, unit: unit),
            restEnd: RestTimer.shared.end,
            next: next(for: workout),
            setLabel: p.map { String(format: "Serie %@ di %@".tr, "\($0.index + 1)", "\($0.total)") },
            pending: p.map { Fmt.setLine(weight: $0.weight, reps: $0.reps, unit: unit) }
        )
    }

    /// La serie prevista da spuntare dalla schermata di blocco (8.1): la prossima riga dell'ultimo esercizio toccato, se ne ha ancora,
    /// altrimenti del primo esercizio della lista di oggi con righe da fare. Solo per peso e ripetizioni. Peso: quello della riga, o
    /// l'ultimo usato su quell'esercizio; ripetizioni: il massimo della riga, o le ultime fatte.
    struct Pending {
        let exercise: Exercise
        let row: PlanRow
        let index: Int
        let total: Int
        let weight: Double
        let reps: Int
    }

    static func pending(in workout: Workout) -> Pending? {
        guard let context = workout.modelContext else { return nil }
        let sets = workout.setList
        let plan = workout.plan
        let last = workout.orderedSets.last?.exercise?.uuid
        let ordered = plan.filter { $0.exercise == last } + plan.filter { $0.exercise != last }
        for item in ordered {
            let rows = item.rows ?? Plan.expandItem(item)
            let k = sets.filter { $0.exercise?.uuid == item.exercise }.count
            guard k < rows.count else { continue }
            let id = item.exercise
            var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.uuid == id })
            descriptor.fetchLimit = 1
            guard let exercise = try? context.fetch(descriptor).first, exercise.measure == .weightReps else { return nil }
            let row = rows[k]
            let previous = exercise.setList.filter { !$0.isWarmup }.max { $0.createdAt < $1.createdAt }
            let weight = row.weight ?? previous?.weight ?? 0
            let reps = row.repsMax > 0 ? row.repsMax : row.repsMin > 0 ? row.repsMin : previous?.reps ?? 0
            guard reps > 0 else { return nil }
            return Pending(exercise: exercise, row: row, index: k, total: rows.count, weight: weight, reps: reps)
        }
        return nil
    }

    /// A fine recupero lo stato è «vecchio»: iOS ridisegna da solo (entro un minuto circa), anche con l'app in secondo piano, e si torna alla durata.
    private static func content(for workout: Workout, unit: WeightUnit) -> ActivityContent<WorkoutActivityAttributes.ContentState> {
        ActivityContent(state: state(for: workout, unit: unit), staleDate: RestTimer.shared.end)
    }

    /// Il primo esercizio della lista di oggi ancora senza serie.
    private static func next(for workout: Workout) -> String? {
        guard let context = workout.modelContext else { return nil }
        let done = Set(workout.setList.compactMap { $0.exercise?.uuid })
        for item in workout.plan where !done.contains(item.exercise) {
            let id = item.exercise
            var descriptor = FetchDescriptor<Exercise>(predicate: #Predicate { $0.uuid == id })
            descriptor.fetchLimit = 1
            if let exercise = try? context.fetch(descriptor).first { return exercise.displayName }
        }
        return nil
    }

    /// Avvia l'attività se manca, altrimenti la aggiorna. Va bene anche alla
    /// riapertura di una sessione, dopo che iOS l'ha chiusa.
    static func start(for workout: Workout, unit: WeightUnit) {
        guard workout.isActive, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard current == nil else { return update(for: workout, unit: unit) }
        _ = try? Activity.request(
            attributes: WorkoutActivityAttributes(startDate: workout.date, english: !Lang.isItalian, spanish: Lang.isSpanish ? true : nil),
            content: content(for: workout, unit: unit)
        )
    }

    static func update(for workout: Workout, unit: WeightUnit) {
        guard let activity = current else { return }
        let content = content(for: workout, unit: unit)
        Task { await activity.update(content) }
    }

    /// Rete di sicurezza: se nessun allenamento è in corso, la Live Activity non ha motivo di restare (un allenamento
    /// eliminato da un altro percorso, un ripristino, una sessione chiusa mentre l'app non girava). Dopo un riavvio
    /// forzato iOS la lascia dov'è: appena l'app si riapre la si allinea ai dati.
    @MainActor
    static func reconcile(context: ModelContext) {
        guard current != nil else { return }
        var descriptor = FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil })
        descriptor.fetchLimit = 1
        if (try? context.fetch(descriptor))?.isEmpty ?? false { end() }
    }

    static func end() {
        for activity in Activity<WorkoutActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
