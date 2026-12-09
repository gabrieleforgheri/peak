import SwiftUI
import SwiftData

/// La card di un esercizio nell'allenamento in corso (HEVY.md 1.2-1.9): nome, note a tre livelli, «Recupero: m:ss» con il selettore
/// 2 | 1 accanto, e la tabella SERIE / PRECEDENTE / KG / RIP / (RPE) / spunta. Le operazioni stanno in `SessionService`.
struct ExerciseTableCard: View {
    @Environment(AppSettings.self) private var settings

    let workout: Workout
    let exercise: Exercise
    /// L'unità di questo esercizio (HEVY 1.17): la sua, altrimenti quella generale. I dati restano in kg.
    private var unit: WeightUnit { settings.unit(for: exercise) }
    let item: TemplateItem
    /// Gli esercizi che esistono (per leggere il piano).
    let known: [UUID: Exercise]
    /// La riga della scheda di partenza per questo esercizio: dà l'intervallo di ripetizioni del consiglio di carico.
    let templateItem: TemplateItem?
    let hasTemplate: Bool
    let tourFirst: Bool
    let isCurrent: Bool
    let recordSet: UUID?
    let recordTick: Int
    /// Le serie con un record in diretta (HEVY 1.15).
    var liveRecords: Set<UUID> = []
    let drafts: SessionDrafts
    var focus: FocusState<SessionDrafts.Key?>.Binding
    let canUseWatch: Bool

    /// Una spunta fatta: la schermata avvia il recupero, scorre, festeggia.
    let onTicked: (_ set: WorkoutSet, _ isRecord: Bool, _ type: PlanRowType) -> Void
    /// Qualcosa è cambiato (valori, righe, note, recupero): serve a tenere la Live Activity e il Watch allineati.
    let onChanged: () -> Void
    let onSelect: () -> Void
    let onDetail: () -> Void
    let onReorder: () -> Void
    let onReplace: () -> Void
    let onSuperset: () -> Void
    let onRemove: () -> Void
    let onAddSetSheet: () -> Void
    let onStartOnWatch: () -> Void
    /// «Aggiungi riscaldamento» (HEVY 1.10) e l'unità di questo esercizio (1.17, nil = quella delle impostazioni).
    var onWarmup: (() -> Void)?
    var onUnit: ((WeightUnit?) -> Void)?

    private enum Sheet: Identifiable {
        case type(UUID), rpe(UUID), details(UUID), notes(SessionService.NoteLevel), rest, weightMode, muscles
        var id: String {
            switch self {
            case .type(let i): return "type\(i)"
            case .rpe(let i): return "rpe\(i)"
            case .details(let i): return "details\(i)"
            case .notes(let l): return "notes\(l.rawValue)"
            case .rest: return "rest"
            case .weightMode: return "weight"
            case .muscles: return "muscles"
            }
        }
    }

    @State private var sheet: Sheet?
    @State private var arm = false
    @State private var armLoaded = false
    @State private var memos: [UUID: ArmSwitch.Memo] = [:]
    /// La volta scorsa e il consiglio di carico non cambiano durante la sessione: si calcolano una volta (e se cambia l'impostazione).
    @State private var previous: [PrevSession] = []
    @State private var suggestion: Progression.Suggestion?
    @State private var stopwatches: [UUID: Date] = [:]
    /// Si alza quando cambia un RPE tenuto da parte (non è nel modello).
    @State private var pendingTick = 0

    // MARK: - Letture

    private var active: Bool { workout.isActive }
    private var measure: Measure { exercise.measure }
    private var cols: [SessionTable.Field] { SessionTable.columnsOf(measure) }
    private var codec: SessionWeight { SessionWeight(exercise, settings: settings) }
    private var either: Bool { exercise.limbs == .either && exercise.muscleGroup.hasSides }
    private var rows: [SessionTable.Row] { SessionService.rows(workout, item, exercise) }

    private var hint: SessionTable.Hint? { suggestion.map { SessionTable.Hint(weight: $0.weight, reps: $0.reps) } }

    private func own(_ r: SessionTable.Row, _ f: SessionTable.Field) -> String {
        let weight = r.set?.weight ?? r.row?.weight
        switch f {
        case .weight:
            guard let w = weight, w > 0 || (measure != .weightReps && w == 0) else { return "" }
            return SessionNumber.format(codec.field(w))
        case .reps:
            let v = r.set?.reps ?? ((r.row?.repsMin == r.row?.repsMax) ? r.row?.repsMax : 0) ?? 0
            return v > 0 ? "\(v)" : ""
        case .seconds:
            let v = (r.set?.seconds ?? r.row?.seconds) ?? 0
            return v > 0 ? SessionNumber.clock(v) : ""
        case .distance:
            let v = (r.set?.distance ?? r.row?.distance) ?? 0
            return v > 0 ? SessionNumber.format(v) : ""
        }
    }

    private func tickRow(_ r: SessionTable.Row, _ type: PlanRowType) -> SessionTable.TickRow {
        SessionTable.TickRow(type: type, weight: r.set?.weight ?? r.row?.weight, repsMin: r.set?.reps ?? r.row?.repsMin ?? 0, repsMax: r.set?.reps ?? r.row?.repsMax ?? 0,
                             seconds: r.set?.seconds ?? r.row?.seconds, distance: r.set?.distance ?? r.row?.distance)
    }

    private func ref(_ p: PrevSession?) -> SessionTable.TickRef? {
        p.map { SessionTable.TickRef(weight: $0.set.weight, reps: $0.set.reps, seconds: $0.set.seconds, distance: $0.set.distance) }
    }

    private func prevText(_ p: PrevSession) -> String {
        let w = SessionNumber.format(codec.field(p.set.weight)), s = SessionNumber.clock(p.set.seconds ?? 0)
        let d = "\(SessionNumber.format(p.set.distance ?? 0)) m"
        switch measure {
        case .weightReps, .weighted, .assisted: return "\(w)×\(p.set.reps)"
        case .reps: return "\(p.set.reps)"
        case .duration: return s
        case .durationWeight: return "\(w)×\(s)"
        case .distanceDuration: return p.set.seconds == nil ? d : "\(d) · \(s)"
        case .weightDistance: return "\(w)×\(d)"
        }
    }

    private func rpe(_ r: SessionTable.Row) -> Double? {
        _ = pendingTick
        return r.set?.rpe ?? SessionService.Pending.rpe(of: r.id)
    }

    // MARK: - Corpo

    var body: some View {
        let rows = rows
        let types = rows.map(SessionTable.rowType)
        let labels = SessionTable.rowLabels(types).map(\.tr)
        let prev = SessionTable.previousRows(previous, lines: rows.enumerated().map { i, r in
            (warmup: types[i] == .warmup, arm: r.set.map(\.singleArm) ?? (either && arm))
        })
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            head
            notes
            restLine
            if let suggestion, active { hintLine(suggestion) }
            table(rows: rows, types: types, labels: labels, prev: prev)
            addRow
        }
        .padding(Theme.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ExerciseCardBackground(exercise: exercise) }
        .glassSurface(tint: isCurrent ? exercise.muscleGroup.tint : nil)
        .overlay(alignment: .leading) {
            if let n = item.superset {
                Capsule().fill(supersetColor(n)).frame(width: 4).padding(.vertical, Theme.Space.m)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: active && rows.contains { $0.set == nil }, initial: true) { _, has in if tourFirst { TourState.shared.hasRow = has } }
        .sheet(item: $sheet) { sheetView($0, rows: rows, types: types, labels: labels) }
        .task(id: "\(exercise.uuid)\(settings.previousFrom)\(unit.rawValue)") { loadReferences() }
        .onAppear {
            if !armLoaded { armLoaded = true; arm = either && SessionService.lastArm(workout, exercise) }
            stopwatches = Dictionary(uniqueKeysWithValues: rows.compactMap { r in SessionService.Pending.stopwatch(of: r.id).map { (r.id, $0) } })
        }
    }

    private func loadReferences() {
        previous = SessionService.previous(workout, exercise, fromTemplate: settings.previousFrom == "template")
        // il consiglio di carico: solo se l'allenamento viene da una scheda che dà un intervallo di ripetizioni a questo esercizio
        if active, settings.progressionEnabled, let t = templateItem, t.repsMin > 0, t.repsMax >= t.repsMin {
            suggestion = exercise.progression(range: t.repsMin...t.repsMax, unit: unit)
        } else {
            suggestion = nil
        }
    }

    // MARK: - Testata, note, recupero

    private var head: some View {
        HStack(alignment: .center, spacing: Theme.Space.m) {
            if !exercise.figureMuscles.isEmpty {
                Button { sheet = .muscles } label: { ExerciseFigure(exercise: exercise, size: 44) }
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Mappa muscolare")
            }
            if exercise.photo == nil, ExerciseAnimations.shared.has(exercise.catalogID) {
                ExerciseAnimationView(catalogID: exercise.catalogID, animated: true, size: 44)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
            }
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: exercise.displayName)
                    .font(Theme.Text.title)
                    .foregroundStyle(exercise.muscleGroup.tint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let n = item.superset {
                    Text("SUPERSET \(n)").font(Theme.Text.micro).foregroundStyle(supersetColor(n))
                } else if isCurrent {
                    Text("IN CORSO").font(Theme.Text.micro).foregroundStyle(exercise.muscleGroup.tint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)
            if canUseWatch {
                Button(action: onStartOnWatch) {
                    Image(systemName: "applewatch.radiowaves.left.and.right").foregroundStyle(settings.accentColor).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Avvia la serie sul Watch")
            }
            Menu {
                Button { onDetail() } label: { Label("Vedi macchinario", systemImage: "info.circle") }
                if active {
                    if let onWarmup, Warmup.has(exercise.measure) {
                        Button { onWarmup() } label: { Label("Aggiungi riscaldamento", systemImage: "flame") }
                    }
                    Button { onSuperset() } label: { Label(item.superset == nil ? "Aggiungi a superset" : "Superset", systemImage: "rectangle.stack") }
                    Button { onReorder() } label: { Label("Riordina", systemImage: "arrow.up.arrow.down") }
                    Button { onReplace() } label: { Label("Sostituisci", systemImage: "arrow.left.arrow.right") }
                    Button(role: .destructive) { onRemove() } label: { Label("Togli dalla lista", systemImage: "trash") }
                }
                if let onUnit, Warmup.has(exercise.measure) || exercise.measure == .assisted {
                    Picker(selection: Binding(get: { exercise.unitRaw.flatMap(WeightUnit.init(rawValue:)) }, set: { onUnit($0) })) {
                        Text("Come nelle impostazioni (\(settings.unit.symbol))").tag(WeightUnit?.none)
                        ForEach(WeightUnit.allCases) { u in Text(u.symbol).tag(WeightUnit?.some(u)) }
                    } label: { Label("Unità: \(unit.symbol)", systemImage: "scalemass") }
                    .pickerStyle(.menu)
                }
            } label: {
                Image(systemName: "ellipsis").font(Theme.Text.headline).foregroundStyle(Theme.textSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Altro")
        }
    }

    private var noteTexts: [SessionService.NoteLevel: String] { [.exercise: exercise.notes, .template: item.note ?? "", .today: item.today ?? ""] }

    @ViewBuilder
    private var notes: some View {
        let texts = noteTexts
        let shown = SessionService.NoteLevel.allCases.filter { !(texts[$0] ?? "").isEmpty }
        if !shown.isEmpty || active {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                ForEach(shown, id: \.self) { level in
                    Button { sheet = .notes(level) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                            Text(verbatim: NoteSheet.title(level).tr).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                            Text(verbatim: texts[level] ?? "").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nota \(NoteSheet.title(level)): \(texts[level] ?? "")")
                }
                if active {
                    Button { sheet = .notes(.today) } label: {
                        Text(shown.isEmpty ? "Aggiungi nota" : "Modifica note").font(Theme.Text.footnote).foregroundStyle(settings.accentColor)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var restSeconds: Int {
        SessionTable.restFor(planRest: item.rest, restOff: exercise.restOff == true, exerciseRest: exercise.restSeconds, general: settings.restSeconds, isWarmup: false, warmupPercent: 0)
    }

    private var restChoice: SessionService.RestChoice {
        if let r = item.rest { return r == 0 ? .off : .seconds(r) }
        if exercise.restOff == true { return .off }
        return exercise.restSeconds > 0 ? .seconds(exercise.restSeconds) : .general
    }

    private var restLine: some View {
        HStack(spacing: Theme.Space.m) {
            if active, settings.restTimerEnabled {
                Button { sheet = .rest } label: {
                    Label("Recupero: \(restSeconds > 0 ? SessionNumber.clock(restSeconds) : "spento")", systemImage: "timer")
                        .font(Theme.Text.footnote.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Recupero \(restSeconds > 0 ? SessionNumber.clock(restSeconds) : "spento"), cambia")
            }
            Spacer(minLength: 0)
            if either, cols.contains(.weight) {
                SideSegment(singleArm: Binding(get: { arm }, set: { switchArm($0) }), group: exercise.muscleGroup)
            }
        }
    }

    private func hintLine(_ s: Progression.Suggestion) -> some View {
        // senza il peso della sbarra se la card mostra i carichi «relativi»
        let w = Fmt.weight(codec.mode == .relative ? max(0, s.weight - exercise.barWeight) : s.weight, unit: unit)
        return Label(s.up ? "Sali a \(w) · \(s.reps) rip" : "Resta a \(w) · punta a \(s.reps) rip", systemImage: s.up ? "arrow.up" : "equal")
            .font(Theme.Text.caption)
            .foregroundStyle(Theme.textPrimary)
    }

    // MARK: - Tabella

    private func table(rows: [SessionTable.Row], types: [PlanRowType], labels: [String], prev: [PrevSession?]) -> some View {
        let columns = Self.columns
        let unitName = unit.symbol.uppercased()
        func head(_ f: SessionTable.Field) -> String {
            switch f {
            case .weight: return measure == .weighted || measure == .durationWeight ? "+\(unitName)" : measure == .assisted ? "−\(unitName)" : unitName
            case .reps: return "RIP"
            case .seconds: return "TEMPO"
            case .distance: return "METRI"
            }
        }
        return VStack(spacing: Theme.Space.xs) {
            HStack(spacing: Theme.Space.xs) {
                Text("SERIE").frame(width: columns.number)
                Text("PRECEDENTE").frame(maxWidth: .infinity)
                ForEach(cols, id: \.self) { f in
                    if f == .weight, active || either || codec.mode != .total {
                        Button { sheet = .weightMode } label: {
                            Text(verbatim: head(f).tr + (codec.tag.isEmpty ? "" : " " + codec.tag.tr)).lineLimit(1).minimumScaleFactor(0.7)
                                .frame(width: columns.width(f), height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Come scrivi il peso")
                    } else {
                        Text(verbatim: head(f).tr).frame(width: columns.width(f))
                    }
                    if f == .seconds, active, SessionTable.columnsOf(measure).contains(.seconds) { Color.clear.frame(width: 44, height: 1) }
                }
                if settings.rpeEnabled { Text("RPE").frame(width: columns.rpe) }
                Image(systemName: "checkmark").frame(width: columns.tick).accessibilityLabel("Fatta")
            }
            .font(Theme.Text.micro)
            .foregroundStyle(Theme.textTertiary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                let eff = SessionTable.effectiveValues(measure, tickRow(r, types[i]), prev: ref(prev[i]), hint: hint)
                SessionRowView(
                    exerciseID: exercise.uuid, rowID: r.id, label: labels[i], type: types[i], ticked: r.set != nil,
                    pulse: r.set?.uuid == recordSet ? recordTick : 0, medal: r.set.map { liveRecords.contains($0.uuid) } ?? false, cols: cols, columns: columns,
                    value: { own(r, $0) },
                    placeholder: { f in
                        switch f {
                        case .weight: return eff.weight.map { SessionNumber.format(codec.field($0)) } ?? ""
                        case .reps:
                            if eff.reps > 0 { return "\(eff.reps)" }
                            return item.repsMax > item.repsMin && item.repsMin > 0 && r.set == nil ? "\(item.repsMin)–\(item.repsMax)" : ""
                        case .seconds: return eff.seconds > 0 ? SessionNumber.clock(eff.seconds) : "0:00"
                        case .distance: return eff.distance > 0 ? SessionNumber.format(eff.distance) : ""
                        }
                    },
                    fieldLabel: { f in f == .weight ? "Peso" : f == .reps ? "Ripetizioni" : f == .seconds ? "Tempo" : "Distanza" },
                    kind: { $0 == .reps ? .integer : $0 == .seconds ? .time : .decimal },
                    prevText: prev[i].map(prevText), rpe: rpe(r), showsRpe: settings.rpeEnabled,
                    stopwatchStart: stopwatches[r.id], timed: cols.contains(.seconds), active: active, drafts: drafts, focus: focus,
                    onType: { sheet = .type(r.id) },
                    onPrevious: { if let p = prev[i] { usePrevious(r, p) } },
                    onTick: { tick(r) },
                    onRpe: { sheet = .rpe(r.id) },
                    onStopwatch: { stopwatch(r) },
                    onRemove: { remove(r) }
                )
                .background { if tourFirst, active, r.id == rows.first(where: { $0.set == nil })?.id { Color.clear.tourTarget("row") } }
            }
        }
    }

    /// Le larghezze di base, scalate con il testo (in `body` non c'è `@ScaledMetric`: si usa il corpo di `.body` come riferimento).
    private static var columns: SessionColumns {
        let k = UIFontMetrics(forTextStyle: .body).scaledValue(for: 1)
        return SessionColumns(number: 34 * k, field: 56 * k, reps: 48 * k, time: 64 * k, rpe: 36 * k, tick: 44)
    }

    private var addRow: some View {
        Button {
            if active { SessionService.addRow(workout, exercise, known: known); onChanged() } else { onAddSetSheet() }
        } label: {
            Label("Aggiungi serie", systemImage: "plus")
                .font(Theme.Text.subhead)
                .foregroundStyle(exercise.muscleGroup.tint)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(exercise.muscleGroup.tint.opacity(0.2), in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .background { if tourFirst { Color.clear.tourTarget("add-set") } }
    }

    // MARK: - Azioni

    private func tick(_ r: SessionTable.Row) {
        // il numero appena scritto si registra prima della spunta
        drafts.flush()
        focus.wrappedValue = nil
        let types = rows.map(SessionTable.rowType)
        let prevRows = SessionTable.previousRows(previous, lines: rows.enumerated().map { i, x in (warmup: types[i] == .warmup, arm: x.set.map(\.singleArm) ?? (either && arm)) })
        let at = rows.firstIndex { $0.id == r.id }
        let result = SessionService.toggle(workout, exercise, row: r.id, arm: either && arm, prev: at.flatMap { ref(prevRows[$0]) }, hint: hint, known: known)
        switch result {
        case .ignored: break
        case .missing(let field, let id):
            focus.wrappedValue = SessionDrafts.Key(exercise: exercise.uuid, row: id, field: field)
            Haptics.warning()
        case .unticked:
            Haptics.tap()
            onChanged()
        case .ticked(let set, let isRecord, let type):
            onTicked(set, isRecord, type)
        }
    }

    private func usePrevious(_ r: SessionTable.Row, _ p: PrevSession) {
        drafts.flush()
        var changes: [SessionService.Change] = []
        if cols.contains(.weight) { changes.append(.weight(p.set.weight)) }
        if cols.contains(.reps) { changes.append(.reps(p.set.reps)) }
        if cols.contains(.seconds) { changes.append(.seconds(p.set.seconds)) }
        if cols.contains(.distance) { changes.append(.distance(p.set.distance)) }
        SessionService.edit(workout, exercise, row: r.id, changes, known: known)
        Haptics.tap()
        onChanged()
    }

    private func remove(_ r: SessionTable.Row) {
        drafts.flush()
        SessionService.removeRow(workout, exercise, row: r.id, known: known)
        Haptics.warning()
        onChanged()
    }

    /// «2 | 1»: il peso delle righe ancora da fare passa a metà o al doppio, sulla griglia del macchinario (manubri e cavi: resta com'è).
    private func switchArm(_ single: Bool) {
        drafts.flush()
        arm = single
        guard !exercise.twoHandles else { return }
        let step = unit.displayStep(forKilograms: exercise.incrementStep) * (codec.mode == .side ? 2 : 1)
        for r in rows where r.set == nil {
            guard let w = r.row?.weight, w > 0 else { continue }
            let out = ArmSwitch.weight(toSingle: single, from: unit.fromKilograms(w), memo: memos[r.id], bar: codec.bar, step: step)
            memos[r.id] = out.memo
            SessionService.edit(workout, exercise, row: r.id, [.weight(unit.toKilograms(out.weight))], known: known)
        }
        onChanged()
    }

    private func stopwatch(_ r: SessionTable.Row) {
        guard let id = SessionService.materialize(workout, exercise, row: r.id, known: known) else { return }
        if let start = SessionService.Pending.stopwatch(of: id) {
            let seconds = max(1, Int(Date().timeIntervalSince(start).rounded()))
            SessionService.Pending.setStopwatch(nil, for: id)
            stopwatches[id] = nil
            SessionService.edit(workout, exercise, row: id, [.seconds(seconds)], known: known)
            onChanged()
        } else {
            let now = Date()
            SessionService.Pending.setStopwatch(now, for: id)
            stopwatches[id] = now
            Haptics.tap()
        }
    }

    // MARK: - Fogli

    @ViewBuilder
    private func sheetView(_ s: Sheet, rows: [SessionTable.Row], types: [PlanRowType], labels: [String]) -> some View {
        switch s {
        case .type(let id):
            if let i = rows.firstIndex(where: { $0.id == id }) {
                let r = rows[i]
                SetTypeSheet(
                    title: "Serie \(labels[i])", type: types[i], group: exercise.muscleGroup, arm: either && r.set != nil ? r.set?.singleArm : nil,
                    onPick: { SessionService.edit(workout, exercise, row: id, [.type($0)], known: known); onChanged() },
                    onArm: { SessionService.setArm(workout, exercise, row: id, $0); onChanged() },
                    onDetails: cols.contains(.weight) && cols.contains(.reps) ? { sheet = .details(id) } : nil,
                    onRemove: { remove(r) }
                )
            }
        case .rpe(let id):
            RpeSheet(value: rows.first { $0.id == id }.flatMap(rpe)) { v in
                SessionService.setRpe(workout, exercise, row: id, v, known: known)
                pendingTick += 1
                onChanged()
            }
        case .details(let id):
            if let i = rows.firstIndex(where: { $0.id == id }) {
                let r = rows[i]
                let eff = SessionTable.effectiveValues(measure, tickRow(r, types[i]), prev: ref(nil), hint: hint)
                AddSetSheet(exercise: exercise, mode: .values(weight: r.set?.weight ?? r.row?.weight ?? eff.weight ?? 0, reps: r.set?.reps ?? eff.reps, warmup: types[i] == .warmup, arm: either && arm)) { weight, reps, warm, _ in
                    SessionService.edit(workout, exercise, row: id, [.weight(weight), .reps(reps), .type(warm ? .warmup : types[i] == .warmup ? .normal : types[i])], known: known)
                    onChanged()
                }
            }
        case .notes(let level):
            NoteSheet(name: exercise.displayName, level: level, texts: noteTexts, hasTemplate: hasTemplate) { l, text in
                SessionService.setNote(workout, exercise, l, text, known: known)
                onChanged()
            }
        case .rest:
            RestSheet(name: exercise.displayName, general: settings.restSeconds, current: restChoice) { choice in
                SessionService.setRest(workout, exercise, choice, known: known)
                onChanged()
            }
        case .weightMode:
            WeightModeSheet(current: codec.mode, showsArmHint: either) { mode in
                SessionService.setWeightMode(workout, exercise, perSide: mode == .side, relative: mode == .relative)
                onChanged()
            }
        case .muscles:
            MuscleDetailSheet(exercise: exercise)
        }
    }
}
