import SwiftUI
import SwiftData

// L'allenatore automatico (HEVY fase 10) sull'iPhone: come Coach.svelte, CoachQuestions.svelte, CoachPreview.svelte, CoachReport.svelte
// e CoachCard.svelte. Le regole stanno in `Coach` (Peak/Model/Coach.swift), il salvataggio in `Programs.saveCoach`.

/// I due modi del tab Allenamento (come il titolo con la freccia di Hevy): le tue schede, o il programma dell'allenatore.
enum WorkoutMode: String { case workout, trainer }

/// Il titolo «Workout» / «Trainer» con la freccia: un menu a due voci.
struct WorkoutModeMenu: View {
    @Environment(AppSettings.self) private var settings
    @Binding var mode: WorkoutMode

    var body: some View {
        HStack {
            Menu {
                Button { mode = .workout; Haptics.tap() } label: { Label("Workout", systemImage: mode == .workout ? "checkmark" : "dumbbell") }
                Button { mode = .trainer; Haptics.tap() } label: { Label("Trainer", systemImage: mode == .trainer ? "checkmark" : "bolt") }
            } label: {
                HStack(spacing: Theme.Space.s) {
                    Text(mode == .trainer ? "Trainer" : "Workout").font(Theme.Text.display).foregroundStyle(Theme.textPrimary)
                    Image(systemName: "chevron.down").font(Theme.Text.subhead.weight(.bold)).foregroundStyle(settings.accentColor)
                }
                .frame(minHeight: 44)
            }
            .accessibilityLabel("Cambia modo")
            .accessibilityValue(Text(mode == .trainer ? "Trainer" : "Workout"))
            Spacer(minLength: 0)
        }
    }
}

/// «Trainer» senza un programma: cosa fa e i due modi per andare avanti (come la pagina di presentazione di Hevy).
struct TrainerIntro: View {
    @Environment(AppSettings.self) private var settings
    let start: () -> Void
    let own: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            GlassCard {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text("Segui un programma guidato con progressione.").font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                    benefit("person.crop.rectangle", "Programma personalizzato", "Generato in base alle tue preferenze.")
                    benefit("arrow.up.right", "Sovraccarico progressivo", "I pesi aumentano man mano che migliori.")
                    benefit("lightbulb", "Consigli dell'allenatore", "Suggerimenti su quando cambiare o sostituire gli esercizi.")
                }
            }
            Button("Inizia con il Trainer", action: start).buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
            Button("Creo io i miei allenamenti", action: own).buttonStyle(SecondaryButtonStyle())
        }
    }

    private func benefit(_ symbol: String, _ name: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: symbol).font(Theme.Text.headline).foregroundStyle(settings.accentColor).frame(width: Theme.Space.xl)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(name.tr).font(Theme.Text.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(text.tr).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

/// L'ingresso in «Allenamento»: senza allenatore invita a creare un programma, con l'allenatore apre la sua pagina.
struct CoachCard: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        // il collegamento sta dietro, nascosto: in una List un NavigationLink visibile aggiunge la sua freccia e accorcia la riga
        GlassCard(padding: Theme.Space.m) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "figure.strengthtraining.traditional").font(Theme.Text.title).foregroundStyle(settings.accentColor).frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    if let c = settings.coach {
                        Text("Il tuo allenatore").font(Theme.Text.subhead.weight(.bold)).foregroundStyle(Theme.textPrimary)
                        Text(verbatim: String(format: "Settimana %@, report e cambio degli esercizi".tr, "\(max(0, Coach.week(startedAt: c.startedAt) ?? 0) + 1)")).mutedCaption()
                    } else {
                        Text("Un programma su misura").font(Theme.Text.subhead.weight(.bold)).foregroundStyle(Theme.textPrimary)
                        Text("Poche domande, e Peak costruisce giorni, esercizi e serie per te.").mutedCaption()
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
            }
        }
        .background { NavigationLink { CoachView() } label: { EmptyView() }.opacity(0) }
    }
}

/// La pagina dell'allenatore (10.5): settimana e blocco, report, scarico, cambio degli esercizi secondari, domande ed esclusi.
struct CoachView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query private var programs: [WorkoutProgram]
    @Query private var templates: [WorkoutTemplate]
    @Query private var exercises: [Exercise]
    @State private var asking = false
    @State private var rotation: (g: Coach.Generated, block: Int)?
    @State private var message: String?

    private var program: WorkoutProgram? { settings.coach.flatMap { c in programs.first { $0.uuid.uuidString == c.program } } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if let c = settings.coach {
                    if let program { week(c, program) } else {
                        GlassCard {
                            VStack(alignment: .leading, spacing: Theme.Space.m) {
                                Text("La scheda dell'allenatore non c'è più.").font(Theme.Text.headline)
                                Text("L'hai eliminata o cancellata: le settimane non si possono più contare. Le tue risposte restano.").mutedCaption(Theme.Text.footnote)
                                Button("Fai un nuovo programma") { asking = true }.buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                            }
                        }
                    }
                    Button { asking = true } label: { Label("Rifai le domande", systemImage: "pencil") }.buttonStyle(SecondaryButtonStyle())
                } else {
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.m) {
                            Text("Un programma su misura").font(Theme.Text.headline)
                            Text("Rispondi a poche domande: Peak costruisce giorni, esercizi e serie per te. Non è intelligenza artificiale, solo regole scritte, e puoi cambiare tutto dopo.")
                                .mutedCaption(Theme.Text.footnote)
                            Button("Inizia") { asking = true }.buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                        }
                    }
                }
                excludedSection
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Allenatore")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $asking) { CoachQuestionsView(redo: settings.coach != nil) { asking = false } }
        .sheet(isPresented: Binding(get: { rotation != nil }, set: { if !$0 { rotation = nil } })) {
            if let r = rotation { rotationSheet(r.g, block: r.block) }
        }
        .celebrationToast(message ?? "", symbol: "checkmark", trigger: message == nil ? 0 : 1)
    }

    private func week(_ c: Coach.Setting, _ program: WorkoutProgram) -> some View {
        let week = max(0, Coach.week(startedAt: c.startedAt) ?? 0), block = Coach.block(startedAt: c.startedAt)
        let inBlock = week % Coach.blockWeeks
        let deloading = Coach.deloadWeek(startedAt: c.startedAt, deload: c.deload)
        let report = Coach.report(StatisticsStore.shared.digests, weeklyGoal: settings.weeklyGoal, focus: c.focus,
                                  muscleOrder: MuscleId.allCases.map(\.rawValue), today: Statistics.dayKey(Date()))
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            GlassCard {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    HStack {
                        Text("Settimana").mutedCaption()
                        Spacer()
                        if deloading { Text("Scarico").font(Theme.Text.micro).foregroundStyle(settings.accentColor) }
                    }
                    Text(verbatim: "\(week + 1)").font(Theme.Text.display)
                    Text(verbatim: String(format: "Blocco %@, settimana %@ di %@".tr, "\(block + 1)", "\(inBlock + 1)", "\(Coach.blockWeeks)")).mutedCaption(Theme.Text.footnote)
                    HStack(spacing: Theme.Space.xs) {
                        ForEach(0..<Coach.blockWeeks, id: \.self) { i in
                            Capsule().fill(i == inBlock ? settings.accentColor : i < inBlock ? settings.accentColor.opacity(0.45) : Theme.cardStrong)
                                .overlay(Capsule().strokeBorder(c.deload && i == Coach.blockWeeks - 1 ? Theme.textTertiary : .clear, lineWidth: 1))
                                .frame(height: Theme.Space.s)
                        }
                    }
                    .padding(.top, Theme.Space.s)
                    .accessibilityElement()
                    .accessibilityLabel(Text(verbatim: String(format: "Settimana %@ di %@ del blocco".tr, "\(inBlock + 1)", "\(Coach.blockWeeks)")))
                    Text(verbatim: "\(program.name) · \((ProgramNames.level[c.level.rawValue] ?? "").tr) · \((ProgramNames.goal[c.goal.rawValue] ?? "").tr)")
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).lineLimit(1).padding(.top, Theme.Space.s)
                }
            }
            NavigationLink { CoachReportView() } label: {
                GlassCard(padding: Theme.Space.m) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Report del programma").font(Theme.Text.subhead.weight(.bold)).foregroundStyle(Theme.textPrimary)
                            Text(verbatim: String(format: "Questa settimana %@ di %@ allenamenti".tr, "\(report.goal.done)", "\(report.goal.target)")).mutedCaption()
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            .buttonStyle(.plain)
            GlassCard {
                Toggle(isOn: Binding(get: { c.deload }, set: { on in settings.coach?.deload = on })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Settimana di scarico").font(Theme.Text.subhead.weight(.bold))
                        Text("Ogni sesta settimana i pesi previsti scendono del 40 per cento, per recuperare.").mutedCaption()
                    }
                }
                .tint(settings.accentColor)
            }
            Button { rotate(c, program, from: block) } label: { Label("Cambia gli esercizi secondari", systemImage: "arrow.triangle.2.circlepath") }
                .buttonStyle(SecondaryButtonStyle())
            Text("Gli esercizi principali restano. La scheda nuova si aggiunge, la vecchia la tieni.").mutedCaption()
        }
    }

    /// Dal blocco in corso in avanti, il primo che propone qualcosa che la scheda non ha già.
    private func rotate(_ c: Coach.Setting, _ program: WorkoutProgram, from block: Int) {
        let have = Set(templates.filter { $0.programRaw == program.uuid.uuidString }
            .flatMap { t in t.items.compactMap { item in exercises.first { $0.uuid == item.exercise }?.catalogID } })
        let catalog = Programs.coachCatalog, owned = Programs.ownedCatalog(context: context)
        let suggested = Set(Onboarding.suggested.values.flatMap { $0 })
        for b in block..<(block + 8) {
            let g = Coach.generate(c.answers(excluded: settings.excludedExercises, block: b), catalog: catalog, suggested: suggested, owned: owned)
            if g.days.contains(where: { $0.items.contains { !have.contains($0.catalog) } }) { rotation = (g, b); return }
        }
        message = "Non ci sono altri esercizi secondari da proporre con queste risposte.".tr
    }

    private func rotationSheet(_ g: Coach.Generated, block: Int) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    CoachPreview(g: g)
                    Button("Salva come nuova scheda") {
                        guard let c = settings.coach else { return }
                        Programs.saveCoach(g, answers: c.answers(excluded: settings.excludedExercises), deload: c.deload, startedAt: c.startedAt,
                                           suffix: " · " + String(format: "blocco %@".tr, "\(block + 1)"), context: context, settings: settings)
                        Haptics.success()
                        rotation = nil
                        message = "Nuova scheda salvata e in uso. La vecchia resta fra le tue.".tr
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                }
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle("Esercizi secondari nuovi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Annulla") { rotation = nil } } }
        }
    }

    @ViewBuilder
    private var excludedSection: some View {
        SectionHeader(title: "Non proporre più").padding(.top, Theme.Space.s)
        let excluded = settings.excludedExercises
        if excluded.isEmpty {
            GlassCard { Text("Nessuno: l'allenatore può proporre tutto il catalogo.").mutedCaption(Theme.Text.footnote) }
        } else {
            GlassCard(padding: Theme.Space.m) {
                VStack(spacing: Theme.Space.s) {
                    ForEach(excluded, id: \.self) { id in
                        let name = Catalog.entry(id: id)?.name ?? id
                        HStack {
                            Text(verbatim: name).font(Theme.Text.subhead).lineLimit(1)
                            Spacer()
                            Button("Rimuovi") { settings.excludedExercises.removeAll { $0 == id } }
                                .buttonStyle(.bordered)
                                .accessibilityLabel(Text(verbatim: String(format: "Rimuovi %@ dall'elenco".tr, name)))
                        }
                    }
                }
            }
            Text(verbatim: (excluded.count == 1 ? "1 esercizio escluso." : "\(excluded.count) esercizi esclusi.").tr + " " + "Se lo rimuovi, l'allenatore può proporlo di nuovo.".tr)
                .mutedCaption()
        }
    }
}

/// Le domande (10.1, come il Trainer di Hevy), una per schermata: obiettivo, esperienza, peso, giorni, cardio, durata, muscolo da curare, dove ti
/// alleni, attrezzi; in fondo il riepilogo con la scheda. `redo`: si riparte dalle risposte salvate. `done`: dopo il salvataggio.
struct CoachQuestionsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Query(sort: \BodyWeightEntry.date, order: .reverse) private var weights: [BodyWeightEntry]
    var redo = false
    /// Indietro dalla prima domanda, dove non c'è una pagina sotto (primo avvio, 11.5).
    var onBack: (() -> Void)? = nil
    let done: () -> Void

    @State private var step = 0
    @State private var a = Coach.Answers()
    @State private var loaded = false
    @State private var preview: Coach.Generated?
    @State private var weightKg = 75.0
    @State private var weightTouched = false
    @State private var showPlan = false
    /// Chi ha già una pesata (per esempio dalle pagine del primo avvio) non se la sente chiedere di nuovo; deciso all'apertura.
    @State private var skipWeight = false
    private static let weightStep = 2
    private static let summaryStep = 9
    private var totalSteps: Int { Self.summaryStep + (skipWeight ? 0 : 1) }
    private var shownStep: Int { step + (skipWeight && step > Self.weightStep ? 0 : 1) }
    private static let pickable = Equipment.all.filter { $0 != "bodyweight" }
    private static let goalNames = ["muscle": "Aumentare la massa muscolare", "strength": "Diventare più forte", "fitness": "Perdere grasso"]
    private static let goalHints = ["muscle": "Più massa muscolare, ripetizioni medie e tante serie.", "strength": "Pesi più alti, poche ripetizioni sui movimenti principali.",
                                    "fitness": "Ripetizioni alte e recuperi brevi."]
    private static let levelHints = ["beginner": "Meno di un anno di allenamento, o riparti da zero.", "intermediate": "Da uno a tre anni di allenamento regolare.",
                                     "advanced": "Più di tre anni: servono più serie e giorni più specifici."]
    private static let cardioNames: [Coach.Cardio: String] = [.none: "No", .start: "Sì, all'inizio", .end: "Sì, alla fine"]
    private static let placeNames: [Coach.Place: (String, String)] = [
        .large: ("Palestra grande", "Centro fitness completo."), .commercial: ("Palestra commerciale", "Palestra pubblica compatta, con macchine e attrezzi di base."),
        .garage: ("Garage", "Bilancieri, rack, manubri e panca."), .home: ("A casa", "Attrezzatura limitata: manubri, sbarra e panca.")]
    private static let focusNames: [Coach.FocusGroup: String] = [.balanced: "Programma equilibrato", .core: "Core", .chest: "Petto", .arms: "Braccia", .legs: "Gambe",
                                                                  .shoulders: "Spalle", .back: "Schiena"]

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(shownStep), total: Double(totalSteps))
                .tint(settings.accentColor)
                .padding(.horizontal, Theme.Space.l)
                .accessibilityLabel(Text(verbatim: String(format: "Passo %@ di %@".tr, "\(shownStep)", "\(totalSteps)")))
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) { page }
                    .padding(Theme.Space.l)
                    .id(step)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            }
            Group {
                if step == Self.summaryStep {
                    Button("Salva e usa questa scheda") { save() }.disabled(preview == nil)
                } else {
                    Button(step == Self.summaryStep - 1 ? "Vedi il riepilogo" : "Continua") { go(step + 1) }
                        .disabled(step == Self.weightStep && !OnboardingView.validWeight.contains(weightKg))
                }
            }
            .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.s)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Il tuo programma su misura")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(step > 0 || onBack != nil)
        .toolbar {
            if step > 0 || onBack != nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button { if step > 0 { go(step - 1) } else { onBack?() } } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Indietro")
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if redo, let c = settings.coach {
                a = c.answers(excluded: [])
                // una scheda salvata prima del cardio: valeva la regola di prima
                if a.cardio == nil { a.cardio = a.goal == .fitness && a.minutes >= 45 ? .end : Coach.Cardio.none }
            } else {
                a.days = min(Coach.dayRange.upperBound, max(Coach.dayRange.lowerBound, settings.weeklyGoal > 0 ? settings.weeklyGoal : Coach.recommendedDays))
                a.equipment = Self.pickable
                a.minutes = Coach.recommendedMinutes
                a.cardio = Coach.Cardio.none
            }
            if let last = weights.first?.weight { weightKg = last; skipWeight = true }
        }
    }

    private func go(_ n: Int) {
        let target = skipWeight && n == Self.weightStep ? (n > step ? n + 1 : n - 1) : n
        withAnimation(.snappy) { step = target }
        if target == Self.summaryStep {
            var answers = a
            answers.excluded = settings.excludedExercises
            preview = Coach.generate(answers, catalog: Programs.coachCatalog, suggested: Set(Onboarding.suggested.values.flatMap { $0 }),
                                     owned: Programs.ownedCatalog(context: context))
        }
    }

    private func save() {
        guard let preview else { return }
        Programs.saveCoach(preview, answers: a, deload: settings.coach?.deload ?? false, startedAt: nil, context: context, settings: settings)
        // il peso si scrive solo se l'hai toccato (e dentro i limiti del server): il valore di partenza non è una pesata
        if weightTouched, OnboardingView.validWeight.contains(weightKg) {
            context.insert(BodyWeightEntry(weight: weightKg))
            try? context.save()
            if settings.healthSyncEnabled { let kg = weightKg; Task { try? await HealthService.saveBodyWeight(kg, date: Date()) } }
        }
        Haptics.success()
        done()
    }

    private var focusGroup: Coach.FocusGroup? { Coach.focusGroup(of: a.focus) }
    private var place: Coach.Place? { Coach.place(of: a.equipment) }
    private func minutesText(_ m: Int) -> String {
        m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) h" : "\(m / 60) h \(m % 60) min"
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case 0:
            title("Qual è il tuo obiettivo principale?", nil)
            ForEach(["muscle", "strength", "fitness"], id: \.self) { id in
                let v = Coach.Goal(rawValue: id)!
                option((Self.goalNames[id] ?? "").tr, (Self.goalHints[id] ?? "").tr, a.goal == v) { a.goal = v }
            }
        case 1:
            title("Che esperienza hai?", "Decide quante serie e quali esercizi.")
            ForEach(Coach.Level.allCases, id: \.self) { v in
                option((ProgramNames.level[v.rawValue] ?? "").tr, (Self.levelHints[v.rawValue] ?? "").tr, a.level == v) { a.level = v }
            }
        case Self.weightStep:
            title("Quanto pesi?", "I tuoi dati sono privati e al sicuro.")
            GlassCard(padding: Theme.Space.l, tint: settings.accentColor) {
                WeightStepper(kilograms: Binding(get: { weightKg }, set: { weightKg = $0; weightTouched = true }), step: 0, unit: settings.unit, tint: settings.accentColor,
                              nativeStep: settings.unit.bodyWeightStep)
            }
            Text("Se lo cambi, lo salvo come pesata di oggi.").mutedCaption(Theme.Text.footnote)
        case 3:
            title("Quante volte a settimana vuoi allenarti?", nil)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.m), count: 3), spacing: Theme.Space.m) {
                ForEach(Coach.dayOptions + (Coach.dayOptions.contains(a.days) ? [] : [a.days]), id: \.self) { n in
                    Button { a.days = n; Haptics.tap() } label: {
                        VStack(spacing: Theme.Space.xs) {
                            Text(verbatim: "\(n)").font(Theme.Text.display)
                            Text(n == Coach.recommendedDays ? "Consigliato" : " ").font(Theme.Text.micro)
                        }
                        .frame(maxWidth: .infinity, minHeight: 96)
                        .background(a.days == n ? settings.accentColor : Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous))
                        .foregroundStyle(a.days == n ? Color.black : Theme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(a.days == n ? .isSelected : [])
                }
            }
        case 4:
            title("Vuoi aggiungere del cardio agli allenamenti?", nil)
            ForEach(Coach.Cardio.allCases, id: \.self) { v in
                option((Self.cardioNames[v] ?? "").tr, "", a.cardio == v) { a.cardio = v }
            }
        case 5:
            title("Quanto devono durare gli allenamenti?", "Peak tiene la scheda dentro questi minuti.")
            ForEach(Coach.minuteOptions + (Coach.minuteOptions.contains(a.minutes) ? [] : [a.minutes]), id: \.self) { m in
                option(minutesText(m), m == Coach.recommendedMinutes ? "Consigliato".tr : "", a.minutes == m) { a.minutes = m }
            }
        case 6:
            title("Su quale gruppo muscolare vuoi concentrarti?", "La scheda sarà completa, ma puoi dare più attenzione a un gruppo.")
            ForEach(Coach.focusGroups, id: \.id) { g in
                option((Self.focusNames[g.id] ?? "").tr, "", focusGroup == g.id) { a.focus = g.muscles }
            }
            if focusGroup == nil {
                option(String(format: "Muscoli scelti prima (%@)".tr, "\(a.focus.count)"), "", true) {}
            }
        case 7:
            title("Dove ti alleni?", "Scegli dove ti alleni di solito.")
            ForEach(Coach.places, id: \.id) { p in
                let n = Self.placeNames[p.id] ?? ("", "")
                option(n.0.tr, n.1.tr, place == p.id) { a.equipment = p.equipment }
            }
        case 8:
            title("Personalizza gli attrezzi", "Il corpo libero c'è sempre. Puoi cambiare la scelta più avanti.")
            chips(Self.pickable.map { e in
                (EquipmentNames.name(e), a.equipment.contains(e), { a.equipment = a.equipment.contains(e) ? a.equipment.filter { $0 != e } : a.equipment + [e] })
            })
        default:
            if let preview {
                title("Il tuo programma", "Su misura per il tuo livello, con il progresso incluso.")
                summary
                Button { withAnimation(.snappy) { showPlan.toggle() } } label: {
                    Label(showPlan ? "Nascondi gli esercizi" : "Vedi gli esercizi della scheda", systemImage: showPlan ? "chevron.up" : "chevron.down")
                        .font(Theme.Text.subhead.weight(.semibold))
                }
                .buttonStyle(.plain).foregroundStyle(settings.accentColor)
                if showPlan { CoachPreview(g: preview) }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    /// Le quattro carte (obiettivo, attrezzatura, livello, allenamenti) e la strategia.
    private var summary: some View {
        let levelIndex = (Coach.Level.allCases.firstIndex(of: a.level) ?? 0) + 1
        let columns = [GridItem(.flexible(), spacing: Theme.Space.m), GridItem(.flexible(), spacing: Theme.Space.m)]
        return VStack(alignment: .leading, spacing: Theme.Space.l) {
            LazyVGrid(columns: columns, spacing: Theme.Space.m) {
                card("Obiettivo", (Self.goalNames[a.goal.rawValue] ?? "").tr, "scope", nil)
                card("Attrezzatura", place.flatMap { Self.placeNames[$0]?.0.tr } ?? "Personalizzata".tr, "building.2", nil)
                card("Livello", (ProgramNames.level[a.level.rawValue] ?? "").tr, "chart.bar", (levelIndex, 3))
                card("Allenamenti a settimana", "\(a.days)", "calendar", (a.days, 7))
            }
            SectionHeader(title: "Strategia di allenamento")
            GlassCard(padding: Theme.Space.m) {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    strategy("arrow.up.right", "Sovraccarico progressivo", "Aumenta gradualmente peso o ripetizioni per continuare a migliorare.")
                    strategy("chart.line.uptrend.xyaxis", "Report dei progressi", "Guarda come migliori, così sai sempre a che punto sei.")
                    strategy("lightbulb", "Consigli dell'allenatore", "Suggerimenti su quando cambiare o sostituire gli esercizi.")
                }
            }
        }
    }

    private func card(_ label: String, _ value: String, _ symbol: String, _ bar: (Int, Int)?) -> some View {
        GlassCard(padding: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Image(systemName: symbol).font(Theme.Text.headline).foregroundStyle(settings.accentColor)
                Text(label.tr).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                Text(verbatim: value).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary).lineLimit(2).minimumScaleFactor(0.8)
                if let bar {
                    HStack(spacing: Theme.Space.xs) {
                        ForEach(0..<bar.1, id: \.self) { i in Capsule().fill(i < bar.0 ? settings.accentColor : Theme.stroke).frame(height: Theme.Space.xs) }
                    }
                }
            }
        }
    }

    private func strategy(_ symbol: String, _ name: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            Image(systemName: symbol).font(Theme.Text.headline).foregroundStyle(settings.accentColor).frame(width: Theme.Space.xl)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(name.tr).font(Theme.Text.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text(text.tr).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func title(_ text: String, _ sub: String?) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Text(text.tr).font(Theme.Text.display).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
            if let sub { Text(sub.tr).font(Theme.Text.body).foregroundStyle(Theme.textSecondary) }
        }
    }

    private func option(_ name: String, _ hint: String, _ on: Bool, _ pick: @escaping () -> Void) -> some View {
        Button { pick(); Haptics.tap() } label: {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: name).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                if !hint.isEmpty { Text(verbatim: hint).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.leading) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.l)
            .background(on ? settings.accentColor.opacity(0.1) : Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous).strokeBorder(on ? settings.accentColor : Theme.stroke, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func chips(_ items: [(String, Bool, () -> Void)]) -> some View {
        ChipFlow(spacing: Theme.Space.s) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, x in
                SelectablePill(isOn: x.1, tint: settings.accentColor, action: x.2) { Text(verbatim: x.0) }
            }
        }
    }
}

/// Le pillole una dopo l'altra, a capo quando la riga è piena.
private struct ChipFlow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(in: proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(in: bounds.width, subviews).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func place(in width: CGFloat, _ subviews: Subviews) -> (points: [CGPoint], size: CGSize) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing; row = max(row, size.height); widest = max(widest, x - spacing)
        }
        return (points, CGSize(width: widest, height: y + row))
    }
}

/// L'anteprima di una scheda generata: i giorni con gli esercizi, minuti stimati e serie a settimana per muscolo.
struct CoachPreview: View {
    let g: Coach.Generated

    var body: some View {
        let text = Lang.pick(it: g.it, en: g.en, es: g.es)
        let band = Statistics.recommendedWeeklySets
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(verbatim: text.name).font(Theme.Text.headline)
            Text(verbatim: text.description).mutedCaption(Theme.Text.footnote)
            ForEach(Array(g.days.enumerated()), id: \.offset) { i, d in
                HStack {
                    SectionHeader(title: Lang.pick(it: d.it, en: d.en, es: d.es))
                    Spacer()
                    Text(verbatim: "\(i < g.minutes.count ? g.minutes[i] : 0) min").mutedCaption()
                }
                GlassCard(padding: Theme.Space.m) {
                    VStack(spacing: Theme.Space.s) {
                        ForEach(Array(d.items.enumerated()), id: \.offset) { _, it in
                            let e = Catalog.entry(id: it.catalog)
                            HStack(spacing: Theme.Space.m) {
                                if let e, !e.muscleIDs.isEmpty {
                                    MuscleFigureView(muscles: e.muscleIDs, view: AnatomyView(rawValue: e.view)).frame(width: 44, height: 44)
                                } else { Color.clear.frame(width: 44, height: 44) }
                                Text(verbatim: e?.name ?? it.catalog).font(Theme.Text.subhead).lineLimit(1)
                                Spacer(minLength: Theme.Space.s)
                                Text(verbatim: ExploreProgramView.setsText(it)).font(Theme.Text.footnote.monospacedDigit())
                            }
                        }
                    }
                }
            }
            SectionHeader(title: "Serie a settimana per muscolo")
            GlassCard(padding: Theme.Space.m) {
                VStack(spacing: Theme.Space.s) {
                    ForEach(g.weeklySets.filter { $0.value > 0 }.sorted { $0.value > $1.value }, id: \.key) { m, n in
                        SetsLine(name: MuscleStyle.name(m), sets: n, band: [band.low, band.high])
                    }
                }
            }
            Text(verbatim: String(format: "Fascia consigliata: %@-%@ serie a settimana".tr, "\(Int(band.low))", "\(Int(band.high))")).mutedCaption()
        }
    }
}

/// Un muscolo con le sue serie e la fascia consigliata.
private struct SetsLine: View {
    @Environment(AppSettings.self) private var settings
    let name: String
    let sets: Double
    let band: [Double]
    var status: String?

    var body: some View {
        let top = max(Coach.maxWeeklySets, sets, band.last ?? 0) * 1.1
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack {
                Text(verbatim: name).font(Theme.Text.footnote).lineLimit(1)
                Spacer()
                Text(verbatim: MuscleStyle.number(sets)).font(Theme.Text.footnote.weight(.bold).monospacedDigit())
                if let status {
                    Text(verbatim: (status == "inside" ? "Nella fascia" : status == "above" ? "Sopra" : "Sotto").tr)
                        .font(Theme.Text.micro).foregroundStyle(status == "inside" ? Theme.positive : Theme.textSecondary)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.cardStrong)
                    if band.count == 2 {
                        Rectangle().fill(Theme.band)
                            .frame(width: geo.size.width * (band[1] - band[0]) / top)
                            .offset(x: geo.size.width * band[0] / top)
                    }
                    Capsule().fill(settings.accentColor).frame(width: max(4, geo.size.width * min(1, sets / top)))
                }
            }
            .frame(height: 8)
            .clipShape(Capsule())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: String(format: "%@: %@ serie, fascia consigliata %@-%@".tr, name, MuscleStyle.number(sets), "\(Int(band.first ?? 0))", "\(Int(band.last ?? 0))")))
    }
}

/// Il report del programma (10.4): obiettivo della settimana, peso medio, esercizi in crescita, serie per muscolo contro la fascia.
struct CoachReportView: View {
    @Environment(AppSettings.self) private var settings
    @Query private var exercises: [Exercise]
    private let store = StatisticsStore.shared

    var body: some View {
        let report = Coach.report(store.digests, weeklyGoal: settings.weeklyGoal, focus: settings.coach?.focus ?? [],
                                  muscleOrder: MuscleId.allCases.map(\.rawValue), today: Statistics.dayKey(Date()))
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if store.digests.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Text("Ancora nessun dato").font(Theme.Text.headline)
                            Text("Concludi il primo allenamento: qui vedrai l'obiettivo, i progressi e le serie per muscolo.").mutedCaption(Theme.Text.footnote)
                        }
                    }
                } else {
                    content(report)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Report del programma")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func content(_ r: Coach.Report) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text("Obiettivo della settimana").mutedCaption()
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: "\(r.goal.done)").font(Theme.Text.display) + Text(verbatim: "/\(r.goal.target)").font(Theme.Text.title).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if r.goal.reached { Label("Raggiunto", systemImage: "checkmark").font(Theme.Text.caption).foregroundStyle(Theme.positive) }
                }
                Text("allenamenti da lunedì").mutedCaption(Theme.Text.footnote)
                ProgressBar(fraction: r.goal.target > 0 ? min(1, Double(r.goal.done) / Double(r.goal.target)) : 0, tint: settings.accentColor)
            }
        }
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text("Peso medio").mutedCaption()
                Text(verbatim: r.averageWeight > 0 ? Fmt.weight(r.averageWeight, unit: settings.unit) : "—").font(Theme.Text.display)
                Text("per ripetizione, negli ultimi 7 giorni").mutedCaption(Theme.Text.footnote)
            }
        }
        SectionHeader(title: "Esercizi in crescita")
        let growing = r.growing.compactMap { p in exercises.first { $0.uuid.uuidString == p.exercise } }
        GlassCard(padding: Theme.Space.m) {
            if growing.isEmpty {
                Text("Nessun esercizio in crescita per ora: servono almeno due settimane di dati.").mutedCaption(Theme.Text.footnote)
            } else {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("Ultime 4 settimane contro le 8 prima.").mutedCaption()
                    ForEach(growing) { e in
                        NavigationLink { ExerciseDetailView(exercise: e) } label: {
                            HStack {
                                Text(verbatim: e.displayName).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                Spacer()
                                Text("In crescita").font(Theme.Text.micro).foregroundStyle(Theme.positive)
                                Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                            }
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        SectionHeader(title: "Serie per muscolo, ultimi 7 giorni")
        GlassCard(padding: Theme.Space.m) {
            VStack(spacing: Theme.Space.m) {
                let radar = r.muscles.sorted { $0.sets > $1.sets }.prefix(8)
                if radar.count >= 3 {
                    RadarChart(axes: radar.map { MuscleStyle.name($0.muscle) }, current: radar.map(\.sets), tint: settings.accentColor,
                               summary: radar.map { "\(MuscleStyle.name($0.muscle)): \(MuscleStyle.number($0.sets))" }.joined(separator: "; "))
                        .frame(height: 240)
                }
                ForEach(r.muscles, id: \.muscle) { x in
                    SetsLine(name: MuscleStyle.name(x.muscle), sets: x.sets, band: x.band, status: x.status)
                }
            }
        }
    }
}
