import SwiftUI
import SwiftData

/// «Esplora» (HEVY 6.4): i programmi pronti di `common/programs.json`, da filtrare per categoria, livello, obiettivo e attrezzatura.
/// Se ne apre uno per vederne i giorni e salvarlo tutto o un giorno solo. Come `Explore.svelte` e `ExploreProgram.svelte`.
struct ExploreView: View {
    @Environment(AppSettings.self) private var settings
    /// Dopo «Salva il programma» si torna in Allenamento.
    let onSaved: () -> Void

    @State private var category = ""
    @State private var level = ""
    @State private var goal = ""
    @State private var equipment = ""

    private let all = ReadyPrograms.bundled
    private var filtering: Bool { !(category + level + goal + equipment).isEmpty }
    private var list: [ReadyProgram] {
        all.filter { p in (category.isEmpty || p.category.contains(category)) && (level.isEmpty || p.level == level) && (goal.isEmpty || p.goal == goal) && (equipment.isEmpty || p.equipment == equipment) }
    }
    private func reset() { category = ""; level = ""; goal = ""; equipment = "" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Programmi pronti da salvare fra i tuoi: li trovi in Allenamento, con i tuoi pesi da scegliere.")
                    .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                // le categorie che esistono davvero nei dati, nell'ordine di sempre
                FilterRow(title: "Categoria", values: ReadyPrograms.categories.filter { c in all.contains { $0.category.contains(c) } }, names: ProgramNames.category, current: $category)
                FilterRow(title: "Livello", values: ReadyPrograms.levels, names: ProgramNames.level, current: $level)
                FilterRow(title: "Obiettivo", values: ReadyPrograms.goals, names: ProgramNames.goal, current: $goal)
                FilterRow(title: "Attrezzatura", values: ReadyPrograms.equipment, names: ProgramNames.equipment, current: $equipment)
                HStack {
                    SectionHeader(title: list.count == 1 ? "1 programma" : "\(list.count) programmi")
                    if filtering { Button("Azzera i filtri", action: reset).font(Theme.Text.caption).foregroundStyle(settings.accentColor) }
                }
                ForEach(list) { p in
                    NavigationLink { ExploreProgramView(program: p, onSaved: onSaved) } label: { card(p) }.buttonStyle(.plain)
                }
                if list.isEmpty {
                    VStack(spacing: Theme.Space.m) {
                        Text("Nessun programma con questi filtri.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                        Button("Azzera i filtri", action: reset).buttonStyle(SecondaryButtonStyle())
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Esplora")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func card(_ p: ReadyProgram) -> some View {
        let text = Lang.pick(it: p.it, en: p.en, es: p.es)
        return GlassCard(padding: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack {
                    Text(verbatim: text.name).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    Spacer(minLength: Theme.Space.s)
                    Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                }
                Text(verbatim: text.description).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).lineLimit(3).multilineTextAlignment(.leading)
                ProgramTags(program: p)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Il dettaglio di un programma: i giorni con gli esercizi, «Salva il programma» e «Salva solo questo giorno».
struct ExploreProgramView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    let program: ReadyProgram
    let onSaved: () -> Void
    /// I giorni già salvati da questa pagina: il tasto lo dice e non lo rifà per sbaglio.
    @State private var saved: [Int] = []
    @State private var toastTick = 0

    var body: some View {
        let text = Lang.pick(it: program.it, en: program.en, es: program.es)
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text(verbatim: text.description).font(Theme.Text.body).foregroundStyle(Theme.textSecondary)
                ProgramTags(program: program)
                Button("Salva il programma") {
                    Programs.save(program, context: context, settings: settings)
                    Haptics.success()
                    onSaved()
                }
                .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                Text("Crea una scheda con questi giorni. Gli esercizi che hai già restano i tuoi, gli altri si aggiungono dal catalogo. I pesi li scegli tu.")
                    .font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                ForEach(Array(program.days.enumerated()), id: \.offset) { i, d in day(i, d) }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle(Text(verbatim: text.name))
        .navigationBarTitleDisplayMode(.inline)
        .celebrationToast("Giorno salvato fra i tuoi.".tr, symbol: "checkmark", trigger: toastTick)
    }

    private func day(_ i: Int, _ d: ProgramDay) -> some View {
        let name = Lang.pick(it: d.it, en: d.en, es: d.es)
        let minutes = ReadyPrograms.estimateMinutes(d.items)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                TemplateIconView(icon: d.icon ?? "", name: name, size: 16)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous).fill(settings.accentColor.opacity(0.16)))
                Text(verbatim: name).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: Theme.Space.s)
                Text(verbatim: (minutes == 1 ? "1 min" : "\(minutes) min").tr).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            }
            .padding(.top, Theme.Space.s)
            GlassCard(padding: Theme.Space.m) {
                VStack(spacing: Theme.Space.m) {
                    ForEach(Array(d.items.enumerated()), id: \.offset) { _, it in itemRow(it) }
                }
            }
            Button {
                Programs.save(program, only: i, context: context, settings: settings)
                saved.append(i)
                toastTick += 1
                Haptics.success()
            } label: {
                if saved.contains(i) { Label("Salvato", systemImage: "checkmark") } else { Text("Salva solo questo giorno") }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(saved.contains(i))
        }
    }

    private func itemRow(_ it: ProgramItem) -> some View {
        let entry = Catalog.entry(id: it.catalog)
        return HStack(spacing: Theme.Space.m) {
            if let entry, !entry.muscleIDs.isEmpty {
                MuscleFigureView(muscles: entry.muscleIDs, view: AnatomyView(rawValue: entry.view)).frame(width: 44, height: 44)
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: entry?.name ?? it.catalog).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                let warm = it.rows.filter { $0.type == .warmup }.count
                if warm > 0 {
                    Text(verbatim: (warm == 1 ? "1 serie di riscaldamento" : "\(warm) serie di riscaldamento").tr).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: Theme.Space.s)
            VStack(alignment: .trailing, spacing: Theme.Space.xs) {
                Text(verbatim: Self.setsText(it)).font(Theme.Text.subhead.monospacedDigit()).foregroundStyle(Theme.textPrimary)
                if let n = it.superset {
                    Text(verbatim: "\("Superset".tr) \(n)").font(Theme.Text.micro).foregroundStyle(supersetColor(n))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Le serie di una voce in una riga: «3 × 6-8», «3 × 45 s», «2 × 40 m». Il riscaldamento non conta. Come `setsText` in web/src/lib/programs.ts.
    static func setsText(_ it: ProgramItem) -> String {
        let work = it.rows.filter { $0.type != .warmup }
        guard let first = work.first else { return "" }
        if let s = first.seconds { return "\(work.count) × \(s < 120 ? "\(s) s" : "\(Int((Double(s) / 60).rounded())) min")" }
        if let d = first.distance { return "\(work.count) × \(SessionNumber.format(d)) m" }
        let lo = work.map(\.repsMin).min() ?? 0, hi = work.map(\.repsMax).max() ?? 0
        return "\(work.count) × \(lo == hi ? "\(lo)" : "\(lo)-\(hi)")"
    }
}

/// I nomi di livello, obiettivo, attrezzatura e categoria (chiavi in italiano, tradotte da `Lang`).
enum ProgramNames {
    static let level = ["beginner": "Principiante", "intermediate": "Intermedio", "advanced": "Avanzato"]
    static let goal = ["strength": "Forza", "muscle": "Massa muscolare", "fitness": "Fitness"]
    static let equipment = ["gym": "Palestra", "dumbbell": "Solo manubri", "bodyweight": "Corpo libero", "band": "Elastici"]
    static let category = ["home": "A casa", "travel": "In viaggio", "dumbbell": "Solo manubri", "band": "Elastici", "bodyweight": "Corpo libero", "cardio": "Cardio", "gym": "In palestra"]
}

private struct ProgramTags: View {
    @Environment(AppSettings.self) private var settings
    let program: ReadyProgram

    var body: some View {
        let tags = [ProgramNames.goal[program.goal], ProgramNames.equipment[program.equipment],
                    program.daysPerWeek == 1 ? "1 giorno a settimana" : "\(program.daysPerWeek) giorni a settimana"].compactMap { $0 }
        ScrollView(.horizontal) {
            HStack(spacing: Theme.Space.xs) {
                tag((ProgramNames.level[program.level] ?? program.level).tr, settings.accentColor)
                ForEach(tags, id: \.self) { tag($0.tr, Theme.textSecondary) }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(verbatim: text).font(Theme.Text.micro).foregroundStyle(color)
            .padding(.horizontal, Theme.Space.s).padding(.vertical, Theme.Space.xs)
            .background(color.opacity(0.14), in: Capsule())
    }
}

/// Una fila di filtri: «Tutti» e un valore per volta.
private struct FilterRow: View {
    @Environment(AppSettings.self) private var settings
    let title: String
    let values: [String]
    let names: [String: String]
    @Binding var current: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title.tr).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
            ScrollView(.horizontal) {
                HStack(spacing: Theme.Space.s) {
                    chip("Tutti".tr, "")
                    ForEach(values, id: \.self) { chip((names[$0] ?? $0).tr, $0) }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func chip(_ text: String, _ value: String) -> some View {
        let on = current == value
        return Button { current = value; Haptics.tap() } label: {
            Text(verbatim: text).font(Theme.Text.footnote)
                .padding(.horizontal, Theme.Space.m)
                .frame(minHeight: 36)
                .background(on ? settings.accentColor.opacity(0.22) : Theme.card, in: Capsule())
                .overlay(Capsule().strokeBorder(on ? settings.accentColor.opacity(0.7) : Theme.stroke, lineWidth: 1))
                .foregroundStyle(on ? settings.accentColor : Theme.textSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
