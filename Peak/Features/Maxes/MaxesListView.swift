import SwiftUI
import SwiftData

/// Schermata principale: tutti i macchinari con il massimale attuale, divisi per gruppo.
struct MaxesListView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    @Query(sort: \Exercise.sortIndex) private var allExercises: [Exercise]

    @State private var search = ""
    @State private var showingNewExercise = false
    @State private var selectedGroup: MuscleGroup?
    @State private var showingConnect = false
    private let sync = SyncService.shared

    private var visibleExercises: [Exercise] {
        allExercises.filter { exercise in
            guard !exercise.isArchived else { return false }
            if let selectedGroup, exercise.muscleGroup != selectedGroup { return false }
            guard !search.isEmpty else { return true }
            return exercise.matches(search: search)
        }
    }

    private var grouped: [(group: MuscleGroup, items: [Exercise])] {
        MuscleGroup.allCases.compactMap { group in
            let items = visibleExercises.filter { $0.muscleGroup == group }
            return items.isEmpty ? nil : (group, items)
        }
    }

    private var withMaxCount: Int {
        allExercises.filter { !$0.isArchived && !$0.twoArmRecords.isEmpty }.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                connectionBanner
                unlinkedBanner
                Group {
                    if allExercises.filter({ !$0.isArchived }).isEmpty {
                        emptyCatalog
                    } else if grouped.isEmpty {
                        ContentUnavailableView.search(text: search)
                    } else {
                        list
                    }
                }
            }
            .screenBackground(settings.accentColor)
            .navigationTitle("Macchinari")
            .toolbarTitleDisplayMode(.inlineLarge)
            .searchable(text: $search, prompt: "Cerca macchinario")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewExercise = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .bold))
                    }
                    .tourTarget("add-machine")
                    .accessibilityLabel("Nuovo macchinario")
                }
            }
            .sheet(isPresented: $showingNewExercise) {
                ExerciseEditorView(exercise: nil)
            }
            .sheet(isPresented: $showingConnect) { ConnectSheet() }
        }
    }

    /// I macchinari fuori catalogo (e non creati a mano di proposito) non entrano nelle classifiche con gli amici.
    @ViewBuilder
    private var unlinkedBanner: some View {
        let unlinked = allExercises.filter { !$0.isArchived && $0.catalogID.isEmpty && !$0.isCustom }
        if !unlinked.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(unlinked.count == 1 ? "1 macchinario fuori catalogo" : "\(unlinked.count) macchinari fuori catalogo"): aprine uno → Modifica → Collega, così entra nelle classifiche con gli amici.")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Theme.textTertiary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(unlinked) { e in
                            NavigationLink { ExerciseDetailView(exercise: e) } label: {
                                Text(e.displayName).font(Theme.rounded(12, .semibold)).lineLimit(1)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(Theme.card, in: Capsule())
                                    .overlay(Capsule().strokeBorder(Theme.stroke, lineWidth: 1))
                                    .foregroundStyle(Theme.textPrimary)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    /// Fisso finché l'iPhone non è collegato a yG (o il collegamento è scaduto): senza account i dati
    /// vivono solo qui e non compaiono sul web.
    @ViewBuilder
    private var connectionBanner: some View {
        if sync.state == .disconnected || sync.state == .expired {
            let expired = sync.state == .expired
            WarningBanner(
                symbol: expired ? "link.badge.plus" : "icloud.slash",
                title: expired ? "Collegamento a yG scaduto" : "Non sei collegato a yG",
                message: expired
                    ? "I tuoi dati restano qui, ma non si sincronizzano più finché non accedi di nuovo."
                    : "I dati sono solo su questo iPhone. Collegati per averli anche sul web e al sicuro sul server.",
                tint: settings.accentColor,
                actionTitle: expired ? "Accedi di nuovo" : "Collega a yG"
            ) {
                showingConnect = true
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
    }

    private var list: some View {
        List {
            Section {
                filterRow
                    .plainListRow()
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
            }

            ForEach(grouped, id: \.group) { section in
                Section {
                    ForEach(Array(section.items.enumerated()), id: \.element.persistentModelID) { index, exercise in
                        ZStack {
                            // NavigationLink senza la freccia di sistema: la riga
                            // è già una card e la chevron la sporcherebbe.
                            NavigationLink {
                                ExerciseDetailView(exercise: exercise)
                            } label: {
                                EmptyView()
                            }
                            .opacity(0)

                            ExerciseRow(exercise: exercise)
                        }
                        .appear(index, key: "ex-\(exercise.uuid)")
                        .plainListRow()
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                withAnimation { archive(exercise) }
                            } label: {
                                Label("Archivia", systemImage: "archivebox")
                            }
                            .tint(.orange)
                        }
                    }
                } header: {
                    HStack(spacing: 8) {
                        MuscleGroupChip(group: section.group)
                        Spacer()
                        Text("\(section.items.count)")
                            .font(Theme.rounded(12, .bold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, 2)
                    .textCase(nil)
                }
            }

            Section {
                Text("\(withMaxCount) macchinari con massimale su \(allExercises.filter { !$0.isArchived }.count)")
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 8)
                    .plainListRow()
            }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterPill(title: "Tutti", isOn: selectedGroup == nil, tint: settings.accentColor) {
                    withAnimation(.snappy) { selectedGroup = nil }
                }
                ForEach(MuscleGroup.allCases) { group in
                    FilterPill(title: group.title, isOn: selectedGroup == group, tint: group.tint) {
                        withAnimation(.snappy) {
                            selectedGroup = selectedGroup == group ? nil : group
                        }
                    }
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollClipDisabled()
    }

    private var emptyCatalog: some View {
        ContentUnavailableView {
            Label("Nessun macchinario", systemImage: "dumbbell")
        } description: {
            Text("Cerca nel catalogo e aggiungi il primo macchinario: poi gli puoi dare un nome tuo.")
        } actions: {
            Button("Aggiungi macchinario") { showingNewExercise = true }
                .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor, fullWidth: false))
        }
    }

    private func archive(_ exercise: Exercise) {
        exercise.isArchived = true
        try? context.save()
        Haptics.commit()
    }
}

// MARK: - Riga

private struct ExerciseRow: View {
    @Environment(AppSettings.self) private var settings
    let exercise: Exercise
    /// L'unità di questo esercizio (HEVY 1.17): la sua, altrimenti quella generale. I dati restano in kg.
    private var unit: WeightUnit { settings.unit(for: exercise) }

    private var best: MaxRecord? { exercise.bestRecord }

    private var warmup: Warmup.Step? { exercise.warmupPlan(unit: unit).first }

    private var deltaPercent: Double? {
        guard let best else { return nil }
        guard let previous = exercise.bestWeight(before: best.date),
              previous > 0, best.weight > previous else { return nil }
        return (best.weight - previous) / previous * 100
    }

    var body: some View {
        GlassCard(padding: 14) {
            HStack(spacing: 14) {
                ExerciseThumbnail(exercise: exercise, size: 42, zoomable: true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.displayName)
                        .font(Theme.rounded(16, .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        if let best {
                            // In palestra la cosa più utile a colpo d'occhio è con
                            // quanto scaldarsi, non quando è stato aggiornato il record.
                            if let warmup {
                                Text("Risc. \(Fmt.weight(warmup.weight, unit: unit))")
                                    .foregroundStyle(exercise.muscleGroup.tint.opacity(0.9))
                                Text("·")
                            }
                            Text(Fmt.relativeDay(best.date))
                        } else {
                            Text("Nessun massimale")
                        }
                    }
                    .font(Theme.rounded(12, .medium))
                    .foregroundStyle(Theme.textTertiary)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 4) {
                    if let best, exercise.measure != .weightReps {
                        Text(verbatim: ExerciseText.max(exercise, best, unit: unit)).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                    } else if let best {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(Fmt.weightValue(best.weight, unit: unit))
                                .font(Theme.display(21))
                                .foregroundStyle(Theme.textPrimary)
                                .contentTransition(.numericText()) // un nuovo massimale scorre invece di saltare
                                .animation(Motion.out(Motion.enter), value: best.weight)
                            Text("\(unit.symbol) × \(best.reps)")
                                .font(Theme.rounded(11, .semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        if let deltaPercent {
                            DeltaBadge(percent: deltaPercent)
                        }
                    } else {
                        Image(systemName: "plus.circle")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
        }
    }
}

// MARK: - Filtro

private struct FilterPill: View {
    let title: String
    let isOn: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Theme.rounded(13, .semibold))
                .foregroundStyle(isOn ? Theme.bg : Theme.textSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isOn ? tint : Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(isOn ? .clear : Theme.stroke, lineWidth: 1))
                .animation(Motion.out(Motion.fade), value: isOn) // i colori sfumano
        }
        .buttonStyle(PressStyle())
    }
}
