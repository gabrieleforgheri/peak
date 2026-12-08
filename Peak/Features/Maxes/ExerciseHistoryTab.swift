import SwiftUI

/// Lo storico (HEVY 2.4): una card per allenamento, dal più recente, con le serie di questo esercizio; il tocco apre l'allenamento.
/// Come `ExHistory.svelte`. Gli allenamenti si mostrano a blocchi: con migliaia di serie non si costruiscono tutti insieme.
struct ExerciseHistoryTab: View {
    let exercise: Exercise
    /// L'unità di questo esercizio (HEVY 1.17): la sua, altrimenti quella generale. I dati restano in kg.
    private var unit: WeightUnit { settings.unit(for: exercise) }
    let tint: Color

    @Environment(AppSettings.self) private var settings

    private struct Entry: Identifiable { let workout: Workout; let sets: [WorkoutSet]; var id: UUID { workout.uuid } }

    @State private var entries: [Entry] = []
    @State private var shown = 20

    private var signature: Int { exercise.setList.count }

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            if entries.isEmpty {
                Text("Qui compariranno le serie di questo esercizio, un allenamento per card.")
                    .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                    .frame(maxWidth: .infinity).padding(.vertical, Theme.Space.xl)
            } else {
                ForEach(entries.prefix(shown)) { entry in card(entry) }
                if shown < entries.count {
                    Button { shown += 20 } label: { Text("Mostra altri allenamenti (\(entries.count - shown))").font(Theme.Text.footnote).foregroundStyle(tint) }
                        .onAppear { shown += 20 } // il blocco dopo parte da solo quando il fondo entra in vista
                } else {
                    Text(entries.count == 1 ? "1 allenamento" : "\(entries.count) allenamenti").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .task(id: signature) { entries = Self.entries(of: exercise) }
    }

    private static func entries(of exercise: Exercise) -> [Entry] {
        var by: [UUID: (Workout, [WorkoutSet])] = [:]
        for s in exercise.setList { if let w = s.workout { by[w.uuid, default: (w, [])].1.append(s) } }
        return by.values.map { Entry(workout: $0.0, sets: $0.1.sorted { $0.order < $1.order }) }.sorted { $0.workout.date > $1.workout.date }
    }

    private func title(_ w: Workout) -> String { w.name.trimmingCharacters(in: .whitespaces).isEmpty ? Fmt.relativeDay(w.date) : w.name }

    /// «R» per il riscaldamento, altrimenti il numero della serie vera.
    private func mark(_ s: WorkoutSet, _ index: Int, _ all: [WorkoutSet]) -> String {
        s.isWarmup ? "R".tr : String(all.prefix(index + 1).filter { !$0.isWarmup }.count)
    }

    @ViewBuilder private func card(_ entry: Entry) -> some View {
        let content = GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack {
                    Text(title(entry.workout)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    Spacer(minLength: Theme.Space.s)
                    Text(Fmt.date(entry.workout.date)).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                }
                ForEach(Array(entry.sets.enumerated()), id: \.element.uuid) { i, s in
                    HStack(spacing: Theme.Space.s) {
                        Text(mark(s, i, entry.sets)).font(Theme.Text.caption).foregroundStyle(s.isWarmup ? Theme.textTertiary : Theme.textSecondary)
                            .frame(minWidth: Theme.Space.xl)
                        Text(ExerciseText.set(exercise, weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance, singleArm: s.isOneLimbLine, unit: unit))
                            .font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: Theme.Space.s)
                        if s.type == .failure { badge("Cedimento") }
                        if s.type == .drop { badge("Drop") }
                        if s.isWarmup { badge("risc.") }
                        if s.excludedFromRecords && !s.isWarmup { badge("esclusa") }
                        if s.isPersonalRecord { PRBadge() }
                    }
                }
            }
        }
        if entry.workout.isActive {
            content.accessibilityElement(children: .combine)
        } else {
            NavigationLink(value: entry.workout) { content }
                .buttonStyle(.plain)
                .accessibilityHint("Apre l'allenamento")
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(Theme.Text.micro).foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, Theme.Space.s).padding(.vertical, Theme.Space.xs)
            .background(Capsule().fill(Theme.card))
    }
}
