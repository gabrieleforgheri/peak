import SwiftUI
import SwiftData

// L'allenatore automatico (HEVY fase 10) sull'iPhone: come Coach.svelte, CoachQuestions.svelte, CoachPreview.svelte, CoachReport.svelte
// e CoachCard.svelte. Le regole stanno in `Coach` (Peak/Model/Coach.swift), il salvataggio in `Programs.saveCoach`.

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

/// Le domande (10.1), una per schermata, e in fondo l'anteprima. `redo`: si riparte dalle risposte salvate. `done`: dopo il salvataggio.
struct CoachQuestionsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    var redo = false
    /// Indietro dalla prima domanda, dove non c'è una pagina sotto (primo avvio, 11.5).
    var onBack: (() -> Void)? = nil
    let done: () -> Void

    @State private var step = 0
    @State private var a = Coach.Answers()
    @State private var loaded = false
    @State private var preview: Coach.Generated?
    private static let previewStep = 6
    private static let pickable = Equipment.all.filter { $0 != "bodyweight" }
    private static let levelHints = ["beginner": "Meno di un anno di allenamento, o riparti da zero.", "intermediate": "Da uno a tre anni di allenamento regolare.",
                                     "advanced": "Più di tre anni: servono più serie e giorni più specifici."]
    private static let goalHints = ["strength": "Pesi più alti, poche ripetizioni sui movimenti principali.", "muscle": "Più massa muscolare, ripetizioni medie e tante serie.",
                                    "fitness": "Forma generale: un po' di tutto, senza esagerare."]

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(step + 1), total: Double(Self.previewStep + 1))
                .tint(settings.accentColor)
                .padding(.horizontal, Theme.Space.l)
                .accessibilityLabel(Text(verbatim: String(format: "Passo %@ di %@".tr, "\(step + 1)", "\(Self.previewStep + 1)")))
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) { page }
                    .padding(Theme.Space.l)
                    .id(step)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            }
            Group {
                if step == Self.previewStep {
                    Button("Salva e usa questa scheda") { save() }.disabled(preview == nil)
                } else {
                    Button(step == 5 ? "Vedi la scheda" : "Continua") { go(step + 1) }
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
            if redo, let c = settings.coach { a = c.answers(excluded: []) } else { a.days = min(7, max(1, settings.weeklyGoal > 0 ? settings.weeklyGoal : 3)); a.equipment = Self.pickable }
        }
    }

    private func go(_ n: Int) {
        withAnimation(.snappy) { step = n }
        if n == Self.previewStep {
            var answers = a
            answers.excluded = settings.excludedExercises
            preview = Coach.generate(answers, catalog: Programs.coachCatalog, suggested: Set(Onboarding.suggested.values.flatMap { $0 }),
                                     owned: Programs.ownedCatalog(context: context))
        }
    }

    private func save() {
        guard let preview else { return }
        Programs.saveCoach(preview, answers: a, deload: settings.coach?.deload ?? false, startedAt: nil, context: context, settings: settings)
        Haptics.success()
        done()
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case 0:
            title("Che livello hai?", "Decide quante serie e quali esercizi.")
            ForEach(Coach.Level.allCases, id: \.self) { v in
                option((ProgramNames.level[v.rawValue] ?? "").tr, (Self.levelHints[v.rawValue] ?? "").tr, a.level == v) { a.level = v }
            }
        case 1:
            title("Qual è il tuo obiettivo?", nil)
            ForEach(Coach.Goal.allCases, id: \.self) { v in
                option((ProgramNames.goal[v.rawValue] ?? "").tr, (Self.goalHints[v.rawValue] ?? "").tr, a.goal == v) { a.goal = v }
            }
        case 2:
            title("Cosa hai a disposizione?", "Il corpo libero c'è sempre.")
            chips([("Palestra completa", Self.pickable), ("Solo manubri", ["dumbbell"]), ("Corpo libero", [])].map { p in
                (p.0.tr, Set(a.equipment) == Set(p.1), { a.equipment = p.1 })
            })
            SectionHeader(title: "Attrezzi")
            chips(Self.pickable.map { e in
                (EquipmentNames.name(e), a.equipment.contains(e), { a.equipment = a.equipment.contains(e) ? a.equipment.filter { $0 != e } : a.equipment + [e] })
            })
        case 3:
            title("Quanti giorni a settimana?", nil)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.m), count: 4), spacing: Theme.Space.m) {
                ForEach(Array(Coach.dayRange), id: \.self) { n in
                    Button { a.days = n; Haptics.tap() } label: {
                        Text(verbatim: "\(n)").font(Theme.Text.display)
                            .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                            .background(a.days == n ? settings.accentColor : Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous))
                            .foregroundStyle(a.days == n ? Color.black : Theme.textPrimary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(a.days == n ? .isSelected : [])
                }
            }
        case 4:
            title("Quanto dura un allenamento?", "Peak tiene la scheda dentro questi minuti.")
            GlassCard {
                Stepper(value: $a.minutes, in: Coach.minuteRange, step: 5) {
                    Text(verbatim: "\(a.minutes) " + "minuti".tr).font(Theme.Text.headline.monospacedDigit())
                }
            }
        case 5:
            title("Quali muscoli vuoi curare?", String(format: "Facoltativo, al massimo %@: avranno più serie.".tr, "\(Coach.maxFocus)"))
            chips(MuscleId.allCases.map { m in
                let id = m.rawValue
                return (MuscleStyle.name(id), a.focus.contains(id), {
                    if a.focus.contains(id) { a.focus.removeAll { $0 == id } } else if a.focus.count < Coach.maxFocus { a.focus.append(id) }
                })
            })
            Text(verbatim: (a.focus.count == 1 ? "1 muscolo scelto" : "\(a.focus.count) muscoli scelti").tr).mutedCaption(Theme.Text.footnote)
        default:
            if let preview {
                title("Ecco la tua scheda", nil)
                CoachPreview(g: preview)
            } else {
                ProgressView().frame(maxWidth: .infinity)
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
                Text(verbatim: hint).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.leading)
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
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: Theme.Space.s)], alignment: .leading, spacing: Theme.Space.s) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, x in
                SelectablePill(isOn: x.1, tint: settings.accentColor, action: x.2) { Text(verbatim: x.0) }
            }
        }
    }
}

/// L'anteprima di una scheda generata: i giorni con gli esercizi, minuti stimati e serie a settimana per muscolo.
struct CoachPreview: View {
    let g: Coach.Generated

    var body: some View {
        let text = Lang.isItalian ? g.it : g.en
        let band = Statistics.recommendedWeeklySets
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Text(verbatim: text.name).font(Theme.Text.headline)
            Text(verbatim: text.description).mutedCaption(Theme.Text.footnote)
            ForEach(Array(g.days.enumerated()), id: \.offset) { i, d in
                HStack {
                    SectionHeader(title: Lang.isItalian ? d.it : d.en)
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
