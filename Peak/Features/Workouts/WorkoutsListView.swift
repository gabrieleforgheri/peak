import SwiftUI
import SwiftData

struct WorkoutsListView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WorkoutTemplate.sortIndex) private var templates: [WorkoutTemplate]
    @Query(sort: \WorkoutProgram.sortIndex) private var programs: [WorkoutProgram]

    @State private var path: [Workout] = []
    @State private var reportMonth: String?
    @State private var reportYear: Int?
    @State private var editingTemplate: WorkoutTemplate?
    @State private var newDayProgram: String?
    @State private var reordering = false
    @State private var exploring = false
    /// La scheda o il giorno di cui creare un link (HEVY 9.7).
    @State private var sharing: SharingTarget?
    private struct SharingTarget: Identifiable { let kind: String; let uuid: String; let name: String; var id: String { uuid } }
    @AppStorage("peak.progOpen") private var openRaw = ""
    @Query private var exercises: [Exercise]
    @State private var editingProgram: WorkoutProgram?
    @State private var showingNewProgram = false
    @State private var choosingGoal = false
    @State private var workoutToDelete: Workout?
    /// «Workout» (le tue schede) o «Trainer» (il programma dell'allenatore), come il titolo con la freccia di Hevy.
    @AppStorage("peak.workoutMode") private var modeRaw = WorkoutMode.workout.rawValue
    @State private var startingTrainer = false
    private var mode: WorkoutMode { WorkoutMode(rawValue: modeRaw) ?? .workout }
    private var trainer: Bool { mode == .trainer }

    private let nav = AppNav.shared
    private let insights = Insights.shared
    private let sync = SyncService.shared

    private var displayName: String {
        let full = sync.credentials?.name ?? ""
        return full.split(separator: " ").first.map(String.init) ?? (full.isEmpty ? "Peak" : full)
    }

    /// Il giorno di oggi, se la scheda in uso ha i giorni fissi.
    private var todayTemplate: WorkoutTemplate? { Programs.today(program: program, templates: templates) }

    private var program: WorkoutProgram? { Programs.active(programs, settings: settings) }
    private var days: [WorkoutTemplate] { Programs.days(of: program, in: templates) }

    private var activeWorkout: Workout? { workouts.first(where: \.isActive) }

    private var hasReportNotice: Bool {
        let n = Reports.notices(StatisticsStore.shared.digests, seen: Set(settings.seenReports), today: Statistics.dayKey(Date()))
        return n.month != nil || n.year != nil
    }

    var body: some View {
        let finishedWorkouts = workouts.filter { !$0.isActive }
        NavigationStack(path: $path) {
            List {
                Section { WorkoutModeMenu(mode: Binding(get: { mode }, set: { modeRaw = $0.rawValue })).plainListRow() }

                if !trainer {
                if let s = insights.stats {
                    Section {
                        WorkoutHero(name: displayName, streak: s.streak, weekSessions: s.weekSessions, goal: s.goal, onAvatar: { nav.tab = .me }, onChangeGoal: { choosingGoal = true })
                            .appear(0)
                            .plainListRow()
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 0, trailing: 16))
                    }
                }

                // senza avvisi la riga resterebbe vuota (44 pt più i margini) e aprirebbe un buco sotto la montagna
                if hasReportNotice {
                    Section {
                        ReportNoticeCards(openMonth: { reportMonth = $0 }, openYear: { reportYear = $0 }).plainListRow()
                    }
                }
                }

                if !trainer || settings.coach != nil {
                Section {
                    startCard
                        .appear(1)
                        .plainListRow()
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
                }
                }

                if trainer {
                    trainerSections
                } else {
                Section {
                    HStack(spacing: Theme.Space.m) {
                        Button("Nuova scheda") { showingNewProgram = true }.buttonStyle(SecondaryButtonStyle())
                        Button("Esplora") { exploring = true }.buttonStyle(SecondaryButtonStyle())
                    }
                    .plainListRow()
                    CoachCard().plainListRow()
                }
                }

                if !trainer {

                Section {
                    SectionHeader(title: "Schede").plainListRow().listRowInsets(EdgeInsets(top: Theme.Space.l, leading: 16, bottom: 0, trailing: 16))
                    if blocks.isEmpty {
                        Text("Un giorno è una lista di esercizi con serie e ripetizioni: lo scegli quando inizi e li trovi già pronti.")
                            .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).plainListRow()
                    }
                    ForEach(Array(blocks.enumerated()), id: \.offset) { i, p in
                        let list = daysIn(p)
                        if let p { programHeader(p, count: list.count).plainListRow() }
                        if isOpen(p) {
                            ForEach(list) { d in dayCard(d, useDays: p?.useDays == true).appear(key: "day-\(d.uuid)").plainListRow() }
                            if list.isEmpty {
                                Text("Un giorno è una lista di esercizi con serie e ripetizioni: lo scegli quando inizi e li trovi già pronti.")
                                    .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).plainListRow()
                            }
                            Button { newDayProgram = p?.uuid.uuidString ?? "" } label: { Label("Nuovo giorno", systemImage: "plus") }
                                .buttonStyle(SecondaryButtonStyle())
                                .tourTarget(i == 0 ? "new-template" : "new-template-\(i)")
                                .plainListRow()
                        }
                    }
                }
                }
            }
            .listStyle(.plain)
            // le righe prendono l'altezza del loro contenuto: l'intestazione «Schede» non deve occupare 44 pt
            .environment(\.defaultMinListRowHeight, 1)
            .screenBackground(settings.accentColor)
            .navigationTitle("Allenamenti")
            // niente titolo grande: in cima c'è già la montagna; il titolo resta per il tasto indietro
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Workout.self) { workout in
                WorkoutDestination(workout: workout)
            }
            .navigationDestination(isPresented: $exploring) { ExploreView { exploring = false } }
            .navigationDestination(isPresented: $startingTrainer) { CoachQuestionsView(redo: false) { startingTrainer = false } }
            .navigationDestination(isPresented: Binding(get: { reportMonth != nil }, set: { if !$0 { reportMonth = nil } })) { MonthReportView(month: reportMonth) }
            .fullScreenCover(isPresented: Binding(get: { reportYear != nil }, set: { if !$0 { reportYear = nil } })) { YearReviewView(year: reportYear ?? 0) }
            .confirmationDialog("Eliminare questo allenamento e le sue serie?", isPresented: Binding(get: { workoutToDelete != nil }, set: { if !$0 { workoutToDelete = nil } }), titleVisibility: .visible) {
                Button("Elimina", role: .destructive) {
                    if let workout = workoutToDelete { delete(workout) }
                    workoutToDelete = nil
                }
            }
            .onChange(of: settings.weeklyGoal) { Insights.shared.refresh() }
            .fullScreenCover(isPresented: $choosingGoal) {
                GoalPickerView(current: settings.weeklyGoal, suggested: Stats.weeklyGoal(workouts: finishedWorkouts)) { choosingGoal = false }
            }
            .onAppear(perform: consumeNavRequests)
            .onChange(of: AppNav.shared.templateToStart) { consumeNavRequests() }
            .onChange(of: AppNav.shared.resumeActive) { consumeNavRequests() }
            .sheet(item: $editingTemplate) { template in
                TemplateEditorView(template: template)
            }
            .sheet(isPresented: Binding(get: { newDayProgram != nil }, set: { if !$0 { newDayProgram = nil } })) {
                TemplateEditorView(program: newDayProgram?.isEmpty == false ? newDayProgram : nil)
            }
            .sheet(isPresented: $reordering) { ReorderDaysSheet(programs: programs, templates: templates) }
            .sheet(item: $sharing) { ShareLinkSheet(kind: $0.kind, uuid: $0.uuid, title: $0.name) }
            .sheet(item: $editingProgram) { ProgramEditorView(program: $0) }
            .sheet(isPresented: $showingNewProgram) { ProgramEditorView() }
        }
    }

    /// Il modo «Trainer»: con un programma dell'allenatore, la sua scheda e i suoi giorni; senza, la pagina di presentazione.
    @ViewBuilder
    private var trainerSections: some View {
        if let c = settings.coach {
            Section { CoachCard().plainListRow() }
            let coachProgram = programs.first { $0.uuid.uuidString == c.program }
            if let coachProgram {
                Section {
                    ForEach(daysIn(coachProgram)) { d in dayCard(d, useDays: coachProgram.useDays).appear(key: "day-\(d.uuid)").plainListRow() }
                } header: { SectionHeader(title: "Giorni del programma").textCase(nil) }
            }
        } else {
            Section { TrainerIntro(start: { startingTrainer = true }, own: { modeRaw = WorkoutMode.workout.rawValue }).plainListRow() }
        }
    }

    // MARK: - Le schede (6.1): quella in uso per prima e aperta, le altre chiuse finché non si aprono (si ricorda quali)

    private var blocks: [WorkoutProgram?] {
        if programs.isEmpty { return Programs.days(of: nil, in: templates).isEmpty ? [] : [nil] }
        return (program.map { [$0] } ?? []) + programs.filter { $0.uuid != program?.uuid }
    }

    /// Con i giorni fissi si elencano in ordine di settimana (quelli senza giorno in fondo).
    private func daysIn(_ p: WorkoutProgram?) -> [WorkoutTemplate] {
        let d = Programs.days(of: p, in: templates)
        guard p?.useDays == true else { return d }
        func key(_ t: WorkoutTemplate) -> Int { t.weekday < 0 ? 9 : t.weekday }
        return d.enumerated().sorted { (key($0.element), $0.offset) < (key($1.element), $1.offset) }.map(\.element)
    }

    private var openMap: [String: Bool] { (try? JSONDecoder().decode([String: Bool].self, from: Data(openRaw.utf8))) ?? [:] }
    private func isOpen(_ p: WorkoutProgram?) -> Bool { p.map { openMap[$0.uuid.uuidString] ?? ($0.uuid == program?.uuid) } ?? true }
    private func toggle(_ p: WorkoutProgram) {
        var m = openMap
        m[p.uuid.uuidString] = !isOpen(p)
        openRaw = (try? JSONEncoder().encode(m)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    private func lineOf(_ d: WorkoutTemplate) -> String {
        let byId = Dictionary(exercises.map { ($0.uuid, $0.displayName) }, uniquingKeysWith: { a, _ in a })
        let names = d.items.compactMap { byId[$0.exercise] }
        return names.isEmpty ? "0 esercizi".tr : names.joined(separator: ", ")
    }

    private func weekdayName(_ w: Int) -> String { Calendar.current.shortStandaloneWeekdaySymbols[(w + 1) % 7] }

    private func programHeader(_ p: WorkoutProgram, count: Int) -> some View {
        HStack(spacing: Theme.Space.s) {
            Button { withAnimation(.snappy) { toggle(p) } } label: {
                HStack(spacing: Theme.Space.s) {
                    Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                        .rotationEffect(.degrees(isOpen(p) ? 90 : 0))
                    Text(verbatim: p.name).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if p.uuid == program?.uuid {
                        Text("In uso").font(Theme.Text.micro).foregroundStyle(settings.accentColor)
                            .padding(.horizontal, Theme.Space.s).padding(.vertical, Theme.Space.xs)
                            .background(settings.accentColor.opacity(0.16), in: Capsule())
                    }
                    Spacer(minLength: Theme.Space.s)
                    Text(verbatim: (count == 1 ? "1 giorno" : "\(count) giorni").tr).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen(p) ? Text("Aperta") : Text("Chiusa"))
            Menu {
                Button { editingProgram = p } label: { Label("Modifica scheda", systemImage: "pencil") }
                if p.uuid != program?.uuid {
                    Button { settings.activeProgram = p.uuid.uuidString; Haptics.tap() } label: { Label("Usa questa scheda", systemImage: "checkmark") }
                }
                Button { newDayProgram = p.uuid.uuidString } label: { Label("Nuovo giorno", systemImage: "plus") }
                Button { Programs.duplicate(p, context: context) } label: { Label("Duplica scheda", systemImage: "plus.square.on.square") }
                if SocialStore.shared.isAvailable {
                    Button { sharing = SharingTarget(kind: "program", uuid: p.uuid.uuidString, name: p.name) } label: { Label("Condividi con un link", systemImage: "link") }
                }
                if templates.count > 1 || programs.count > 1 {
                    Button { reordering = true } label: { Label("Riordina i giorni", systemImage: "list.bullet") }
                }
            } label: { Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44) }
            .foregroundStyle(Theme.textSecondary)
            .accessibilityLabel("Altro")
        }
    }

    private func dayCard(_ d: WorkoutTemplate, useDays: Bool) -> some View {
        GlassCard(padding: Theme.Space.m) {
            HStack(spacing: Theme.Space.s) {
                Button { editingTemplate = d } label: {
                    HStack(spacing: Theme.Space.m) {
                        TemplateIconView(icon: d.iconRaw, name: d.name, size: 18)
                            .frame(width: 36, height: 36)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous).fill(settings.accentColor.opacity(0.16)))
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            HStack(spacing: Theme.Space.s) {
                                Text(verbatim: d.name).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                if useDays {
                                    if d.weekday >= 0 {
                                        Text(verbatim: weekdayName(d.weekday)).font(Theme.Text.micro).foregroundStyle(settings.accentColor)
                                    } else {
                                        Text("Nessuno").font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                                    }
                                }
                            }
                            Text(verbatim: lineOf(d)).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button("Inizia") { startWorkout(template: d) }
                    .font(Theme.Text.caption.weight(.bold))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, Theme.Space.m)
                    .frame(minHeight: 44)
                    .background(settings.accentColor.opacity(activeWorkout == nil ? 1 : 0.35), in: Capsule())
                    .buttonStyle(.plain)
                    .disabled(activeWorkout != nil)
                    .accessibilityLabel(Text(verbatim: "Avvia \(d.name)".tr))
                    // il giro guidato parte da qui: una sessione con gli esercizi del giorno ha la serie da aggiungere e da spuntare, una vuota no
                    .background { if todayTemplate == nil, d.uuid == templates.first?.uuid { Color.clear.tourTarget("start") } }
                Menu {
                    Button { editingTemplate = d } label: { Label("Modifica", systemImage: "pencil") }
                    Button { Programs.duplicate(d, context: context) } label: { Label("Duplica giorno", systemImage: "plus.square.on.square") }
                    if SocialStore.shared.isAvailable {
                        Button { sharing = SharingTarget(kind: "template", uuid: d.uuid.uuidString, name: d.name) } label: { Label("Condividi con un link", systemImage: "link") }
                    }
                    let others = programs.filter { $0.uuid.uuidString != d.programRaw }
                    if !others.isEmpty {
                        Menu {
                            ForEach(others) { p in Button(p.name) { Programs.move(d, to: p, programs: programs, templates: templates, context: context) } }
                        } label: { Label("Sposta in un'altra scheda", systemImage: "arrow.right.square") }
                    }
                    if templates.count > 1 {
                        Button { reordering = true } label: { Label("Riordina i giorni", systemImage: "list.bullet") }
                    }
                } label: { Image(systemName: "ellipsis").frame(minWidth: 44, minHeight: 44) }
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("Altro")
            }
        }
    }

    /// La sessione in corso in una card; altrimenti il pulsante per partire, senza cornice sotto la montagna.
    @ViewBuilder
    private var startCard: some View {
        if let activeWorkout {
            GlassCard(padding: 18, tint: settings.accentColor) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(settings.accentColor)
                            .frame(width: 8, height: 8)
                        Text("SESSIONE IN CORSO")
                            .font(Theme.rounded(11, .bold))
                            .tracking(0.8)
                            .foregroundStyle(settings.accentColor)
                        Spacer()
                        Text(Fmt.dateTime(activeWorkout.date))
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }

                    if !activeWorkout.name.isEmpty {
                        Text(activeWorkout.name)
                            .font(Theme.rounded(19, .bold))
                            .foregroundStyle(Theme.textPrimary)
                    }

                    HStack(spacing: 18) {
                        MiniStat(value: "\(activeWorkout.workingSetCount)", label: "serie")
                        MiniStat(value: Fmt.volume(activeWorkout.totalVolume, unit: settings.unit), label: "volume")
                        MiniStat(value: "\(activeWorkout.exercisesInOrder.count)", label: activeWorkout.exercisesInOrder.count == 1 ? "esercizio" : "esercizi")
                    }

                    Button {
                        path.append(activeWorkout)
                    } label: {
                        Label("Riprendi allenamento", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                    .tourTarget("start")
                    // per buttare una sessione lasciata aperta senza doverci entrare
                    Button(role: .destructive) { workoutToDelete = activeWorkout } label: { Label("Elimina", systemImage: "trash") }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        } else {
            VStack(spacing: Theme.Space.m) {
                if let today = todayTemplate {
                    NextWorkoutBar(
                        title: "Avvia \(today.name)",
                        subtitle: today.items.count == 1 ? "1 esercizio" : "\(today.items.count) esercizi",
                        symbol: TemplateIcon.symbol(TemplateIcon.resolved(today.iconRaw, name: today.name))
                    ) { startWorkout(template: today) }
                    .tourTarget("start")
                    Button { startWorkout(name: "", focus: []) } label: { Label("Avvia allenamento vuoto", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle())
                } else {
                    Button { startWorkout(name: "", focus: []) } label: { Label("Avvia allenamento vuoto", systemImage: "plus") }
                        .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                        .background { if templates.isEmpty { Color.clear.tourTarget("start") } }
                }
            }
        }
    }

    /// Dall'esterno (il tutorial, un collegamento) possono chiedere di riprendere la sessione o di avviare un giorno: si fa appena questa scheda è in vista.
    private func consumeNavRequests() {
        let nav = AppNav.shared
        if nav.resumeActive {
            nav.resumeActive = false
            if let activeWorkout, path.last !== activeWorkout { path.append(activeWorkout) }
        }
        if let id = nav.templateToStart {
            nav.templateToStart = nil
            if let template = templates.first(where: { $0.uuid == id }) { startWorkout(template: template) } else { startWorkout(name: "", focus: []) }
        }
    }

    private func startWorkout(name: String, focus: Set<MuscleGroup>) {
        path.append(WorkoutService.start(name: name, focus: focus, context: context, settings: settings))
    }

    private func startWorkout(template: WorkoutTemplate) {
        path.append(WorkoutService.start(template: template, context: context, settings: settings))
    }

    private func delete(_ workout: Workout) {
        if workout.isActive { // una sessione in corso buttata da qui: via anche recupero, Live Activity e Watch
            RestTimer.shared.stop()
            WorkoutActivity.end()
            WatchBridge.shared.clear()
        }
        withAnimation {
            RecordService.delete(workout, context: context)
        }
        Haptics.warning()
    }
}

struct MiniStat: View {
    let value: String
    let label: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(Theme.rounded(15, .bold))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText()) // scorre dentro l'`animation` della sessione
            Text(label)
                .font(Theme.rounded(11, .medium))
                .foregroundStyle(Theme.textTertiary)
        }
    }
}

/// Riordina i giorni trascinando, anche da una scheda all'altra: le intestazioni delle schede restano ferme (vedi `Plan.placeDays`).
private struct ReorderDaysSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    let programs: [WorkoutProgram]
    let templates: [WorkoutTemplate]
    @State private var order: [String]

    init(programs: [WorkoutProgram], templates: [WorkoutTemplate]) {
        self.programs = programs
        self.templates = templates
        _order = State(initialValue: Programs.flat(programs, templates))
    }

    var body: some View {
        let progs = Dictionary(programs.map { ($0.uuid.uuidString, $0.name) }, uniquingKeysWith: { a, _ in a })
        let days = Dictionary(templates.map { ($0.uuid.uuidString, $0.name) }, uniquingKeysWith: { a, _ in a })
        NavigationStack {
            List {
                ForEach(order, id: \.self) { id in
                    if let name = progs[id] {
                        Text(verbatim: name).font(Theme.Text.headline).foregroundStyle(settings.accentColor).moveDisabled(true)
                    } else {
                        Text(verbatim: days[id] ?? "").font(Theme.Text.body)
                    }
                }
                .onMove { order.move(fromOffsets: $0, toOffset: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Riordina i giorni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Fine") { Programs.place(order: order, context: context); dismiss() } }
            }
        }
    }
}
