import Foundation

/// Cosa si mostra di un allenamento concluso (HEVY 4.4, 7.2, 7.3): esercizi con le loro serie, divisione dei muscoli in percentuale, serie
/// migliore, la scheda da condividere. Come `web/src/lib/workout-view.ts`.
extension Workout {

    /// Il nome sul calendario: quello dato, altrimenti i gruppi allenati, altrimenti «Allenamento».
    var calendarName: String {
        let given = name.trimmingCharacters(in: .whitespaces)
        if !given.isEmpty { return given }
        let groups = MuscleGroup.allCases.filter { focus.contains($0) }.map { $0.title.tr }
        return groups.isEmpty ? "Allenamento".tr : groups.joined(separator: ", ")
    }

    var titleText: String { name.trimmingCharacters(in: .whitespaces).isEmpty ? Fmt.dateTime(date) : name }

    /// Gli esercizi nell'ordine in cui si sono fatti, con le loro serie; quelle di un esercizio eliminato stanno insieme, in fondo, senza esercizio.
    var exerciseSets: [(exercise: Exercise?, sets: [WorkoutSet])] {
        let known = exercisesInOrder.map { (exercise: Optional($0), sets: sets(for: $0)) }
        let orphans = orderedSets.filter { $0.exercise == nil }
        return orphans.isEmpty ? known : known + [(nil, orphans)]
    }

    var recordCount: Int { setList.filter(\.isPersonalRecord).count }

    /// I muscoli lavorati in percentuale (principale una serie, secondari mezza; il riscaldamento no), dal più lavorato.
    var musclePercent: [(muscle: MuscleId, percent: Int)] {
        let totals = MuscleSets.count(setList.map { ($0.exercise?.figureMuscles.map(\.rawValue) ?? [], $0.isWarmup) })
        let sum = totals.values.reduce(0, +)
        guard sum > 0 else { return [] }
        return MuscleId.allCases.compactMap { m in
            let p = Int((totals[m.rawValue, default: 0] / sum * 100).rounded())
            return p > 0 ? (m, p) : nil
        }
        .sorted { $0.percent > $1.percent }
    }

    func setText(_ s: WorkoutSet, _ settings: AppSettings) -> String {
        guard let e = s.exercise else { return Fmt.setLine(weight: s.weight, reps: s.reps, unit: settings.unit) }
        return ExerciseText.set(e, weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance, singleArm: s.isOneLimbLine, unit: settings.unit(for: e))
    }

    /// La serie di lavoro più impegnativa, scritta come nel resto dell'app.
    func bestSetText(_ sets: [WorkoutSet], _ settings: AppSettings) -> String {
        let work = sets.filter { !$0.isWarmup }
        func load(_ s: WorkoutSet) -> Double { s.weight * Double(s.reps) + Double(s.seconds ?? 0) + (s.distance ?? 0) }
        return (work.isEmpty ? sets : work).max { load($0) < load($1) }.map { setText($0, settings) } ?? ""
    }

    /// Il paragone del peso sollevato, tradotto: «12 lavatrici». Come `LIFT_NAMES` in web/src/lib/workout-view.ts.
    var liftText: String? {
        guard let c = LiftComparison.of(volumeKg: totalVolume) else { return nil }
        let n = c.count
        let names: [String: (String, String)] = [
            "cat": ("1 gatto", "\(n) gatti"), "bicycle": ("1 bicicletta", "\(n) biciclette"), "washer": ("1 lavatrice", "\(n) lavatrici"),
            "motorbike": ("1 moto", "\(n) moto"), "piano": ("1 pianoforte", "\(n) pianoforti"), "car": ("1 utilitaria", "\(n) utilitarie"),
            "van": ("1 furgone", "\(n) furgoni"), "elephant": ("1 elefante", "\(n) elefanti"), "bus": ("1 autobus", "\(n) autobus"),
            "whale": ("1 balenottera azzurra", "\(n) balenottere azzurre")
        ]
        guard let pair = names[c.object] else { return nil }
        return (n == 1 ? pair.0 : pair.1).tr
    }

    /// I numeri e l'elenco degli esercizi: la scheda del menu «Condividi come immagine».
    func shareCard(_ settings: AppSettings) -> ShareCard {
        ShareCard(
            title: titleText, subtitle: Fmt.dateTime(date),
            stats: [.init(value: duration.map { Fmt.duration($0) } ?? "-", label: "Durata".tr), .init(value: Fmt.volume(totalVolume, unit: settings.unit), label: "Volume".tr),
                    .init(value: "\(workingSetCount)", label: "Serie".tr), .init(value: "\(recordCount)", label: "Record".tr)],
            listTitle: "Esercizi".tr,
            list: exerciseSets.compactMap { e in
                e.exercise.map { ex in .init(label: "\(ex.displayName) × \(e.sets.filter { !$0.isWarmup }.count)", value: bestSetText(e.sets, settings)) }
            }
        )
    }
}
