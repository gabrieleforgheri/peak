import Foundation
import SwiftData

/// Le azioni dei pulsanti della Live Activity (HEVY 8.1), nel processo dell'app: recupero −15/+15/salta e la serie prevista spuntata.
/// La serie passa da `RecordService.addSet`, come quelle del Watch; poi recupero, Live Activity e Watch si aggiornano come dopo una serie.
@MainActor
enum LiveActivityActions {
    static func register(container: ModelContainer, settings: AppSettings) {
        LiveActions.perform = { action in handle(action, context: container.mainContext, settings: settings) }
    }

    private static func handle(_ action: LiveAction, context: ModelContext, settings: AppSettings) {
        // l'allenamento in corso più recente (ordinato qui: `SortDescriptor` non è Sendable)
        let open = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil }))) ?? []
        guard let workout = open.max(by: { $0.date < $1.date }) else { return }
        switch action {
        case .shiftRest(let seconds): RestTimer.shared.shift(by: seconds)
        case .skipRest: RestTimer.shared.stop()
        case .completeSet:
            guard let p = WorkoutActivity.pending(in: workout) else { return }
            let warm = p.row.type == .warmup
            RecordService.addSet(to: workout, exercise: p.exercise, weight: p.weight, reps: p.reps, isWarmup: warm,
                                 type: SetType(raw: warm ? "" : p.row.type.rawValue), context: context)
            let rest = settings.restDuration(for: p.exercise, warmup: warm)
            if settings.restTimerEnabled, rest > 0 { RestTimer.shared.start(seconds: rest) }
            WatchBridge.shared.show(p.exercise, in: workout)
        }
        WorkoutActivity.update(for: workout, unit: settings.unit)
    }
}
