import SwiftUI

/// Record personali (HEVY 2.2) e peso migliore per ripetizioni (2.3) di una linea: ogni riga apre l'allenamento da cui viene.
/// Come `ExRecords.svelte`.
struct ExerciseRecordsCard: View {
    let exercise: Exercise
    /// L'unità di questo esercizio (HEVY 1.17): la sua, altrimenti quella generale. I dati restano in kg.
    private var unit: WeightUnit { settings.unit(for: exercise) }
    let data: ExercisePageData
    let workouts: [String: Workout]
    let oneLimb: Bool
    let tint: Color

    @Environment(AppSettings.self) private var settings
    @State private var showAllReps = false

    private let shownReps = 15

    private func name(_ kind: String) -> String {
        (kind == "best" ? ExerciseStats.bestKind(exercise.measure) : ExerciseStats.Metric(rawValue: kind) ?? .maxWeight).title
    }

    /// Il record come si legge: il massimale di sempre è la serie intera, gli altri il loro valore e sotto la serie da cui vengono.
    private func text(_ r: ExerciseStats.PersonalRecord) -> (main: String, sub: String?) {
        let perf = ExerciseText.set(exercise, weight: r.weight, reps: r.reps, seconds: r.seconds, distance: r.distance, singleArm: oneLimb, unit: unit)
        if r.kind == "best" { return (perf, nil) }
        let metric = ExerciseStats.Metric(rawValue: r.kind) ?? .maxWeight
        return (metric.text(r.value, unit: unit), r.set == nil ? nil : perf)
    }

    private func open(_ id: String?) -> Workout? {
        guard let id, let w = workouts[id], !w.isActive else { return nil }
        return w
    }

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            recordsCard
            if !data.reps.isEmpty { repsCard }
        }
    }

    private var recordsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionHeader(title: "Record personali")
                if data.records.isEmpty {
                    Text("I record compaiono con la prima serie vera: il riscaldamento e le serie escluse non contano.")
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                } else {
                    ForEach(data.records, id: \.kind) { r in
                        let t = text(r)
                        row(workout: open(r.workout), label: "\(name(r.kind)): \(t.main)") {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(name(r.kind)).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                Text(t.main).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                                if let sub = t.sub { Text(sub).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary) }
                            }
                            Spacer(minLength: Theme.Space.s)
                            VStack(alignment: .trailing, spacing: 0) {
                                Text(Fmt.date(Date(timeIntervalSince1970: r.date / 1000))).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                if r.workout == nil { Text("Registrato").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary) }
                            }
                        }
                        if r.kind != data.records.last?.kind { Divider().overlay(Theme.stroke) }
                    }
                }
            }
        }
    }

    private var repsCard: some View {
        let hidden = data.reps.filter { $0.reps > shownReps }.count
        let rows = showAllReps ? data.reps : data.reps.filter { $0.reps <= shownReps }
        return GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionHeader(title: "Peso migliore per ripetizioni")
                ForEach(rows, id: \.reps) { r in
                    let weight = Fmt.weight(r.weight, unit: unit)
                    row(workout: open(r.workout), label: "\(r.reps) rip: \(weight)") {
                        Text("\(r.reps)").font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).frame(minWidth: Theme.Space.xxl, alignment: .leading)
                        Text(weight).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: Theme.Space.s)
                        Text(Fmt.date(Date(timeIntervalSince1970: r.date / 1000))).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                    }
                    if r.reps != rows.last?.reps { Divider().overlay(Theme.stroke) }
                }
                if hidden > 0, !showAllReps {
                    Button { showAllReps = true } label: { Text("Mostra anche le altre \(hidden)").font(Theme.Text.footnote).foregroundStyle(tint) }
                }
                Text("Il peso più alto sollevato per esattamente quel numero di ripetizioni.").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    /// Una riga che apre l'allenamento, se c'è; altrimenti solo testo.
    @ViewBuilder private func row<Content: View>(workout: Workout?, label: String, @ViewBuilder content: () -> Content) -> some View {
        if let workout {
            NavigationLink(value: workout) {
                HStack(spacing: Theme.Space.s) {
                    content()
                    Image(systemName: "chevron.right").font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHint("Apre l'allenamento")
        } else {
            HStack(spacing: Theme.Space.s) { content() }.accessibilityElement(children: .combine)
        }
    }
}
