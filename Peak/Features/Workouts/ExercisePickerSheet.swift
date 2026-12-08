import SwiftUI
import SwiftData

/// Selettore di macchinari, usato per aggiungere un esercizio alla sessione.
struct ExercisePickerSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @Query(sort: \Exercise.sortIndex) private var allExercises: [Exercise]
    /// Le ultime serie svolte, per proporre in cima quello che usi davvero.
    /// Con 98 macchinari a catalogo, scorrere ogni volta è il vero attrito.
    @Query private var recentSets: [WorkoutSet]

    /// I gruppi di oggi. Vuoto = tutti.
    let focus: Set<MuscleGroup>
    /// Macchinari da non proporre: quando si sostituisce, quelli già nell'allenamento.
    let hiding: Set<UUID>
    let onSelect: (Exercise) -> Void
    /// Scelta multipla (HEVY 1.13): si segnano più voci e si aggiungono con un tocco. `nil` = si sceglie una voce sola.
    let onSelectMany: (([Exercise]) -> Void)?
    @State private var picked: [Exercise] = []

    init(focus: Set<MuscleGroup> = [], hiding: Set<UUID> = [], onSelect: @escaping (Exercise) -> Void) {
        self.init(focus: focus, hiding: hiding, onSelect: onSelect, onSelectMany: nil)
    }

    init(focus: Set<MuscleGroup> = [], onSelectMany: @escaping ([Exercise]) -> Void) {
        self.init(focus: focus, hiding: [], onSelect: { _ in }, onSelectMany: onSelectMany)
    }

    private init(focus: Set<MuscleGroup>, hiding: Set<UUID>, onSelect: @escaping (Exercise) -> Void, onSelectMany: (([Exercise]) -> Void)?) {
        self.focus = focus
        self.hiding = hiding
        self.onSelect = onSelect
        self.onSelectMany = onSelectMany
        var descriptor = FetchDescriptor<WorkoutSet>(
            sortBy: [SortDescriptor(\WorkoutSet.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 80
        _recentSets = Query(descriptor)
    }

    /// Esercizi usati di recente, senza ripetizioni, dal più recente.
    private var recentExercises: [Exercise] {
        guard search.isEmpty else { return [] }
        var seen = Set<PersistentIdentifier>()
        var result: [Exercise] = []
        for set in recentSets {
            guard let exercise = set.exercise, !exercise.isArchived, isVisible(exercise) else { continue }
            if seen.insert(exercise.persistentModelID).inserted {
                result.append(exercise)
            }
            if result.count == 6 { break }
        }
        return result
    }

    @State private var search = ""
    @State private var showingNewExercise = false
    /// Scappatoia per l'esercizio fuori programma: vale solo per questo foglio.
    @State private var showAll = false

    private var isFiltering: Bool { !focus.isEmpty && !showAll }

    /// Attrezzo e muscolo (HEVY 6.5); "" = nessun filtro. Il muscolo vale se è fra quelli che lavorano. Come `passes` in web/src/lib/filters.ts.
    @State private var equipmentFilter = ""
    @State private var muscleFilter = ""
    @State private var detail: Exercise?
    private var narrowed: Bool { !equipmentFilter.isEmpty || !muscleFilter.isEmpty }
    private func passes(_ equipment: String?, _ muscles: [MuscleId]) -> Bool {
        (equipmentFilter.isEmpty || equipment == equipmentFilter) && (muscleFilter.isEmpty || muscles.contains { $0.rawValue == muscleFilter })
    }

    private func isVisible(_ exercise: Exercise) -> Bool {
        !hiding.contains(exercise.uuid) && (!isFiltering || focus.contains(exercise.muscleGroup)) && passes(exercise.equipment, exercise.figureMuscles)
    }

    private var grouped: [(group: MuscleGroup, items: [Exercise])] {
        let filtered = allExercises.filter { exercise in
            guard !exercise.isArchived, isVisible(exercise) else { return false }
            guard !search.isEmpty else { return true }
            return exercise.matches(search: search)
        }
        return MuscleGroup.allCases.compactMap { group in
            let items = filtered.filter { $0.muscleGroup == group }
            return items.isEmpty ? nil : (group, items)
        }
    }

    /// Voci del catalogo che combaciano con la ricerca e che non hai già (non archiviate), con lo stesso filtro dei gruppi di oggi.
    /// Anche solo coi filtri: «tutto ciò che si fa coi manubri» mostra anche quello che non hai ancora.
    private var catalogResults: [CatalogEntry] {
        guard !search.isEmpty || narrowed else { return [] }
        let owned = Set(allExercises.filter { !$0.isArchived }.map(\.catalogID))
        return Catalog.search(search, limit: 1000)
            .filter { !owned.contains($0.id) && (!isFiltering || focus.contains($0.muscleGroup)) && passes($0.equipment, $0.muscleIDs) }
            .prefix(30).map { $0 }
    }

    private var filters: some View {
        HStack(spacing: Theme.Space.s) {
            Picker("Attrezzo", selection: $equipmentFilter) {
                Text("Ogni attrezzo").tag("")
                ForEach(Equipment.all, id: \.self) { Text(verbatim: EquipmentNames.name($0)).tag($0) }
            }
            Picker("Muscolo", selection: $muscleFilter) {
                Text("Ogni muscolo").tag("")
                ForEach(MuscleId.allCases, id: \.self) { Text(verbatim: MuscleStyle.name($0.rawValue)).tag($0.rawValue) }
            }
            if narrowed {
                Button("Azzera i filtri") { equipmentFilter = ""; muscleFilter = "" }.font(Theme.Text.caption).buttonStyle(.plain).foregroundStyle(settings.accentColor)
            }
        }
        .pickerStyle(.menu)
        .tint(settings.accentColor)
        .font(Theme.Text.footnote)
    }

    /// Crea il macchinario dal catalogo, lo salva e lo sceglie.
    private func pick(_ entry: CatalogEntry) {
        let top = allExercises.map(\.sortIndex).max() ?? -1
        let exercise = Exercise.fromCatalog(entry, sortIndex: top + 1, unit: settings.unit, in: context)
        try? context.save()
        if onSelectMany != nil { picked.append(exercise); return }
        onSelect(exercise)
        dismiss()
    }

    /// Una voce: in scelta multipla si segna o si toglie il segno, altrimenti si sceglie e si chiude.
    private func choose(_ exercise: Exercise) {
        guard onSelectMany != nil else { onSelect(exercise); dismiss(); return }
        if let i = picked.firstIndex(where: { $0.persistentModelID == exercise.persistentModelID }) { picked.remove(at: i) } else { picked.append(exercise) }
        Haptics.tap()
    }

    private func isPicked(_ exercise: Exercise) -> Bool { picked.contains { $0.persistentModelID == exercise.persistentModelID } }

    private func catalogRow(_ entry: CatalogEntry) -> some View {
        Button {
            pick(entry)
        } label: {
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(verbatim: entry.name)
                        .font(Theme.Text.subhead)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(entry.otherName) · \(entry.muscleGroup.title.tr)")
                        .font(Theme.Text.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer()
                Image(systemName: "plus")
                    .foregroundStyle(settings.accentColor)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, Theme.Space.s)
        .padding(.horizontal, Theme.Space.m)
        .glassSurface(radius: Theme.Radius.s)
        .plainListRow()
    }

    private func listHeader(_ title: String) -> some View {
        SectionHeader(title: title)
            .textCase(nil)
            .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func exerciseRow(_ exercise: Exercise) -> some View {
        // La miniatura sta fuori dal bottone: toccarla apre la foto, non sceglie.
        HStack(spacing: 12) {
            ExerciseThumbnail(exercise: exercise, size: 32, zoomable: true)

            Button {
                choose(exercise)
            } label: {
                HStack(spacing: 12) {
                    if onSelectMany != nil {
                        Image(systemName: isPicked(exercise) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isPicked(exercise) ? settings.accentColor : Theme.textTertiary)
                    }
                    Text(exercise.displayName)
                        .font(Theme.rounded(15, .semibold))
                        .foregroundStyle(Theme.textPrimary)

                    Spacer()

                    if let max = exercise.currentMax {
                        Text(Fmt.weight(max, unit: settings.unit))
                            .font(Theme.rounded(12, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isPicked(exercise) ? .isSelected : [])

            Button { detail = exercise } label: {
                Image(systemName: "chart.bar.xaxis").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "Statistiche di \(exercise.displayName)".tr))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .glassSurface(radius: Theme.radiusSmall)
        .plainListRow()
    }

    var body: some View {
        NavigationStack {
            List {
                filters.plainListRow()
                if !recentExercises.isEmpty {
                    Section {
                        ForEach(recentExercises) { exercise in
                            exerciseRow(exercise)
                        }
                    } header: {
                        listHeader("Usati di recente")
                    }
                }

                ForEach(grouped, id: \.group) { section in
                    Section {
                        ForEach(section.items) { exercise in
                            exerciseRow(exercise)
                        }
                    } header: {
                        MuscleGroupChip(group: section.group)
                            .textCase(nil)
                            .padding(.horizontal, 2)
                    }
                }

                if !catalogResults.isEmpty {
                    Section {
                        ForEach(catalogResults) { entry in
                            catalogRow(entry)
                        }
                    } header: {
                        listHeader("Dal catalogo")
                    }
                }

                if grouped.isEmpty && catalogResults.isEmpty {
                    Text(narrowed ? "Nessun esercizio con questi filtri." : "Nessun risultato.")
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity).plainListRow()
                }

                if isFiltering {
                    Button("Mostra tutti i macchinari") {
                        withAnimation { showAll = true }
                    }
                    .font(Theme.rounded(14, .semibold))
                    .foregroundStyle(settings.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .buttonStyle(.plain)
                    .plainListRow()
                }
            }
            .listStyle(.plain)
            .screenBackground(settings.accentColor)
            .navigationTitle("Scegli macchinario")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "Cerca")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Chiudi") { dismiss() }
                }
                if let onSelectMany, !picked.isEmpty {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Aggiungi \(picked.count)") { onSelectMany(picked); dismiss() }
                            .font(Theme.Text.headline)
                            .accessibilityLabel("Aggiungi gli esercizi scelti")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingNewExercise = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Nuovo macchinario")
                }
            }
            .navigationDestination(item: $detail) { ExerciseDetailView(exercise: $0) }
            .sheet(isPresented: $showingNewExercise) {
                ExerciseEditorView(exercise: nil)
            }
        }
    }
}

/// Il nome dell'attrezzo nella lingua dell'app (stessi valori del catalogo, `Equipment.all`). Come `EQUIPMENT_NAMES` del web.
enum EquipmentNames {
    private static let names = ["barbell": "Bilanciere", "dumbbell": "Manubri", "kettlebell": "Kettlebell", "machine": "Macchina", "cable": "Cavi",
                                "smith": "Multipower", "plates": "Dischi", "bodyweight": "Corpo libero", "band": "Elastici", "cardio": "Cardio", "other": "Altro attrezzo"]
    static func name(_ id: String) -> String { (names[id] ?? id).tr }
}
