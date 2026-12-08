import Foundation
import Observation
import SwiftData

/// I riassunti degli allenamenti conclusi (`Statistics.Digest`) per «Me», Statistiche e Calendario (HEVY fasi 3 e 4).
/// Si ricalcolano una volta dopo ogni raffica di salvataggi, su un contesto a parte e fuori dal main actor: le viste leggono
/// `digests` e chiamano le funzioni pure di `Statistics`. Niente di questo si salva.
@MainActor
@Observable
final class StatisticsStore {

    static let shared = StatisticsStore()

    /// Dal più recente. Vuoto finché il primo calcolo non è finito (o se non c'è nessun allenamento concluso).
    private(set) var digests: [Statistics.Digest] = []
    /// Sale a ogni ricalcolo: le viste lo usano come chiave dei loro calcoli (`.task(id:)`).
    private(set) var generation = 0

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var debounce: Task<Void, Never>?
    @ObservationIgnored private var running: Task<Void, Never>?

    func configure(container: ModelContainer) {
        self.container = container
        if observer == nil {
            observer = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
                Task { @MainActor in StatisticsStore.shared.schedule() }
            }
        }
        refresh()
    }

    private func schedule() {
        debounce?.cancel()
        debounce = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { refresh() }
        }
    }

    func refresh() {
        guard let container else { return }
        running?.cancel()
        running = Task {
            let result = await Task.detached(priority: .utility) { Self.compute(container) }.value
            if !Task.isCancelled { digests = result; generation += 1 }
        }
    }

    /// Un esercizio come lo vedono le statistiche: i suoi muscoli (il principale per primo), il gruppo e come si misura.
    private struct Info { var muscles: [String]; var group: String; var measure: Measure }

    nonisolated private static func compute(_ container: ModelContainer) -> [Statistics.Digest] {
        let context = ModelContext(container)
        let workouts = ((try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil }))) ?? []).sorted { $0.date > $1.date }
        guard !workouts.isEmpty else { return [] }
        let exercises = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let info = Dictionary(exercises.map { ($0.uuid.uuidString, Info(muscles: $0.figureMuscles.map(\.rawValue), group: $0.muscleGroupRaw, measure: $0.measure)) },
                              uniquingKeysWith: { a, _ in a })
        let weighIns = ((try? context.fetch(FetchDescriptor<BodyWeightEntry>())) ?? []).map { BodyVolume.WeighIn(date: $0.date, weight: $0.weight) }
        let lookup = Statistics.Lookup(
            musclesOf: { info[$0]?.muscles ?? [] },
            groupOf: { info[$0]?.group },
            groupOfMuscle: { MuscleId(rawValue: $0)?.group.rawValue },
            measureOf: { info[$0]?.measure ?? .weightReps })
        // `warmupInStats` sta in UserDefaults (`AppSettings`): qui si legge senza passare dal main actor
        let warmupCounts = UserDefaults.standard.object(forKey: AppSettings.warmupInStatsKey) as? Bool ?? AppSettings.Defaults.warmupInStats
        return workouts.map { w in
            let sets = w.setList.map { Statistics.SetIn(exercise: $0.exercise?.uuid.uuidString, weight: $0.weight, reps: $0.reps, isWarmup: $0.isWarmup, seconds: $0.seconds, distance: $0.distance) }
            // il volume è quello con il peso corporeo del giorno (`Workout.totalVolume`), calcolato qui con le stesse pesate
            let volume = BodyVolume.sessionVolume(date: w.date, sets: sets.map { .init(exercise: $0.exercise, weight: $0.weight, reps: $0.reps, isWarmup: $0.isWarmup) },
                                                  measureOf: { info[$0]?.measure ?? .weightReps }, weighIns: weighIns)
            return Statistics.digest(.init(id: w.uuid.uuidString, date: w.date, seconds: Int((w.duration ?? 0).rounded()), volume: volume, sets: sets), lookup, warmupCounts: warmupCounts)
        }
    }
}
