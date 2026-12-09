import SwiftUI
import SwiftData

/// L'icona di un giorno della scheda. Stessi nomi del web (`TEMPLATE_ICONS` in common/docs.ts):
/// `muscle:<gruppo>`, `glyph:<pittogramma>` e `body:<x>` sono quelli del web; qui `body:` ripiega sul manubrio.
enum TemplateIcon {
    /// Quelle che si possono scegliere (oltre ai gruppi muscolari), con il simbolo di sistema che le disegna.
    static let named: [(name: String, symbol: String)] = [
        ("dumbbell", "dumbbell.fill"), ("flame", "flame.fill"), ("bolt", "bolt.fill"), ("mountain", "mountain.2.fill"),
        ("trophy", "trophy.fill"), ("star", "star.fill"), ("timer", "timer"), ("repeat", "repeat"),
        ("compass", "safari.fill"), ("scale", "scalemass.fill"), ("target", "target"), ("heart", "heart.fill"),
        ("weight", "scalemass"), ("medal", "medal.fill"), ("bike", "bicycle"), ("fist", "hand.raised.fill"),
        ("pulse", "waveform.path.ecg"), ("rocket", "paperplane.fill"), ("crown", "crown.fill"), ("person", "figure.arms.open")
    ]

    /// Come `suggestTemplateIcon` in common/template-icon.ts: stesse parole e stesso ordine.
    private static let rules: [(String, String)] = [
        (#"\b(leg|legs|gamb\w*|squat\w*|quad\w*|glut\w*|polpacc\w*|calf|calves|lower)\b"#, "muscle:gambe"),
        (#"\b(pull|schien\w*|back|row|dors\w*|lat)\b"#, "muscle:schiena"),
        (#"\b(push|petto|chest|pett\w*|bench|panca)\b"#, "muscle:petto"),
        (#"\b(spall\w*|shoulder\w*|delt\w*)\b"#, "muscle:spalle"),
        (#"\b(bracc\w*|arm|arms|bicip\w*|tricip\w*|curl)\b"#, "muscle:braccia"),
        (#"\b(core|abs|addom\w*)\b"#, "muscle:core"),
        (#"\b(cardio|run|corsa|hiit)\b"#, "heart"),
        (#"\b(forza|strength|power)\b"#, "bolt")
    ]

    /// "" se il nome non dice niente: allora si mostra il manubrio.
    static func suggest(_ name: String) -> String {
        let n = name.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        return rules.first { n.range(of: $0.0, options: .regularExpression) != nil }?.1 ?? ""
    }

    /// L'icona da mostrare: quella scelta, altrimenti quella dedotta dal nome.
    static func resolved(_ icon: String, name: String) -> String { icon.isEmpty ? suggest(name) : icon }

    static func group(_ icon: String) -> MuscleGroup? {
        icon.hasPrefix("muscle:") ? MuscleGroup(rawValue: String(icon.dropFirst(7))) : nil
    }

    static func symbol(_ icon: String) -> String {
        if let g = group(icon) { return g.symbol }
        return named.first { $0.name == icon }?.symbol ?? "dumbbell.fill"
    }
}

/// L'icona di un giorno, nel suo colore.
struct TemplateIconView: View {
    let icon: String
    let name: String
    var size: CGFloat = 20

    var body: some View {
        let r = TemplateIcon.resolved(icon, name: name)
        Image(systemName: TemplateIcon.symbol(r))
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(TemplateIcon.group(r)?.tint ?? .primary)
    }
}

/// La scheda in uso, i suoi giorni e quello di oggi. Stessi conti di `activeProgram`/`daysOf`/`todayDay` del web (derive.ts).
enum Programs {
    static func active(_ programs: [WorkoutProgram], settings: AppSettings) -> WorkoutProgram? {
        programs.first { $0.uuid.uuidString == settings.activeProgram.uppercased() } ?? programs.first
    }

    /// I giorni di una scheda, nell'ordine in cui li hai messi. Senza scheda: quelli che non stanno in nessuna.
    static func days(of program: WorkoutProgram?, in templates: [WorkoutTemplate]) -> [WorkoutTemplate] {
        templates.filter { $0.programRaw == (program?.uuid.uuidString ?? "") }
    }

    /// Il giorno fisso di oggi, solo se la scheda usa i giorni della settimana; altrimenti niente (si sceglie a mano).
    static func today(program: WorkoutProgram?, templates: [WorkoutTemplate], now: Date = Date()) -> WorkoutTemplate? {
        guard program?.useDays == true else { return nil }
        let today = (Calendar.current.component(.weekday, from: now) + 5) % 7   // 0 = lunedì
        return days(of: program, in: templates).first { $0.weekday == today }
    }

    /// Le schede fuori da ogni scheda finiscono in «La mia scheda» (stesso uuid del web, una sola volta su ogni dispositivo).
    @MainActor
    static func adoptLoose(context: ModelContext, name: String) {
        guard let all = try? context.fetch(FetchDescriptor<WorkoutTemplate>()) else { return }
        let loose = all.filter { $0.programRaw.isEmpty }
        guard !loose.isEmpty else { return }
        let existing = (try? context.fetch(FetchDescriptor<WorkoutProgram>())) ?? []
        if !existing.contains(where: { $0.uuid == WorkoutProgram.defaultUUID }) {
            let p = WorkoutProgram(name: name)
            p.uuid = WorkoutProgram.defaultUUID
            context.insert(p)
        }
        for t in loose { t.programRaw = WorkoutProgram.defaultUUID.uuidString }
        try? context.save()
    }

    /// La scheda a cui aggiungere un giorno nuovo: quella in uso, o «La mia scheda» se non ce n'è nessuna.
    @MainActor
    static func current(context: ModelContext, settings: AppSettings) -> WorkoutProgram {
        let all = (try? context.fetch(FetchDescriptor<WorkoutProgram>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        if let p = active(all, settings: settings) { return p }
        let p = WorkoutProgram(name: "La mia scheda")
        p.uuid = WorkoutProgram.defaultUUID
        context.insert(p)
        return p
    }

    // MARK: - Duplica, riordina, sposta (come `duplicateTemplate`, `duplicateProgram`, `placeTemplates`, `moveTemplate` in web/src/lib/actions.ts)

    /// Una copia del giorno in fondo alla stessa scheda, senza giorno della settimana, con id di serie nuovi.
    @MainActor
    static func duplicate(_ day: WorkoutTemplate, context: ModelContext) {
        let top = ((try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []).map(\.sortIndex).max() ?? -1
        let copy = WorkoutTemplate(name: "\(day.name) (copia)".tr, items: Plan.withNewRowIds(day.items), sortIndex: top + 1)
        copy.isHidden = day.isHidden
        copy.iconRaw = day.iconRaw
        copy.programRaw = day.programRaw
        context.insert(copy)
        try? context.save()
    }

    /// Una copia della scheda con tutti i suoi giorni (che tengono il giorno della settimana: la copia è una scheda a parte). Non diventa quella in uso.
    @MainActor
    static func duplicate(_ program: WorkoutProgram, context: ModelContext) {
        let all = ((try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []).sorted { $0.sortIndex < $1.sortIndex }
        let progTop = ((try? context.fetch(FetchDescriptor<WorkoutProgram>())) ?? []).map(\.sortIndex).max() ?? -1
        let copy = WorkoutProgram(name: "\(program.name) (copia)".tr, sortIndex: progTop + 1)
        copy.useDays = program.useDays
        context.insert(copy)
        let dayTop = all.map(\.sortIndex).max() ?? -1
        for (i, d) in days(of: program, in: all).enumerated() {
            let t = WorkoutTemplate(name: d.name, items: Plan.withNewRowIds(d.items), sortIndex: dayTop + 1 + i)
            t.isHidden = d.isHidden
            t.iconRaw = d.iconRaw
            t.programRaw = copy.uuid.uuidString
            t.weekday = d.weekday
            context.insert(t)
        }
        try? context.save()
    }

    /// Dopo un riordino (`order`: schede e giorni in elenco piatto, vedi `Plan.placeDays`): si scrivono solo i giorni che cambiano.
    @MainActor
    static func place(order: [String], context: ModelContext) {
        let days = (try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []
        let progs = ((try? context.fetch(FetchDescriptor<WorkoutProgram>())) ?? []).sorted { $0.sortIndex < $1.sortIndex }
        let byId = Dictionary(days.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { a, _ in a })
        let places = Plan.placeDays(order: order, days: days.map { ($0.uuid.uuidString, $0.programRaw, $0.weekday) }, programs: progs.map { ($0.uuid.uuidString, $0.useDays) })
        for p in places {
            guard let d = byId[p.id] else { continue }
            if d.sortIndex != p.sortIndex { d.sortIndex = p.sortIndex }
            if d.programRaw != p.program { d.programRaw = p.program }
            if d.weekday != p.weekday { d.weekday = p.weekday }
        }
        try? context.save()
    }

    /// L'elenco piatto come si vede: ogni scheda seguita dai suoi giorni.
    static func flat(_ programs: [WorkoutProgram], _ templates: [WorkoutTemplate]) -> [String] {
        programs.flatMap { p in [p.uuid.uuidString] + days(of: p, in: templates).map(\.uuid.uuidString) }
    }

    /// Il giorno in fondo a un'altra scheda.
    @MainActor
    static func move(_ day: WorkoutTemplate, to program: WorkoutProgram, programs: [WorkoutProgram], templates: [WorkoutTemplate], context: ModelContext) {
        var order = flat(programs, templates.filter { $0.uuid != day.uuid })
        let ids = Set(programs.map(\.uuid.uuidString))
        guard var end = order.firstIndex(of: program.uuid.uuidString).map({ $0 + 1 }) else { return }
        while end < order.count, !ids.contains(order[end]) { end += 1 }
        order.insert(day.uuid.uuidString, at: end)
        place(order: order, context: context)
    }

    // MARK: - Scheda di un amico (come `copyTemplate` in web/src/lib/actions.ts)

    /// Un giorno nella scheda in uso con le righe di un amico. Ogni riga si abbina a un tuo esercizio con la stessa voce del catalogo
    /// (o, se personalizzato, lo stesso nome); quelli che mancano si creano. Senza pesi.
    @MainActor
    static func copyShared(name: String, rows: [SharedRow], context: ModelContext, settings: AppSettings) {
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        var mine = all.filter { !$0.isArchived }.sorted { $0.sortIndex < $1.sortIndex }
        var nextIndex = (all.map(\.sortIndex).max() ?? 0) + 1
        var items: [TemplateItem] = []
        for row in rows {
            var exercise = row.catalog.isEmpty
                ? mine.first { $0.catalogID.isEmpty && Catalog.norm($0.name) == Catalog.norm(row.name) }
                : mine.first { $0.catalogID == row.catalog }
            if exercise == nil {
                let created: Exercise
                if let entry = Catalog.entry(id: row.catalog) {
                    created = Exercise.fromCatalog(entry, sortIndex: nextIndex, unit: settings.unit, in: context)
                } else {
                    created = Exercise(name: row.name, muscleGroup: .petto, incrementStep: 2.5, notes: "", sortIndex: nextIndex)
                    created.isCustom = true
                    context.insert(created)
                }
                mine.append(created)
                nextIndex += 1
                exercise = created
            }
            if let exercise, !items.contains(where: { $0.exercise == exercise.uuid }) {
                items.append(TemplateItem(exercise: exercise.uuid, sets: row.sets, repsMin: row.repsMin, repsMax: row.repsMax, weight: nil))
            }
        }
        let top = (((try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []).map(\.sortIndex).max() ?? -1) + 1
        let template = WorkoutTemplate(name: name, items: items, sortIndex: top)
        template.programRaw = current(context: context, settings: settings).uuid.uuidString
        context.insert(template)
        try? context.save()
    }

    // MARK: - Allenatore (10.1, come `saveCoachProgram` in web/src/lib/actions.ts)

    /// Il catalogo come lo vuole `Coach`.
    static var coachCatalog: [Coach.Entry] {
        Catalog.entries.map { Coach.Entry(id: $0.id, equipment: $0.equipment, measure: $0.measure, muscles: $0.muscles, niche: $0.niche) }
    }

    /// Gli id del catalogo degli esercizi che hai (non archiviati): a parità, la scheda li preferisce.
    @MainActor
    static func ownedCatalog(context: ModelContext) -> Set<String> {
        Set(((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).filter { !$0.isArchived && !$0.catalogID.isEmpty }.map(\.catalogID))
    }

    /// Salva la scheda generata come programma nuovo e in uso, e l'impostazione `coach` con quella scheda. `startedAt` resta se c'era
    /// (cambio degli esercizi secondari: le settimane continuano). Il nome può avere un suffisso («· blocco 2»).
    @MainActor
    static func saveCoach(_ g: Coach.Generated, answers: Coach.Answers, deload: Bool, startedAt: Date?, suffix: String = "",
                          context: ModelContext, settings: AppSettings) {
        let named = { (t: ReadyProgram.Text) in ReadyProgram.Text(name: t.name + suffix, description: t.description) }
        let p = ReadyProgram(id: "coach", it: named(g.it), en: named(g.en), es: named(g.es), level: g.level.rawValue, goal: g.goal.rawValue, equipment: "gym",
                             category: [], daysPerWeek: g.days.count, days: g.days)
        save(p, context: context, settings: settings)
        let pickable = Equipment.all.filter { $0 != "bodyweight" }
        var focus: [String] = []
        for m in answers.focus where !focus.contains(m) && focus.count < Coach.maxFocus { focus.append(m) }
        settings.coach = Coach.Setting(program: settings.activeProgram, level: answers.level, goal: answers.goal,
                                       equipment: pickable.filter { answers.equipment.contains($0) }, days: answers.days, minutes: answers.minutes,
                                       focus: focus, deload: deload, startedAt: startedAt ?? Date(), cardio: answers.cardio)
    }

    // MARK: - Programmi pronti (6.4, come `savePreset` in web/src/lib/actions.ts)

    /// Salva un programma pronto fra i tuoi: tutto (una scheda nuova, in uso, con un giorno per ogni giorno del programma) oppure solo il
    /// giorno `only` (nella scheda in uso). Gli esercizi sono i tuoi con lo stesso id del catalogo (il primo in elenco vince); quelli che
    /// mancano si creano dal catalogo. Le serie previste hanno id nuovi e nessun peso. Restituisce quanti giorni ha salvato.
    @MainActor
    @discardableResult
    static func save(_ p: ReadyProgram, only: Int? = nil, context: ModelContext, settings: AppSettings) -> Int {
        let exercises = ((try? context.fetch(FetchDescriptor<Exercise>())) ?? []).sorted { $0.sortIndex < $1.sortIndex }
        var byCatalog: [String: UUID] = [:]
        for e in exercises where !e.catalogID.isEmpty && !e.isArchived && byCatalog[e.catalogID] == nil { byCatalog[e.catalogID] = e.uuid }
        var top = exercises.map(\.sortIndex).max() ?? -1
        let chosen = only.map { i in p.days.indices.contains(i) ? [p.days[i]] : [] } ?? p.days
        for d in chosen {
            for it in d.items where byCatalog[it.catalog] == nil {
                guard let entry = Catalog.entry(id: it.catalog) else { continue }
                top += 1
                byCatalog[entry.id] = Exercise.fromCatalog(entry, sortIndex: top, unit: settings.unit, in: context).uuid
            }
        }
        let lang = Lang.launched
        let target: WorkoutProgram
        if only == nil {
            let progTop = ((try? context.fetch(FetchDescriptor<WorkoutProgram>())) ?? []).map(\.sortIndex).max() ?? -1
            target = WorkoutProgram(name: Lang.pick(it: p.it, en: p.en, es: p.es).name, sortIndex: progTop + 1)
            context.insert(target)
            settings.activeProgram = target.uuid.uuidString
        } else {
            target = current(context: context, settings: settings)
        }
        let dayTop = ((try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []).map(\.sortIndex).max() ?? -1
        for (i, d) in chosen.enumerated() {
            let t = WorkoutTemplate(name: Lang.pick(it: d.it, en: d.en, es: d.es), items: ReadyPrograms.items(d, exerciseOf: { byCatalog[$0] }, lang: lang), sortIndex: dayTop + 1 + i)
            t.iconRaw = d.icon ?? ""
            t.programRaw = target.uuid.uuidString
            context.insert(t)
        }
        try? context.save()
        return chosen.count
    }

    /// Nomi dei giorni della settimana, 0 = lunedì.
    static let weekdays = ["lun", "mar", "mer", "gio", "ven", "sab", "dom"]
}
