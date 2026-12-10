import Foundation
import SwiftData

/// Come nasce e come si salva un allenamento (HEVY 4.2, 4.3, 7.1): gemello di `startWorkout`, `repeatWorkout`, `startPastWorkout` e
/// `saveWorkout` in web/src/lib/actions.ts. La chiusura resta in `WorkoutFinisher`.
@MainActor
enum WorkoutService {

    /// Un allenamento vuoto, o con i gruppi scelti.
    static func start(name: String = "", focus: Set<MuscleGroup> = [], context: ModelContext, settings: AppSettings) -> Workout {
        let workout = Workout()
        workout.name = name
        workout.focus = focus
        return begin(workout, context: context, settings: settings)
    }

    /// Da un giorno della scheda: lista già pronta (una copia), il suo nome, i gruppi presi dagli esercizi.
    static func start(template: WorkoutTemplate, context: ModelContext, settings: AppSettings) -> Workout {
        begin(make(name: template.name, template: template.uuid.uuidString, items: template.items, context: context), context: context, settings: settings)
    }

    /// «Ripeti» un allenamento concluso: uno nuovo, in corso, con gli stessi esercizi e gli obiettivi di quello che si è fatto.
    static func repeated(_ old: Workout, context: ModelContext, settings: AppSettings) -> Workout {
        begin(make(name: old.name, template: old.templateRaw, items: doneItems(old, context: context), context: context), context: context, settings: settings)
    }

    /// Un allenamento già fatto, in un giorno passato: finito, di un'ora, fino alle 13 di quel giorno (oggi: l'ora che si è appena chiusa).
    /// Poi si aggiusta dalla sessione. Non passa da `begin`: niente Live Activity, Watch o Salute.
    static func past(day: Date, context: ModelContext, now: Date = Date(), calendar: Calendar = .current) -> Workout {
        let end = min(now, calendar.date(bySettingHour: 13, minute: 0, second: 0, of: day) ?? day)
        let workout = Workout(date: end.addingTimeInterval(-3600))
        workout.endedAt = end
        context.insert(workout)
        try? context.save()
        return workout
    }

    /// Le righe pronte per «Salva come giorno» e «Ripeti»: quello che si è fatto, dove si è fatto qualcosa.
    static func doneItems(_ workout: Workout, context: ModelContext) -> [TemplateItem] {
        let known = exercises(context)
        return workout.items(.done, exists: { known[$0] != nil })
    }

    // MARK: - La pagina di salvataggio (7.1)

    struct Details {
        var name: String
        var note: String
        var photos: [String]
        var friends: Bool
        /// Vale l'ultimo toccato: l'inizio oppure la durata.
        var date: Date?
        var seconds: Int?
    }

    /// Nome, descrizione, foto, chi lo vede e, se toccati, inizio o durata. Non salva il contesto: lo fa chi chiama.
    static func apply(_ d: Details, to workout: Workout) {
        workout.name = d.name.trimmingCharacters(in: .whitespacesAndNewlines)
        workout.note = d.note
        workout.photoShas = d.photos
        workout.visibilityRaw = d.friends ? "friends" : nil
        if d.date != nil || d.seconds != nil { workout.editTimes(date: d.date, seconds: d.seconds) }
    }

    // MARK: - Il giorno di partenza (6.8)

    /// «Hai aggiunto 2 serie · 1 esercizio in più».
    static func changeLine(_ c: Plan.Changes) -> String {
        [c.extraSets == 1 ? "Hai aggiunto 1 serie" : c.extraSets > 0 ? "Hai aggiunto \(c.extraSets) serie" : "",
         c.added == 1 ? "1 esercizio in più" : c.added > 0 ? "\(c.added) esercizi in più" : "",
         c.removed == 1 ? "1 esercizio in meno" : c.removed > 0 ? "\(c.removed) esercizi in meno" : "",
         c.moved ? "Ordine cambiato" : ""].filter { !$0.isEmpty }.map(\.tr).joined(separator: " · ")
    }

    /// La scheda da cui è partito (se esiste ancora) e cosa è cambiato; nil se non è cambiato niente.
    static func templateChanges(_ workout: Workout, context: ModelContext) -> (template: WorkoutTemplate, changes: Plan.Changes)? {
        guard let id = workout.templateUUID,
              let template = (try? context.fetch(FetchDescriptor<WorkoutTemplate>()))?.first(where: { $0.uuid == id }) else { return nil }
        let known = exercises(context)
        let exists: (UUID) -> Bool = { known[$0] != nil }
        let changes = Plan.changes(today: workout.items(.targets, exists: exists), template: template.items, exists: exists, done: workout.doneSets)
        return changes.isEmpty ? nil : (template, changes)
    }

    /// Aggiorna la scheda con la lista di oggi, tenendo gli obiettivi scritti (e le serie fatte in più del previsto).
    static func update(_ template: WorkoutTemplate, from workout: Workout, context: ModelContext) {
        let known = exercises(context)
        let today = workout.items(.targets, exists: { known[$0] != nil })
        template.items = Plan.withNewRowIds(Plan.updatedItems(today: today, template: template.items, done: workout.doneSets))
        try? context.save()
    }

    // MARK: -

    private static func exercises(_ context: ModelContext) -> [UUID: Exercise] {
        Dictionary(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).map { ($0.uuid, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private static func make(name: String, template: String, items: [TemplateItem], context: ModelContext) -> Workout {
        let known = exercises(context)
        let items = items.filter { known[$0.exercise] != nil }
        let workout = Workout()
        workout.name = name
        workout.templateRaw = template
        // serie previste con id nuovi: due allenamenti dalla stessa scheda non devono creare serie con lo stesso uuid
        workout.plan = Plan.withNewRowIds(items)
        workout.focus = Set(items.compactMap { known[$0.exercise]?.muscleGroup })
        return workout
    }

    private static func begin(_ workout: Workout, context: ModelContext, settings: AppSettings) -> Workout {
        context.insert(workout)
        try? context.save()
        WorkoutActivity.start(for: workout, unit: settings.unit)
        // il Watch parte insieme (se c'è e l'interruttore è acceso): sul primo esercizio, o vuoto se la lista lo è
        WatchBridge.shared.startForNewWorkout(workout)
        Haptics.commit()
        return workout
    }
}
