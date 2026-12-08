import SwiftUI
import SwiftData

/// La sessione di allenamento: la testata fissa, una card con la tabella delle serie per ogni esercizio, la barra del recupero in basso
/// (HEVY.md 1.1-1.9). Le operazioni sulla tabella stanno in `SessionService`, i record scattano da soli.
struct WorkoutSessionView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @Bindable var workout: Workout
    private let nav = AppNav.shared

    @Query private var allExercises: [Exercise]
    @Query private var templates: [WorkoutTemplate]
    /// Cambio di un esercizio (le sue serie già fatte si cancellano, dopo conferma).
    @State private var replacing: Exercise?
    @State private var showingSaveTemplate = false
    /// La scheda da cui si è partiti, quando a fine allenamento la lista è diversa: si chiede se aggiornarla.
    @State private var templateToUpdate: WorkoutTemplate?
    /// L'esercizio che stai facendo adesso: è quello mostrato sul Watch.
    @State private var currentExerciseID: PersistentIdentifier?
    @State private var showingPicker = false
    @State private var showingFocusPicker = false
    @State private var addSetTarget: Exercise?
    @State private var viewingExercise: Exercise?
    @State private var supersetFor: Exercise?
    @State private var reordering = false
    /// L'esercizio di una conferma (sostituisci o togli con serie già fatte) e quale delle due.
    @State private var actionTarget: Exercise?
    private var actionSets: Int { actionTarget.map { workout.sets(for: $0).count } ?? 0 }
    @State private var confirmingReplace = false
    @State private var confirmingRemove = false
    @State private var showingSummary = false
    @State private var showingFinishConfirm = false
    @State private var healthMessage: String?
    @State private var showingDeleteConfirm = false
    /// Già scritto in Salute (un secondo invio duplicherebbe l'allenamento) o in corso: lo sa `WorkoutFinisher`,
    /// che chiude anche gli allenamenti terminati dal Watch.
    private var sentToHealth: Bool { WorkoutFinisher.shared.isSent(workout) }
    private var sendingToHealth: Bool { WorkoutFinisher.shared.isSending(workout) }
    /// Le serie che c'erano già: una serie che compare e non è qui dentro è nuova (dal telefono o dal Watch).
    @State private var knownSets: Set<UUID> = []
    /// La serie dell'ultimo record e quante feste di record ci sono state (il contatore fa ripartire coriandoli, toast e riga).
    @State private var recordSet: UUID?
    @State private var recordTick = 0
    /// Quello che si digita nei campi (non si salva a ogni tasto) e il campo che ha il fuoco.
    @State private var drafts = SessionDrafts()
    @FocusState private var focus: SessionDrafts.Key?
    /// L'esercizio verso cui la pagina deve scorrere (nuovo esercizio, o il prossimo di un superset).
    @State private var scrollTarget: UUID?
    /// Durata e pausa (1.14), impostazioni dalla sessione (1.17), riscaldamento (1.10), dischi dalla tastiera (1.11).
    @State private var editingTime = false
    @State private var showingSettings = false
    @State private var warmupFor: Exercise?
    private struct PlatesTarget: Identifiable { let exercise: Exercise; let row: UUID; let total: Double; var id: UUID { row } }
    @State private var platesTarget: PlatesTarget?
    /// I record in diretta (1.15): le serie col medaglione e la striscia in alto con esercizio e tipi di record.
    @State private var liveRecordSets: Set<UUID> = []
    private struct LiveBanner: Equatable { let id = UUID(); let text: String }
    @State private var liveBanner: LiveBanner?

    private var canUseWatch: Bool {
        workout.isActive && settings.watchEnabled && WatchBridge.shared.isWatchAppInstalled
    }

    private var exerciseByUUID: [UUID: Exercise] {
        Dictionary(allExercises.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Gli esercizi di adesso, letti dal database: per le azioni che arrivano dopo una scelta o a campo chiuso, quando la copia
    /// della schermata può non conoscere un esercizio appena creato.
    private func freshKnown() -> [UUID: Exercise] {
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? allExercises
        return Dictionary(all.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// La lista di oggi: il piano (scheda o esercizi aggiunti) e, in coda, gli esercizi con serie che nel piano non ci sono.
    private func items(_ known: [UUID: Exercise]) -> [TemplateItem] {
        workout.items(exists: { known[$0] != nil })
    }

    /// Tutte le righe nell'ordine in cui si fanno (i superset vanno a giri): serve a sapere dove scorrere e quando far partire il recupero.
    private func orderItems(_ list: [TemplateItem], _ known: [UUID: Exercise]) -> [SessionTable.OrderItem] {
        list.compactMap { item in
            guard let exercise = known[item.exercise] else { return nil }
            let rows = SessionService.rows(workout, item, exercise).map {
                SessionTable.OrderRow(id: $0.id, done: $0.set != nil, type: SessionTable.rowType($0))
            }
            return SessionTable.OrderItem(exercise: item.exercise, superset: item.superset, rows: rows)
        }
    }

    /// I muscoli degli esercizi con almeno una serie fatta.
    private func workedMuscles(_ list: [TemplateItem], _ known: [UUID: Exercise]) -> [MuscleId] {
        var out: [MuscleId] = []
        for item in list {
            guard let exercise = known[item.exercise], !workout.sets(for: exercise).isEmpty else { continue }
            for m in exercise.figureMuscles where !out.contains(m) { out.append(m) }
        }
        return out
    }

    private var template: WorkoutTemplate? {
        workout.templateUUID.flatMap { id in templates.first { $0.uuid == id } }
    }

    /// Sopra la tastiera. Non è un `ToolbarItem(placement: .keyboard)`: quello galleggia sopra i campi e copre la riga che si scrive.
    private var keyboardBar: some View {
        HStack {
            if let key = focus, key.field == .weight, let exercise = freshKnown()[key.exercise] {
                Button {
                    drafts.flush()
                    focus = nil
                    platesTarget = PlatesTarget(exercise: exercise, row: key.row, total: rowWeight(exercise, key.row) ?? 0)
                } label: { Label("Dischi", systemImage: "circle.grid.2x1").frame(minHeight: 44) }
                .accessibilityHint("Mostra i dischi per questo peso")
            }
            Spacer()
            Button {
                drafts.flush()
                focus = nil
            } label: { Text("Fine").frame(minWidth: 44, minHeight: 44) }
        }
        .font(Theme.Text.headline)
        .tint(settings.accentColor)
        .padding(.horizontal, Theme.Space.l)
        .background(.ultraThinMaterial)
    }

    var body: some View {
        // Una volta sola per ridisegno: il dizionario degli esercizi e la lista di oggi (decodifica il piano e ordina le serie).
        let known = exerciseByUUID
        let list = items(known)
        let order = orderItems(list, known)
        let done = order.reduce(0) { $0 + $1.rows.filter(\.done).count }
        let total = order.reduce(0) { $0 + $1.rows.count }
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: Theme.Space.m) {
                    infoRow
                        .appear(0)

                    ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                        if let exercise = known[item.exercise] {
                            ExerciseTableCard(
                                workout: workout,
                                exercise: exercise,
                                item: item,
                                known: known,
                                templateItem: template?.items.first { $0.exercise == item.exercise },
                                hasTemplate: template != nil,
                                tourFirst: item.exercise == list.first?.exercise,
                                isCurrent: workout.isActive && exercise.persistentModelID == currentExerciseID,
                                recordSet: recordSet,
                                recordTick: recordTick,
                                liveRecords: liveRecordSets,
                                drafts: drafts,
                                focus: $focus,
                                canUseWatch: canUseWatch,
                                onTicked: { set, isRecord, type in ticked(set, isRecord, type, exercise: exercise, item: item) },
                                onChanged: { WorkoutActivity.update(for: workout, unit: settings.unit) },
                                onSelect: { select(exercise) },
                                onDetail: { viewingExercise = exercise },
                                onReorder: { reordering = true },
                                onReplace: { askReplace(exercise) },
                                onSuperset: { supersetFor = exercise },
                                onRemove: { askRemove(exercise) },
                                onAddSetSheet: { addSetTarget = exercise },
                                onStartOnWatch: { WatchBridge.shared.start(exercise, in: workout) },
                                onWarmup: { warmupFor = exercise },
                                onUnit: { SessionService.setUnit(exercise, $0) }
                            )
                            .id(item.exercise)
                            .appear(index + 1)
                        }
                    }

                    // serie il cui macchinario è stato eliminato: contano nei totali, quindi si vedono (e si possono togliere)
                    let orphans = workout.setList.filter { $0.exercise == nil }
                    if !orphans.isEmpty {
                        GlassCard(padding: 16) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Esercizio rimosso")
                                    .font(Theme.Text.subhead)
                                    .foregroundStyle(Theme.textSecondary)
                                ForEach(Array(orphans.enumerated()), id: \.element.uuid) { index, set in
                                    SetRow(index: index, set: set, pulse: 0)
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                delete(set)
                                            } label: {
                                                Label("Elimina serie", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                        }
                    }

                    if workout.isActive {
                        Button {
                            showingPicker = true
                        } label: {
                            Label("Aggiungi esercizio", systemImage: "plus")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }

                    if !list.isEmpty {
                        Button {
                            showingSaveTemplate = true
                        } label: {
                            Label("Salva come giorno", systemImage: "list.bullet")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }

                    noteCard

                    if !workout.isActive, settings.healthSyncEnabled {
                        // Serve per le sessioni chiuse prima di attivare Salute,
                        // o quando il primo invio è fallito.
                        Button {
                            sendToHealth()
                        } label: {
                            Label(
                                sentToHealth ? "Già in Salute" : sendingToHealth ? "Invio…" : "Invia a Salute",
                                systemImage: sentToHealth ? "checkmark.circle.fill" : "heart.fill"
                            )
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(sendingToHealth || sentToHealth)
                    }
                }
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.xxl)
                // una serie in più o in meno (anche dal Watch): le righe entrano e escono piano, il resto scorre di conseguenza
                .animation(.easeOut(duration: reduceMotion ? 0.15 : 0.22), value: workout.setList.count)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: focus) {
                // iOS scorre prima che compaia `keyboardBar`: finita l'animazione, quel poco che manca a vedere il campo intero
                guard let key = focus else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    if focus == key { withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(key) } }
                }
            }
            .onChange(of: scrollTarget) {
                guard let id = scrollTarget else { return }
                scrollTarget = nil
                if reduceMotion { proxy.scrollTo(id, anchor: .top) } else { withAnimation(.snappy) { proxy.scrollTo(id, anchor: .top) } }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            SessionHeader(
                workout: workout,
                done: done,
                total: total,
                muscles: workedMuscles(list, known),
                onFinish: { drafts.flush(); showingFinishConfirm = true },
                onSummary: { showingSummary = true },
                onDuration: { drafts.flush(); editingTime = true }
            )
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if workout.isActive, let restEnd = RestTimer.shared.end {
                    SessionRestBar(end: restEnd, onShift: { shiftRest(by: $0) }, onSkip: { stopRest() })
                }
                if focus != nil { keyboardBar }
            }
        }
        .tourMarks(.set, .tick)
        .onAppear { if workout.isActive { TourState.shared.inSession = true } }
        .onDisappear {
            TourState.shared.inSession = false
            drafts.flush()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: scenePhase) { if scenePhase != .active { drafts.flush() } }
        .onChange(of: focus) {
            // entrando in un campo si seleziona tutto: il numero nuovo sostituisce il vecchio
            guard focus != nil else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
            }
        }
        .confettiLayer(["record": recordTick])
        .overlay(alignment: .top) {
            if let banner = liveBanner {
                Label(banner.text, systemImage: "medal.fill")
                    .font(Theme.Text.subhead)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, Theme.Space.l)
                    .padding(.vertical, Theme.Space.m)
                    .glassSurface(radius: Theme.Radius.m)
                    .padding(.horizontal, Theme.Space.l)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityAddTraits(.isStaticText)
                    .task(id: banner.id) {
                        try? await Task.sleep(for: .seconds(3))
                        withAnimation(.snappy) { if liveBanner?.id == banner.id { liveBanner = nil } }
                    }
            }
        }
        .onAppear { applyKeepAwake() }
        .onChange(of: settings.keepAwake) { applyKeepAwake() }
        .onChange(of: workout.isActive) { applyKeepAwake() }
        .screenBackground(settings.accentColor)
        .navigationTitle(workout.name.isEmpty ? Fmt.relativeDay(workout.date) : workout.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if workout.isActive {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            SessionService.setPaused(workout, !workout.isPaused)
                        } label: {
                            Label(workout.isPaused ? "Riprendi" : "Metti in pausa", systemImage: workout.isPaused ? "play" : "pause")
                        }
                        Button {
                            showingSettings = true
                        } label: {
                            Label("Impostazioni allenamento", systemImage: "gearshape")
                        }
                        Button(role: .destructive) {
                            showingDeleteConfirm = true
                        } label: {
                            Label("Elimina allenamento", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Altro")
                }
            }
        }
        // conferme in un foglio basso nello stile dell'app: il dialogo di sistema su iOS recente nasce a metà schermo
        .confirmSheet(
            isPresented: $showingFinishConfirm,
            title: total - done == 1 ? "1 serie non spuntata non verrà registrata. Terminare l'allenamento?"
                : total > done ? "\(total - done) serie non spuntate non verranno registrate. Terminare l'allenamento?"
                : "Terminare l'allenamento?",
            confirm: "Termina",
            cancel: "Continua ad allenarti",
            tint: settings.accentColor
        ) { finish() }
        .confirmSheet(
            isPresented: $showingDeleteConfirm,
            title: "Eliminare questo allenamento e le sue serie?",
            confirm: "Elimina allenamento",
            cancel: "Annulla",
            tint: Theme.negative
        ) { deleteWorkout() }
        .confirmSheet(
            isPresented: $confirmingReplace,
            title: actionSets == 1 ? "Ha 1 serie fatta: sostituendolo si cancella. Continuare?" : "Ha \(actionSets) serie fatte: sostituendolo si cancellano. Continuare?",
            confirm: "Sostituisci",
            cancel: "Annulla",
            tint: Theme.negative
        ) { replacing = actionTarget }
        .confirmSheet(
            isPresented: $confirmingRemove,
            title: actionSets == 1 ? "Ha 1 serie fatta: togliendolo si cancella. Continuare?" : "Ha \(actionSets) serie fatte: togliendolo si cancellano. Continuare?",
            confirm: "Togli dalla lista",
            cancel: "Annulla",
            tint: Theme.negative
        ) { if let exercise = actionTarget { removeExercise(exercise) } }
        .sheet(isPresented: $showingPicker) {
            ExercisePickerSheet(focus: workout.focus, onSelectMany: { exercises in
                let added = SessionService.addExercises(workout, exercises, fromTemplate: settings.previousFrom == "template", known: freshKnown())
                if added.count < exercises.count { Haptics.warning() }
                WorkoutActivity.update(for: workout, unit: settings.unit)
                if let first = added.first, let exercise = exercises.first(where: { $0.uuid == first }) {
                    select(exercise)
                    scrollTarget = first
                }
            })
        }
        .sheet(item: $replacing) { old in
            ExercisePickerSheet(focus: workout.focus, hiding: Set(list.map(\.exercise)), onSelect: { new in
                let known = freshKnown()
                if items(known).contains(where: { $0.exercise == new.uuid }) {
                    Haptics.warning()
                } else {
                    SessionService.replaceExercise(workout, from: old, to: new, known: known)
                    WatchBridge.shared.exerciseRemoved(old.uuid)
                    WorkoutActivity.update(for: workout, unit: settings.unit)
                    select(new)
                }
            })
        }
        .sheet(item: $supersetFor) { exercise in
            SupersetSheet(
                exercise: exercise.uuid,
                items: list,
                names: Dictionary(uniqueKeysWithValues: known.map { ($0.key, $0.value.displayName) }),
                onJoin: { SessionService.joinSuperset(workout, $0, known: freshKnown()) },
                onLeave: { SessionService.leaveSuperset(workout, exercise.uuid, known: freshKnown()) }
            )
        }
        .sheet(isPresented: $reordering) {
            ReorderSheet(names: list.compactMap { i in known[i.exercise].map { (id: i.exercise, name: $0.displayName) } }) {
                SessionService.reorder(workout, order: $0, known: freshKnown())
            }
        }
        .sheet(isPresented: $showingSaveTemplate) {
            TemplateEditorView(initialName: workout.name, initialItems: workout.items(.done, exists: { known[$0] != nil }))
        }
        .sheet(item: $addSetTarget) { exercise in
            AddSetSheet(
                exercise: exercise,
                mode: .add(lastSet: lastSet(for: exercise))
            ) { weight, reps, isWarmup, singleArm in
                addSet(to: exercise, weight: weight, reps: reps, isWarmup: isWarmup, singleArm: singleArm)
            }
        }
        .sheet(item: $viewingExercise) { exercise in
            NavigationStack {
                ExerciseDetailView(exercise: exercise)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Chiudi") { viewingExercise = nil }
                        }
                    }
            }
        }
        .sheet(isPresented: $editingTime) { WorkoutTimeSheet(workout: workout) }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                TrainingSettingsView()
                    .navigationTitle("Impostazioni")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi") { showingSettings = false } } }
            }
        }
        .sheet(item: $warmupFor) { exercise in
            WarmupSheet(
                exercise: exercise,
                target: SessionService.warmupTarget(workout, exercise, fromTemplate: settings.previousFrom == "template", known: freshKnown())
            ) { steps in
                if SessionService.insertWarmup(workout, exercise, steps: steps, known: freshKnown()) < steps.count { Haptics.warning() }
                WorkoutActivity.update(for: workout, unit: settings.unit)
            }
        }
        .sheet(item: $platesTarget) { target in
            PlatesSheet(exercise: target.exercise, total: target.total) { kg in
                SessionService.edit(workout, target.exercise, row: target.row, [.weight(kg)], known: freshKnown())
                WorkoutActivity.update(for: workout, unit: settings.unit)
            }
        }
        .sheet(isPresented: $showingFocusPicker) {
            FocusPickerSheet(initialName: workout.name, initial: workout.focus, confirmTitle: "Salva") { name, focus in
                workout.name = name
                workout.focus = focus
                try? context.save()
            }
        }
        .onAppear {
            nav.visibleSession = workout.uuid
            WorkoutActivity.start(for: workout, unit: settings.unit)
            knownSets = Set(workout.setList.map(\.uuid))
            liveRecordSets = Set(workout.setList.filter { !RecordService.liveRecords(for: $0).isEmpty }.map(\.uuid))
            drafts.commit = { key, text in commitDraft(key, text) }
        }
        .onDisappear { if nav.visibleSession == workout.uuid { nav.visibleSession = nil } }
        // dal Watch: l'esercizio scelto sull'orologio diventa quello in corso anche qui
        .onChange(of: WatchBridge.shared.selectionTick) {
            if let id = WatchBridge.shared.selectedFromWatch, let exercise = allExercises.first(where: { $0.uuid == id }) {
                withAnimation(.snappy) { currentExerciseID = exercise.persistentModelID }
            }
        }
        // dal Watch: «Termina» ha già chiuso l'allenamento (`WorkoutFinisher`), qui resta il resto del congedo
        .onChange(of: nav.pendingSummary, initial: true) {
            guard nav.pendingSummary == workout.uuid, !workout.isActive else { return }
            nav.pendingSummary = nil
            afterFinish()
        }
        .onChange(of: workout.setList.count) { setsChanged() }
        .task(id: RestTimer.shared.end) {
            guard let restEnd = RestTimer.shared.end else { return }
            try? await Task.sleep(for: .seconds(max(0, restEnd.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            Haptics.success()
            stopRest()
        }
        .sheet(isPresented: $showingSummary) {
            WorkoutSummaryView(workout: workout) { dismiss() }
        }
        .alert(
            "Aggiornare il giorno «\(templateToUpdate?.name ?? "")» con le modifiche di oggi?",
            isPresented: Binding(get: { templateToUpdate != nil }, set: { if !$0 { templateToUpdate = nil } })
        ) {
            Button("Aggiorna") {
                if let template = templateToUpdate { update(template) }
                templateToUpdate = nil
                presentSummary()
            }
            Button("No", role: .cancel) {
                templateToUpdate = nil
                presentSummary()
            }
        }
        .alert(
            "App Salute",
            isPresented: Binding(get: { healthMessage != nil }, set: { if !$0 { healthMessage = nil } })
        ) {
            Button("Ok", role: .cancel) {}
        } message: {
            Text(healthMessage ?? "")
        }
    }

    // MARK: - Sotto la testata

    /// Stato e data dell'allenamento, e cosa si allena oggi (filtra il selettore degli esercizi).
    private var infoRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                if workout.isActive {
                    HStack(spacing: Theme.Space.s) {
                        Circle().fill(settings.accentColor).frame(width: Theme.Space.s, height: Theme.Space.s)
                        Text("IN CORSO")
                            .font(Theme.Text.micro)
                            .tracking(0.8)
                            .foregroundStyle(settings.accentColor)
                    }
                } else {
                    Text("CONCLUSO")
                        .font(Theme.Text.micro)
                        .tracking(0.8)
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer()
                Text(Fmt.dateTime(workout.date))
                    .font(Theme.Text.micro)
                    .foregroundStyle(Theme.textTertiary)
            }
            focusRow
        }
        .padding(.top, Theme.Space.s)
    }

    private var focusRow: some View {
        HStack(spacing: Theme.Space.s) {
            let focus = MuscleGroup.allCases.filter(workout.focus.contains)
            if focus.isEmpty {
                Text("Tutti i gruppi")
                    .font(Theme.Text.caption)
                    .foregroundStyle(Theme.textTertiary)
            } else {
                ForEach(focus) { MuscleGroupChip(group: $0, compact: focus.count > 3) }
            }
            Spacer(minLength: 0)
            if workout.isActive {
                Button("Modifica") { showingFocusPicker = true }
                    .font(Theme.Text.footnote)
                    .foregroundStyle(settings.accentColor)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
            }
        }
    }

    /// Come è andata: un promemoria che al prossimo allenamento vale più dei numeri.
    private var noteCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Note")
                TextField(
                    "Come è andata? Sensazioni, dolori, regolazioni del sedile…",
                    text: $workout.note,
                    axis: .vertical
                )
                .font(Theme.Text.subhead)
                .lineLimit(2...6)
                // Si salva a fine digitazione, non a ogni tasto: ogni salvataggio fa rileggere tutte le schede e parte la sincronizzazione.
                .task(id: workout.note) {
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    try? context.save()
                }
            }
        }
    }

    // MARK: - Azioni

    /// Un numero scritto in un campo e confermato (fine digitazione, cambio di campo, spunta, uscita): si scrive nella riga.
    private func commitDraft(_ key: SessionDrafts.Key, _ text: String) {
        let known = freshKnown()
        guard let exercise = known[key.exercise] else { return }
        let change: SessionService.Change
        switch key.field {
        case .weight: change = .weight(SessionNumber.parse(text).map(SessionWeight(exercise, settings: settings).kilograms))
        case .reps: change = .reps(Int(text.trimmingCharacters(in: .whitespaces)))
        case .seconds: change = .seconds(SessionNumber.parseTime(text))
        case .distance: change = .distance(SessionNumber.parse(text))
        }
        SessionService.edit(workout, exercise, row: key.row, [change], known: known)
        WorkoutActivity.update(for: workout, unit: settings.unit)
    }

    /// Una spunta: vibrazione, esercizio in corso (e sul Watch), recupero se il giro è finito, e nei superset la pagina passa al prossimo.
    /// Suono, coriandoli e festa del record li dà `setsChanged`, che si accorge di ogni serie nuova.
    private func ticked(_ set: WorkoutSet, _ isRecord: Bool, _ type: PlanRowType, exercise: Exercise, item: TemplateItem) {
        if isRecord { Haptics.personalRecord() } else { Haptics.commit() }
        currentExerciseID = exercise.persistentModelID
        WatchBridge.shared.show(exercise, in: workout)
        let known = freshKnown()
        let list = items(known)
        let order = SessionTable.rowOrder(orderItems(list, known))
        if settings.restTimerEnabled, SessionTable.restStarts(order, rowID: set.uuid) {
            let seconds = SessionTable.restFor(
                planRest: item.rest, restOff: exercise.restOff == true, exerciseRest: exercise.restSeconds,
                general: settings.restSeconds, isWarmup: type == .warmup, warmupPercent: settings.warmupRestPercent)
            if seconds > 0 { RestTimer.shared.start(seconds: seconds) }
        }
        if item.superset != nil, settings.supersetScroll,
           let next = SessionTable.nextRow(order, after: set.uuid), next.exercise != exercise.uuid {
            scrollTarget = next.exercise
        }
        WorkoutActivity.update(for: workout, unit: settings.unit)
    }

    private func askReplace(_ exercise: Exercise) {
        actionTarget = exercise
        if workout.sets(for: exercise).isEmpty { replacing = exercise } else { confirmingReplace = true }
    }

    private func askRemove(_ exercise: Exercise) {
        actionTarget = exercise
        if workout.sets(for: exercise).isEmpty { removeExercise(exercise) } else { confirmingRemove = true }
    }

    /// Toglie l'esercizio dalla lista di oggi (e le sue serie); se era quello in corso (e sul Watch), si passa a un altro.
    private func removeExercise(_ exercise: Exercise) {
        withAnimation(.snappy) { SessionService.removeExercise(workout, exercise, known: freshKnown()) }
        if currentExerciseID == exercise.persistentModelID { currentExerciseID = nil }
        WatchBridge.shared.exerciseRemoved(exercise.uuid)
        WorkoutActivity.update(for: workout, unit: settings.unit)
    }

    private func lastSet(for exercise: Exercise) -> WorkoutSet? {
        workout.sets(for: exercise).filter { !$0.isWarmup }.last
            ?? exercise.setList.filter { !$0.isWarmup }.max { $0.createdAt < $1.createdAt }
            ?? workout.sets(for: exercise).last
    }

    /// Una serie aggiunta a mano (dal foglio, per un allenamento concluso).
    private func addSet(to exercise: Exercise, weight: Double, reps: Int, isWarmup: Bool, singleArm: Bool) {
        let isRecord = RecordService.addSet(
            to: workout,
            exercise: exercise,
            weight: weight,
            reps: reps,
            isWarmup: isWarmup,
            singleArm: singleArm,
            context: context
        )
        startRest(for: exercise, warmup: isWarmup)
        currentExerciseID = exercise.persistentModelID
        WatchBridge.shared.show(exercise, in: workout)

        if isRecord { Haptics.personalRecord() } else { Haptics.commit() }
    }

    /// Il solo punto in cui si accorge di una serie nuova, da qualsiasi parte arrivi (spunta, foglio, Watch): record o serie normale.
    /// Le vibrazioni delle serie fatte dal telefono restano dove nascono; qui solo suono e animazioni.
    private func setsChanged() {
        let sets = workout.setList
        let added = sets.filter { !knownSets.contains($0.uuid) }
        knownSets = Set(sets.map(\.uuid))
        guard workout.isActive, !added.isEmpty else { return }
        // la festa solo per un record vero: la prima volta di un esercizio non si festeggia (il record resta nello storico)
        let live = added.map { (set: $0, kinds: RecordService.liveRecords(for: $0)) }.filter { !$0.kinds.isEmpty }
        liveRecordSets.formUnion(live.map(\.set.uuid))
        if let first = live.first {
            celebrateRecord(first.set)
            let name = first.set.exercise?.displayName ?? ""
            withAnimation(.snappy) { liveBanner = LiveBanner(text: "\(name): " + first.kinds.map(Self.recordName).joined(separator: ", ")) }
        } else {
            SoundFX.play(.set)
        }
    }

    /// Il nome di un tipo di record nella striscia in alto.
    private static func recordName(_ kind: LiveRecords.Kind) -> String {
        switch kind {
        case .weight: return String(localized: "peso")
        case .oneRm: return String(localized: "1RM stimato")
        case .volume: return String(localized: "volume della serie")
        case .reps: return String(localized: "ripetizioni")
        case .duration: return String(localized: "durata")
        case .distance: return String(localized: "distanza")
        }
    }

    /// Lo schermo resta acceso mentre la sessione in corso è a schermo, se l'impostazione è accesa (1.17).
    private func applyKeepAwake() {
        UIApplication.shared.isIdleTimerDisabled = settings.keepAwake && workout.isActive
    }

    /// Il peso (kg) di una riga: quello della serie fatta, altrimenti quello previsto.
    private func rowWeight(_ exercise: Exercise, _ row: UUID) -> Double? {
        guard let c = SessionService.ctx(workout, exercise, known: freshKnown()), let r = c.rows.first(where: { $0.id == row }) else { return nil }
        return r.set?.weight ?? r.row?.weight
    }

    /// La festa del massimale: riga che si accende e badge che rimbalza (nelle righe), coriandoli, toast, suono.
    private func celebrateRecord(_ set: WorkoutSet) {
        recordSet = set.uuid
        recordTick += 1
        SoundFX.play(.record)
    }

    // MARK: - Recupero

    private func startRest(for exercise: Exercise, warmup: Bool) {
        let seconds = settings.restDuration(for: exercise, warmup: warmup)
        if settings.restTimerEnabled, workout.isActive, seconds > 0 {
            RestTimer.shared.start(seconds: seconds)
        }
        WorkoutActivity.update(for: workout, unit: settings.unit)
    }

    private func shiftRest(by seconds: Int) {
        withAnimation(.snappy) { RestTimer.shared.shift(by: seconds) }
        WorkoutActivity.update(for: workout, unit: settings.unit)
        Haptics.tap()
    }

    private func stopRest() {
        withAnimation(.snappy) { RestTimer.shared.stop() }
        WorkoutActivity.update(for: workout, unit: settings.unit)
    }

    /// Segna l'esercizio come quello in corso e lo manda al Watch, senza chiedere nulla.
    private func select(_ exercise: Exercise) {
        withAnimation(.snappy) { currentExerciseID = exercise.persistentModelID }
        WatchBridge.shared.show(exercise, in: workout)
        Haptics.tap()
    }

    /// Invio manuale a Salute (tasto «Invia a Salute»); il lavoro e il controllo dei doppioni sono in `WorkoutFinisher`.
    private func sendToHealth() {
        guard !sentToHealth, !sendingToHealth else { return }
        Task {
            if let error = await WorkoutFinisher.shared.sendToHealth(workout) {
                healthMessage = error.localizedDescription
                Haptics.warning()
            } else {
                healthMessage = "Allenamento registrato in Salute."
                Haptics.success()
            }
        }
    }

    /// Allenamento in corso buttato: stesso congedo del termine (recupero, Live Activity, Watch), poi via.
    private func deleteWorkout() {
        drafts.commit = nil
        RestTimer.shared.stop()
        WorkoutActivity.end()
        WatchBridge.shared.clear()
        Haptics.warning()
        dismiss()
        // La cancellazione vera dopo che la sessione è sparita: finché è a schermo legge ancora il modello.
        let context = self.context
        let workout = self.workout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            RecordService.delete(workout, context: context)
        }
    }

    private func delete(_ set: WorkoutSet) {
        withAnimation {
            RecordService.delete(set, context: context)
        }
        WorkoutActivity.update(for: workout, unit: settings.unit)
        Haptics.warning()
        SoundFX.play(.remove)
    }

    /// La scheda di partenza, se oggi è cambiato qualcosa rispetto a lei: esercizi, ordine o serie in più (e lei esiste ancora).
    private func changedTemplate() -> WorkoutTemplate? {
        let known = exerciseByUUID
        let exists: (UUID) -> Bool = { known[$0] != nil }
        guard let template,
              !Plan.changes(today: workout.items(.targets, exists: exists), template: template.items, exists: exists, done: workout.doneSets).isEmpty
        else { return nil }
        return template
    }

    private func presentSummary() {
        Task { @MainActor in
            // Lascia completare l'animazione di chiusura del dialog / alert UIKit prima di presentare il foglio
            try? await Task.sleep(for: .milliseconds(350))
            showingSummary = true
        }
    }

    private func finish() {
        drafts.flush()
        WorkoutFinisher.shared.finish(workout, context: context, settings: settings)
        afterFinish()
    }

    /// Dopo la chiusura (dal tasto o dal Watch): se la lista è cambiata si chiede di aggiornare il giorno, poi il riepilogo.
    private func afterFinish() {
        if let changed = changedTemplate() {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                templateToUpdate = changed
            }
        } else {
            presentSummary()
        }
    }

    /// Aggiorna la scheda con la lista di oggi, tenendo gli obiettivi scritti (e le serie fatte in più del previsto).
    private func update(_ template: WorkoutTemplate) {
        let known = exerciseByUUID
        let today = workout.items(.targets, exists: { known[$0] != nil })
        template.items = Plan.withNewRowIds(Plan.updatedItems(today: today, template: template.items, done: workout.doneSets))
        try? context.save()
    }
}

// MARK: - Righe delle serie rimaste senza macchinario
/// Una riga di serie. Quando `pulse` sale (è la serie di un nuovo massimale) lo sfondo verde si accende e torna in ~0,6 s e il badge PR rimbalza.
private struct SetRow: View {
    @Environment(AppSettings.self) private var settings

    let index: Int
    let set: WorkoutSet
    /// Cambia a ogni festa su questa serie; 0 = nessuna.
    let pulse: Int
    @State private var tick = 0

    var body: some View {
        HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(Theme.rounded(11, .bold))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 18)

            if let ex = set.exercise, ex.weightDisplay == "relative", !ex.perSide, ex.barWeight > 0 {
                let relWeight = max(0, set.weight - ex.barWeight)
                HStack(spacing: 4) {
                    Text(Fmt.setLine(weight: relWeight, reps: set.reps, unit: settings.unit, singleArm: set.isOneLimbLine, group: set.exercise?.muscleGroup))
                        .font(Theme.rounded(15, .semibold))
                        .foregroundStyle(set.isWarmup ? Theme.textSecondary : Theme.textPrimary)
                    Text("(tot. \(Fmt.weight(set.weight, unit: settings.unit)))")
                        .font(Theme.rounded(11, .medium))
                        .foregroundStyle(Theme.textTertiary)
                }
            } else {
                Text(Fmt.setLine(weight: set.weight, reps: set.reps, unit: settings.unit, singleArm: set.isOneLimbLine, group: set.exercise?.muscleGroup))
                    .font(Theme.rounded(15, .semibold))
                    .foregroundStyle(set.isWarmup ? Theme.textSecondary : Theme.textPrimary)
            }

            if set.isPersonalRecord { PRBadge().bounce(trigger: tick, peak: 1.35) }
            if set.isWarmup {
                Text("risc.")
                    .font(Theme.rounded(10, .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }

            Spacer()

            if set.reps > 1 && !set.isWarmup && set.estimatedOneRepMax > 0 {
                Text("≈ \(Fmt.weight(set.estimatedOneRepMax, unit: settings.unit))")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(
            set.isPersonalRecord ? Theme.positive.opacity(0.10) : Color.clear,
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .keyframeAnimator(initialValue: 0.0, trigger: tick) { view, glow in
            view.overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.positive.opacity(0.32 * glow))
            }
        } keyframes: { _ in
            KeyframeTrack {
                CubicKeyframe(1, duration: 0.15)
                CubicKeyframe(0, duration: 0.45)
            }
        }
        .onChange(of: pulse) { if pulse > 0 { tick += 1 } }
    }
}
