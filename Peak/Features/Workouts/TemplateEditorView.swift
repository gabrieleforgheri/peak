import SwiftUI
import SwiftData

/// Crea o modifica un giorno della scheda (HEVY 6.2): nome, icona, scheda, giorno fisso e, per ogni esercizio, una riga per serie come
/// nella tabella dell'allenamento (tipo, peso, ripetizioni o intervallo, durata o distanza), più recupero, nota e superset.
/// Come `TemplateEditor.svelte` e `PlanTable.svelte`. Un giorno vecchio, senza `rows`, si legge come `sets` righe uguali e `rows` si
/// scrive solo al primo cambio di quell'esercizio: aprirlo e chiuderlo non tocca niente.
/// Con `template == nil` il giorno è nuovo; `initialItems` lo riempie (salva come giorno).
struct TemplateEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Exercise.sortIndex) private var exercises: [Exercise]
    @Query(sort: \WorkoutTemplate.sortIndex) private var templates: [WorkoutTemplate]
    @Query(sort: \WorkoutProgram.sortIndex) private var programs: [WorkoutProgram]

    let template: WorkoutTemplate?
    var onSaved: (() -> Void)?

    @State private var name: String
    /// Tutte le righe come sono nel documento, anche quelle di un macchinario sparito (non si vedono, ma salvando non si perdono).
    @State private var items: [TemplateItem]
    @State private var showingPicker = false
    @State private var confirmingDelete = false
    @State private var isHidden = false
    @State private var icon: String
    @State private var programRaw: String
    @State private var weekday: Int
    @State private var muscleDetailExercise: Exercise?
    @State private var replacing: Exercise?
    @State private var restFor: Exercise?
    @State private var noteFor: Exercise?
    @State private var noteText = ""
    @State private var supersetFor: Exercise?
    @State private var reordering = false
    @State private var typing: (exercise: Exercise, row: Int)?
    @State private var drafts = SessionDrafts()
    @FocusState private var focus: SessionDrafts.Key?
    private let start: [TemplateItem]

    /// `program`: la scheda in cui nasce un giorno nuovo (nil = quella in uso).
    init(template: WorkoutTemplate? = nil, program: String? = nil, initialName: String = "", initialItems: [TemplateItem] = [], onSaved: (() -> Void)? = nil) {
        self.template = template
        self.onSaved = onSaved
        _name = State(initialValue: template?.name ?? initialName)
        _isHidden = State(initialValue: template?.isHidden ?? false)
        _icon = State(initialValue: template?.iconRaw ?? "")
        _programRaw = State(initialValue: template?.programRaw ?? program ?? "")
        _weekday = State(initialValue: template?.weekday ?? -1)
        // un giorno nato da un allenamento ha serie previste con id propri: quelle dell'allenamento non si riusano
        let items = template?.items ?? Plan.withNewRowIds(initialItems)
        _items = State(initialValue: items)
        start = items
    }

    private var byUUID: [UUID: Exercise] {
        Dictionary(exercises.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private var shown: [(item: TemplateItem, exercise: Exercise)] {
        let known = byUUID
        return items.compactMap { i in known[i.exercise].map { (i, $0) } }
    }

    private func itemOf(_ ex: Exercise) -> TemplateItem? { items.first { $0.exercise == ex.uuid } }

    private func set(_ ex: UUID, _ next: TemplateItem) {
        if let i = items.firstIndex(where: { $0.exercise == ex }) { items[i] = next }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.m) {
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.m) {
                            SectionHeader(title: "Nome")
                            TextField("Es. Push, Pull 1, Gambe", text: $name)
                                .font(Theme.Text.headline)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                        }
                    }

                    iconCard
                    placeCard

                    if !items.isEmpty {
                        // serie, ripetizioni e peso tornano vuoti: restano gli esercizi (utile quando il giorno nasce da un allenamento)
                        Button("Azzera i campi") { items = items.map { Plan.withRows($0, []) }; Haptics.tap() }
                            .font(Theme.Text.footnote)
                            .foregroundStyle(settings.accentColor)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    ForEach(shown, id: \.exercise.uuid) { row in exerciseCard(row.item, row.exercise) }

                    Button { showingPicker = true } label: { Label("Aggiungi esercizio", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle())
                    if shown.count > 1 {
                        Button { reordering = true } label: { Label("Riordina", systemImage: "list.bullet") }
                            .buttonStyle(SecondaryButtonStyle())
                    }

                    GlassCard {
                        Toggle("Nascondi agli amici", isOn: $isHidden)
                            .font(Theme.Text.subhead)
                            .tint(settings.accentColor)
                    }

                    if template != nil {
                        Button(role: .destructive) { confirmingDelete = true } label: { Label("Elimina giorno", systemImage: "trash") }
                            .buttonStyle(SecondaryButtonStyle(tint: Theme.negative))
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.top, Theme.Space.s)
                .padding(.bottom, Theme.Space.xl)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground(settings.accentColor)
            .navigationTitle(template == nil ? "Nuovo giorno" : "Giorno")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Salva") { save() }
                        .fontWeight(.bold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { drafts.flush(); focus = nil }
                }
            }
            .sheet(isPresented: $showingPicker) {
                ExercisePickerSheet { picked in
                    let fresh = picked.filter { e in !items.contains { $0.exercise == e.uuid } }
                    items += fresh.map { Plan.withRows(Plan.blank($0.uuid), [Plan.nextRow([])]) }
                }
            }
            .sheet(item: $replacing) { old in
                ExercisePickerSheet(hiding: Set(items.map(\.exercise))) { new in items = Plan.replacing(items, from: old.uuid, to: new.uuid) }
            }
            .sheet(item: $muscleDetailExercise) { MuscleDetailSheet(exercise: $0) }
            .sheet(isPresented: $reordering) {
                ReorderSheet(names: shown.map { ($0.exercise.uuid, $0.exercise.displayName) }) { order in
                    let by = Dictionary(items.map { ($0.exercise, $0) }, uniquingKeysWith: { a, _ in a })
                    let known = Set(order)
                    items = order.compactMap { by[$0] } + items.filter { !known.contains($0.exercise) }
                }
            }
            .sheet(item: $restFor) { ex in
                let cur = itemOf(ex)?.rest
                RestSheet(name: ex.displayName, general: settings.restSeconds, current: cur == nil ? .general : cur == 0 ? .off : .seconds(cur ?? 0)) { choice in
                    guard var item = itemOf(ex) else { return }
                    switch choice {
                    case .general: item.rest = nil
                    case .off: item.rest = 0
                    case .seconds(let s): item.rest = s
                    }
                    set(ex.uuid, item)
                }
            }
            .sheet(item: $noteFor) { ex in noteSheet(ex) }
            .sheet(item: $supersetFor) { ex in
                SupersetSheet(exercise: ex.uuid, items: shown.map(\.item), names: Dictionary(shown.map { ($0.exercise.uuid, $0.exercise.displayName) }, uniquingKeysWith: { a, _ in a }),
                              onJoin: { items = Plan.joiningSuperset(items, $0) }, onLeave: { items = Plan.leavingSuperset(items, ex.uuid) })
            }
            .sheet(isPresented: Binding(get: { typing != nil }, set: { if !$0 { typing = nil } })) {
                if let t = typing, let item = itemOf(t.exercise) {
                    let rows = rowsOf(item)
                    let labels = SessionTable.rowLabels(rows.map(\.type))
                    SetTypeSheet(title: "Serie \(t.row < labels.count ? labels[t.row].tr : "")".tr, type: t.row < rows.count ? rows[t.row].type : .normal, group: t.exercise.muscleGroup, arm: nil,
                                 onPick: { ty in edit(t.exercise, t.row) { $0.type = ty } }, onArm: { _ in }, onDetails: nil,
                                 onRemove: { write(t.exercise, baseRows(item).enumerated().filter { $0.offset != t.row }.map(\.element)) })
                }
            }
            .confirmationDialog("Eliminare questo giorno? Gli allenamenti già fatti restano.", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Elimina giorno", role: .destructive) {
                    if let template { context.delete(template) }
                    try? context.save()
                    dismiss()
                }
            }
            .onAppear { drafts.commit = { key, text in commit(key, text) } }
        }
        .presentationDetents([.large])
    }

    // MARK: - Icona, scheda e giorno

    private var iconCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Icona")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        chip(selected: icon.isEmpty, action: { icon = "" }) { Text("Automatica").font(Theme.rounded(13, .semibold)) }
                        ForEach(MuscleGroup.allCases) { g in
                            chip(selected: icon == "muscle:\(g.rawValue)", action: { icon = "muscle:\(g.rawValue)" }) {
                                Image(systemName: g.symbol).foregroundStyle(g.tint)
                            }
                        }
                        ForEach(TemplateIcon.named, id: \.name) { item in
                            chip(selected: icon == item.name, action: { icon = item.name }) { Image(systemName: item.symbol) }
                        }
                    }
                }
            }
        }
    }

    private var chosenProgram: WorkoutProgram? {
        programs.first { $0.uuid.uuidString == programRaw } ?? Programs.active(programs, settings: settings)
    }

    @ViewBuilder private var placeCard: some View {
        if programs.count > 1 || chosenProgram?.useDays == true {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    if programs.count > 1 {
                        SectionHeader(title: "Scheda")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(programs) { p in
                                    chip(selected: chosenProgram?.uuid == p.uuid, action: { programRaw = p.uuid.uuidString }) {
                                        Text(p.name).font(Theme.rounded(13, .semibold))
                                    }
                                }
                            }
                        }
                    }
                    if chosenProgram?.useDays == true {
                        SectionHeader(title: "Giorno fisso")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                chip(selected: weekday < 0, action: { weekday = -1 }) { Text("Nessuno").font(Theme.rounded(13, .semibold)) }
                                ForEach(0..<7, id: \.self) { i in
                                    chip(selected: weekday == i, action: { weekday = i }) { Text(Programs.weekdays[i]).font(Theme.rounded(13, .semibold)) }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func chip<Content: View>(selected: Bool, action: @escaping () -> Void, @ViewBuilder _ label: () -> Content) -> some View {
        Button(action: { action(); Haptics.tap() }) {
            label()
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(selected ? settings.accentColor.opacity(0.22) : Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(selected ? settings.accentColor.opacity(0.7) : Theme.stroke, lineWidth: 1))
                .foregroundStyle(selected ? settings.accentColor : Theme.textSecondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Un esercizio

    private func exerciseCard(_ item: TemplateItem, _ exercise: Exercise) -> some View {
        GlassCard(padding: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.m) {
                    if !exercise.figureMuscles.isEmpty {
                        Button { muscleDetailExercise = exercise } label: { ExerciseFigure(exercise: exercise, size: 44) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Mappa muscolare")
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text(verbatim: exercise.displayName).font(Theme.Text.title).foregroundStyle(exercise.muscleGroup.tint).lineLimit(2)
                        if let n = item.superset {
                            Text(verbatim: "\("SUPERSET".tr) \(n)").font(Theme.Text.micro).foregroundStyle(supersetColor(n))
                        }
                    }
                    Spacer(minLength: 0)
                    menu(item, exercise)
                }
                if let note = item.note, !note.isEmpty {
                    Button { noteText = note; noteFor = exercise } label: {
                        Text(verbatim: note).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                }
                Button { restFor = exercise } label: {
                    Label { Text(verbatim: "\("Recupero".tr): \(restLabel(item))") } icon: { Image(systemName: "timer") }
                        .font(Theme.Text.caption)
                        .foregroundStyle(settings.accentColor)
                        .padding(.horizontal, Theme.Space.s)
                        .frame(minHeight: 32)
                        .background(Theme.cardStrong, in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cambia il recupero")
                table(item, exercise)
            }
            .background { ExerciseCardBackground(exercise: exercise).padding(-Theme.Space.m) }
        }
        .overlay(alignment: .leading) {
            if let n = item.superset { Capsule().fill(supersetColor(n)).frame(width: Theme.Space.xs).padding(.vertical, Theme.Space.m) }
        }
    }

    private func menu(_ item: TemplateItem, _ exercise: Exercise) -> some View {
        Menu {
            Button { restFor = exercise } label: { Label("Recupero", systemImage: "timer") }
            Button { noteText = item.note ?? ""; noteFor = exercise } label: { Label(item.note == nil ? "Aggiungi nota" : "Modifica note", systemImage: "pencil") }
            if shown.count > 1 {
                Button { supersetFor = exercise } label: { Label(item.superset == nil ? "Aggiungi a superset" : "Superset", systemImage: "repeat") }
            }
            Button { replacing = exercise } label: { Label("Sostituisci", systemImage: "arrow.triangle.2.circlepath") }
            Button(role: .destructive) { items = Plan.removing(items, exercise.uuid) } label: { Label("Togli dalla lista", systemImage: "trash") }
        } label: {
            Image(systemName: "ellipsis").font(Theme.Text.headline).foregroundStyle(Theme.textSecondary).frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel("Altro")
    }

    private func restLabel(_ item: TemplateItem) -> String {
        guard let r = item.rest else { return "Generale".tr }
        return r == 0 ? "spento".tr : SessionNumber.clock(r)
    }

    private func noteSheet(_ ex: Exercise) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Resta nel giorno della scheda da cui parte l'allenamento.").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                TextField("Scrivi una nota", text: $noteText, axis: .vertical)
                    .lineLimit(3...8)
                    .font(Theme.Text.body)
                    .padding(Theme.Space.m)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
                    .accessibilityLabel("Nota")
                Spacer()
            }
            .padding(Theme.Space.l)
            .screenBackground(settings.accentColor)
            .navigationTitle(Text(verbatim: ex.displayName))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Annulla") { noteFor = nil } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Salva") {
                        if var item = itemOf(ex) {
                            let v = String(noteText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
                            item.note = v.isEmpty ? nil : v
                            set(ex.uuid, item)
                        }
                        noteFor = nil
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Le serie previste (come `PlanTable.svelte`)

    /// Quello che si vede: le righe, o `sets` righe uguali per un giorno vecchio.
    private func rowsOf(_ item: TemplateItem) -> [PlanRow] { item.rows ?? Plan.expandItem(item, ids: (0..<SessionTable.maxRows).map(SessionTable.virtualID)) }
    /// Quello su cui si scrive: al primo cambio le righe di un giorno vecchio prendono id veri.
    private func baseRows(_ item: TemplateItem) -> [PlanRow] { item.rows ?? Plan.expandItem(item) }

    private func write(_ ex: Exercise, _ rows: [PlanRow]) {
        guard let item = itemOf(ex) else { return }
        set(ex.uuid, Plan.withRows(item, rows))
    }

    private func edit(_ ex: Exercise, _ k: Int, _ change: (inout PlanRow) -> Void) {
        guard let item = itemOf(ex) else { return }
        var rows = baseRows(item)
        guard rows.indices.contains(k) else { return }
        change(&rows[k])
        if rows[k].seconds == 0 { rows[k].seconds = nil }
        if rows[k].distance == 0 { rows[k].distance = nil }
        write(ex, rows)
    }

    /// I campi si chiavano per posizione (non per id della riga): al primo cambio gli id diventano veri e il campo non deve perdere il fuoco.
    private static func key(_ ex: UUID, _ k: Int, _ f: SessionTable.Field, max: Bool = false) -> SessionDrafts.Key {
        SessionDrafts.Key(exercise: ex, row: max ? SessionTable.syntheticID("max\(k)") : SessionTable.virtualID(k), field: f)
    }

    private func commit(_ key: SessionDrafts.Key, _ text: String) {
        guard let ex = byUUID[key.exercise] else { return }
        let isMax = (0..<SessionTable.maxRows).first { SessionTable.syntheticID("max\($0)") == key.row }
        guard let k = isMax ?? (0..<SessionTable.maxRows).first(where: { SessionTable.virtualID($0) == key.row }) else { return }
        let codec = SessionWeight(ex, settings: settings)
        switch key.field {
        case .weight:
            let v = SessionNumber.parse(text)
            edit(ex, k) { $0.weight = v.flatMap { $0 == 0 && ex.measure == .weightReps ? nil : min(2000, codec.kilograms($0)) } }
        case .reps:
            let v = SessionNumber.parse(text).map { min(1000, Int($0)) }
            if isMax != nil {
                edit(ex, k) { r in
                    if let v, v > 0 { r.repsMax = v; r.repsMin = min(r.repsMin, v) } else { r.repsMax = r.repsMin }
                }
            } else {
                // un solo numero vale come intervallo piatto; il massimo non scende sotto il minimo
                edit(ex, k) { r in r.repsMin = v ?? 0; r.repsMax = max(r.repsMax, v ?? 0) }
            }
        case .seconds:
            let v = SessionNumber.parseTime(text).map { min(86400, $0) }
            edit(ex, k) { $0.seconds = v }
        case .distance:
            let v = SessionNumber.parse(text).map { min(1e6, $0) }
            edit(ex, k) { $0.distance = v }
        }
    }

    private func table(_ item: TemplateItem, _ ex: Exercise) -> some View {
        let rows = rowsOf(item)
        let labels = SessionTable.rowLabels(rows.map(\.type))
        let cols = SessionTable.columnsOf(ex.measure)
        let codec = SessionWeight(ex, settings: settings)
        let unitName = codec.unit.symbol.uppercased()
        let number = UIFontMetrics(forTextStyle: .body).scaledValue(for: 34)
        func head(_ f: SessionTable.Field) -> String {
            switch f {
            case .weight: return ex.measure == .weighted || ex.measure == .durationWeight ? "+\(unitName)" : ex.measure == .assisted ? "−\(unitName)" : unitName
            case .reps: return "RIP".tr
            case .seconds: return "TEMPO".tr
            case .distance: return "METRI".tr
            }
        }
        return VStack(spacing: Theme.Space.xs) {
            if !rows.isEmpty {
                HStack(spacing: Theme.Space.xs) {
                    Text("SERIE").frame(width: number)
                    ForEach(cols, id: \.self) { f in Text(verbatim: head(f)).frame(maxWidth: .infinity) }
                }
                .font(Theme.Text.micro)
                .foregroundStyle(Theme.textTertiary)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { k, r in
                HStack(spacing: Theme.Space.xs) {
                    Button { drafts.flush(); typing = (ex, k) } label: {
                        Text(verbatim: labels[k].tr).font(Theme.Text.subhead).foregroundStyle(SessionMarks.color(r.type)).frame(width: number, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tipo di serie")
                    ForEach(cols, id: \.self) { f in
                        let label = "\(head(f)), \("Serie".tr) \(labels[k].tr)"
                        switch f {
                        case .weight:
                            field(Self.key(ex.uuid, k, .weight), .decimal, r.weight.map { SessionNumber.format(codec.field($0)) } ?? "", "", label)
                        case .reps:
                            HStack(spacing: Theme.Space.xs) {
                                field(Self.key(ex.uuid, k, .reps), .integer, r.repsMin > 0 ? "\(r.repsMin)" : "", "", "\(label) min")
                                Text(verbatim: "–").foregroundStyle(Theme.textTertiary).accessibilityHidden(true)
                                field(Self.key(ex.uuid, k, .reps, max: true), .integer, r.repsMax > 0 && r.repsMax != r.repsMin ? "\(r.repsMax)" : "",
                                      r.repsMin > 0 ? "\(r.repsMin)" : "", "\(label) max")
                            }
                            .frame(maxWidth: .infinity)
                        case .seconds:
                            field(Self.key(ex.uuid, k, .seconds), .time, r.seconds.map(SessionNumber.clock) ?? "", "0:00", label)
                        case .distance:
                            field(Self.key(ex.uuid, k, .distance), .decimal, r.distance.map(SessionNumber.format) ?? "", "0", label)
                        }
                    }
                }
            }
            Button { write(ex, baseRows(item) + [Plan.nextRow(baseRows(item))]) } label: {
                Label("Aggiungi serie", systemImage: "plus")
                    .font(Theme.Text.subhead)
                    .foregroundStyle(ex.muscleGroup.tint)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(ex.muscleGroup.tint.opacity(0.2), in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
            }
            .buttonStyle(PressStyle())
            .disabled(rows.count >= SessionTable.maxRows)
        }
    }

    private func field(_ key: SessionDrafts.Key, _ kind: SessionField.Kind, _ value: String, _ placeholder: String, _ label: String) -> some View {
        SessionField(key: key, kind: kind, value: value, placeholder: placeholder, ticked: false, label: label, drafts: drafts, focus: $focus)
            .frame(maxWidth: .infinity)
    }

    // MARK: - Salva

    private func save() {
        drafts.flush()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let program = programs.first { $0.uuid.uuidString == programRaw } ?? Programs.current(context: context, settings: settings)
        let day = program.useDays ? weekday : -1
        if let template {
            if template.name != trimmed { template.name = trimmed }
            if items != start { template.items = items }
            if template.isHidden != isHidden { template.isHidden = isHidden }
            if template.iconRaw != icon { template.iconRaw = icon }
            if template.programRaw != program.uuid.uuidString { template.programRaw = program.uuid.uuidString }
            if template.weekday != day { template.weekday = day }
        } else {
            let top = templates.map(\.sortIndex).max() ?? -1
            let created = WorkoutTemplate(name: trimmed, items: items, sortIndex: top + 1)
            created.isHidden = isHidden
            created.iconRaw = icon
            created.programRaw = program.uuid.uuidString
            created.weekday = day
            context.insert(created)
        }
        try? context.save()
        Haptics.commit()
        onSaved?()
        dismiss()
    }
}
