import SwiftUI
import SwiftData

/// Dove porta il tocco su un allenamento: quello in corso nella sessione, uno concluso nella pagina da leggere.
/// Si decide all'apertura: chiudendo l'allenamento la sessione resta a schermo, altrimenti il riepilogo si perderebbe.
struct WorkoutDestination: View {
    let workout: Workout
    @State private var live: Bool

    init(workout: Workout) {
        self.workout = workout
        _live = State(initialValue: workout.isActive)
    }

    var body: some View {
        if live { WorkoutSessionView(workout: workout) } else { WorkoutDetailView(workout: workout) }
    }
}

/// Un allenamento concluso da leggere (HEVY 4.4), come `WorkoutDetail.svelte`: tempo, volume, serie, record, muscoli in percentuale, le serie
/// con il medaglione accanto ai record. Il menu (4.3): ripeti, modifica le serie (la sessione), i dettagli, salva come giorno, condividi, elimina.
struct WorkoutDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var active: [Workout]

    let workout: Workout

    @State private var editingSets = false
    @State private var editingDetails = false
    @State private var savingTemplate = false
    @State private var sharing: ShareCard?
    @State private var confirmingDelete = false
    @State private var showingSummary = false

    var body: some View {
        let groups = workout.exerciseSets
        let muscles = workout.musclePercent
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                Text(verbatim: Fmt.dateTime(workout.date)).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())], spacing: Theme.Space.s) {
                    StatTile(symbol: "clock", title: "Durata", value: workout.duration.map { Fmt.duration($0) } ?? "-", tint: settings.accentColor)
                    StatTile(symbol: "scalemass", title: "Volume", value: Fmt.volume(workout.totalVolume, unit: settings.unit), tint: settings.accentColor)
                    StatTile(symbol: "list.number", title: "Serie", value: "\(workout.workingSetCount)", tint: settings.accentColor)
                    StatTile(symbol: "medal", title: "Record", value: "\(workout.recordCount)", tint: settings.accentColor)
                }
                if !workout.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(verbatim: workout.note).font(Theme.Text.body).foregroundStyle(Theme.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                }
                if !workout.photoShas.isEmpty { WorkoutPhotosRow(photos: workout.photoShas) }
                if !muscles.isEmpty {
                    StatsSection(title: "Muscoli lavorati") { GlassCard { MusclePercentBars(rows: Array(muscles.prefix(8))) } }
                }
                StatsSection(title: "Esercizi") {
                    if groups.isEmpty {
                        Text("Nessuna serie in questo allenamento.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
                    }
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, g in exerciseCard(g.exercise, g.sets) }
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle(Text(verbatim: workout.titleText))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { menu(canRepeat: active.isEmpty && groups.contains { $0.exercise != nil }, canSave: groups.contains { $0.exercise != nil }) } }
        .navigationDestination(isPresented: $editingSets) { WorkoutSessionView(workout: workout) }
        .sheet(isPresented: $editingDetails) { SaveWorkoutView(workout: workout) }
        .sheet(isPresented: $savingTemplate) { TemplateEditorView(initialName: workout.name, initialItems: WorkoutService.doneItems(workout, context: context)) }
        .sheet(isPresented: $showingSummary) { WorkoutSummaryView(workout: workout) {} }
        .sheet(item: $sharing) { ShareImageSheet(card: $0) }
        .confirmSheet(isPresented: $confirmingDelete, title: "Eliminare questo allenamento e le sue serie?", confirm: "Elimina allenamento", cancel: "Annulla", tint: Theme.negative) { delete() }
    }

    private func menu(canRepeat: Bool, canSave: Bool) -> some View {
        Menu {
            if canRepeat {
                Button {
                    _ = WorkoutService.repeated(workout, context: context, settings: settings)
                    dismiss()
                    AppNav.shared.tab = .workouts
                    AppNav.shared.resumeActive = true
                } label: { Label("Ripeti", systemImage: "repeat") }
            }
            Button { editingSets = true } label: { Label("Modifica serie", systemImage: "pencil") }
            Button { editingDetails = true } label: { Label("Modifica i dettagli", systemImage: "slider.horizontal.3") }
            Button { showingSummary = true } label: { Label("Riepilogo", systemImage: "chart.bar") }
            if canSave { Button { savingTemplate = true } label: { Label("Salva come giorno", systemImage: "list.bullet") } }
            Button { sharing = workout.shareCard(settings) } label: { Label("Condividi come immagine", systemImage: "square.and.arrow.up") }
            Button(role: .destructive) { confirmingDelete = true } label: { Label("Elimina allenamento", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis.circle").frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("Altro")
    }

    private func exerciseCard(_ exercise: Exercise?, _ sets: [WorkoutSet]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if let exercise {
                    NavigationLink { ExerciseDetailView(exercise: exercise) } label: {
                        HStack {
                            Text(verbatim: exercise.displayName).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("Esercizio rimosso").font(Theme.Text.headline).foregroundStyle(Theme.textSecondary)
                }
                ForEach(Array(sets.enumerated()), id: \.element.uuid) { i, s in
                    HStack(spacing: Theme.Space.s) {
                        Text(verbatim: s.isWarmup ? "R".tr : "\(sets.prefix(i + 1).filter { !$0.isWarmup }.count)")
                            .font(Theme.Text.caption).foregroundStyle(s.isWarmup ? settings.accentColor : Theme.textSecondary).frame(minWidth: Theme.Space.xl)
                        Text(verbatim: workout.setText(s, settings)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                        Spacer(minLength: 0)
                        if s.isPersonalRecord { Image(systemName: "medal.fill").foregroundStyle(settings.accentColor).accessibilityLabel("Record") }
                    }
                    .frame(minHeight: Theme.Space.xxl)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// La cancellazione vera dopo che la pagina è sparita: finché è a schermo legge ancora il modello.
    private func delete() {
        Haptics.warning()
        dismiss()
        let context = context, workout = workout
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            RecordService.delete(workout, context: context)
        }
    }
}

/// I muscoli in percentuale: nome, barra, numero.
struct MusclePercentBars: View {
    @Environment(AppSettings.self) private var settings
    let rows: [(muscle: MuscleId, percent: Int)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Theme.Space.s, verticalSpacing: Theme.Space.s) {
            ForEach(rows, id: \.muscle) { row in
                GridRow {
                    Text(verbatim: MuscleStyle.name(row.muscle.rawValue)).font(Theme.Text.footnote).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    ProgressView(value: Double(row.percent), total: 100).tint(settings.accentColor).accessibilityHidden(true)
                    Text(verbatim: "\(row.percent)%").font(Theme.Text.footnote.monospacedDigit()).foregroundStyle(Theme.textPrimary).gridColumnAlignment(.trailing)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
