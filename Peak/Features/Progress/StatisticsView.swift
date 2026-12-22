import SwiftUI
import SwiftData

/// Statistiche (HEVY fase 3), come `Statistics.svelte`: ultimi 7 giorni, serie per muscolo, dove va il lavoro (radar), mappa del corpo
/// per settimana, esercizi principali, progressi per esercizio e record recenti. Ogni scheda calcola il suo una volta per cambio dei
/// dati (`.task(id:)`) a partire dai riassunti di `StatisticsStore`, mai nel corpo della vista.
struct StatisticsView: View {
    @Environment(AppSettings.self) private var settings

    private let store = StatisticsStore.shared
    private let insights = Insights.shared

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                if store.digests.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Text("Ancora nessuna statistica").font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                            Text("Concludi il primo allenamento: qui vedrai le serie per muscolo, i progressi e come si distribuisce il lavoro.")
                                .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                        }
                    }
                } else {
                    let ds = store.digests, gen = store.generation
                    ReportLinks()
                    LastSevenDaysCard(digests: ds, generation: gen)
                    SetsPerMuscleCard(digests: ds, generation: gen)
                    WorkRadarCard(digests: ds, generation: gen)
                    WeekBodyMapCard(digests: ds, generation: gen)
                    TopExercisesCard(digests: ds, generation: gen)
                    ExerciseProgressCard(digests: ds, generation: gen)
                }
                recentRecords
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Statistiche")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// I massimali più recenti (stavano nella pagina Me).
    @ViewBuilder private var recentRecords: some View {
        let latest = insights.recentByExercise
        if !latest.isEmpty {
            StatsSection(title: "Record recenti") {
                GlassCard {
                    VStack(spacing: Theme.Space.m) {
                        ForEach(Array(latest.enumerated()), id: \.offset) { _, pair in
                            HStack(spacing: Theme.Space.m) {
                                Image(systemName: "trophy.fill").font(Theme.Text.footnote).foregroundStyle(Theme.gold)
                                    .frame(width: 34, height: 34)
                                    .background(RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous).fill(Theme.gold.opacity(0.14)))
                                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                    Text(pair.exercise.displayName).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    Text(Fmt.relativeDay(pair.record.date)).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                }
                                Spacer(minLength: Theme.Space.s)
                                Text(ExerciseText.max(pair.exercise, pair.record, unit: settings.unit(for: pair.exercise))).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Pezzi comuni

/// Un titolo di sezione sopra il suo contenuto.
struct StatsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionHeader(title: title)
            content
        }
    }
}

/// Il nome di un muscolo (id di `MuscleId`) e la sua tinta nella tavolozza categorica, nello stesso ordine del web.
enum MuscleStyle {
    static func name(_ id: String) -> String { (MuscleId(rawValue: id)?.title ?? id).tr }
    static func color(_ id: String) -> Color {
        let i = MuscleId.allCases.firstIndex { $0.rawValue == id } ?? 0
        return Theme.categorical[i % Theme.categorical.count]
    }
    /// «Petto 3,5, Spalle 1» per chi non vede la figura.
    static func text(_ sets: [String: Double]) -> String {
        sets.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { "\(name($0.key)) \(number($0.value))" }.joined(separator: ", ")
    }
    static func number(_ n: Double) -> String { n.formatted(.number.precision(.fractionLength(0...1))) }
}

/// La chiave di un calcolo di scheda (`.task(id:)`): i dati cambiati più le scelte dell'utente.
struct StatsKey: Hashable { var generation: Int; var a = 0; var b = 0 }

// MARK: - 3.2 Ultimi 7 giorni

struct LastSevenDaysCard: View {
    let digests: [Statistics.Digest]
    let generation: Int

    @Environment(AppSettings.self) private var settings
    @State private var week: Statistics.LastDays?

    private var today: String { Statistics.dayKey(Date()) }

    var body: some View {
        StatsSection(title: "Ultimi 7 giorni") {
            GlassCard {
                if let week {
                    let trained = week.days.filter { $0.workouts > 0 }.count
                    let sets = week.days.reduce(0) { $0 + $1.sets }
                    VStack(spacing: Theme.Space.m) {
                        HStack(spacing: Theme.Space.xs) {
                            ForEach(week.days, id: \.day) { d in
                                VStack(spacing: Theme.Space.xs) {
                                    Text(Statistics.localDate(d.day).formatted(.dateTime.weekday(.narrow))).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                                    ZStack {
                                        Circle().fill(d.workouts > 0 ? settings.accentColor : Theme.cardStrong)
                                        if d.workouts > 0 { Image(systemName: "checkmark").font(Theme.Text.caption).foregroundStyle(Theme.bg) }
                                    }
                                    .frame(width: 32, height: 32)
                                    .overlay(Circle().strokeBorder(d.day == today ? (d.workouts > 0 ? settings.accentColor : Theme.textTertiary) : .clear, lineWidth: 2).padding(-Theme.Space.xs))
                                }
                                .frame(maxWidth: .infinity)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("\(Statistics.localDate(d.day).formatted(.dateTime.weekday(.wide).day().month(.wide))): \((d.workouts > 0 ? (d.workouts == 1 ? "1 allenamento" : "\(d.workouts) allenamenti") : "riposo").tr)")
                            }
                        }
                        Text("\((trained == 1 ? "1 giorno di allenamento" : "\(trained) giorni di allenamento").tr) · \((sets == 1 ? "1 serie" : "\(sets) serie").tr)")
                            .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                        BodyMapView(sets: week.muscles, tint: settings.accentColor,
                                    label: "\("Muscoli allenati negli ultimi 7 giorni".tr): \(week.muscles.isEmpty ? "nessuno".tr : MuscleStyle.text(week.muscles))")
                    }
                } else {
                    Color.clear.frame(height: 120)
                }
            }
        }
        .task(id: generation) { week = Statistics.lastDays(digests, today: today) }
    }
}

// MARK: - 3.4 Radar

struct WorkRadarCard: View {
    let digests: [Statistics.Digest]
    let generation: Int

    @Environment(AppSettings.self) private var settings
    @State private var days = 30
    @State private var cmp: Statistics.PeriodComparison?

    private let spans: [(days: Int, title: String)] = [(7, "7 giorni"), (30, "30 giorni"), (90, "3 mesi"), (365, "1 anno")]

    private func signed(_ n: Double, _ f: (Double) -> String) -> String { DeltaTile.signed(n, f) }

    var body: some View {
        StatsSection(title: "Dove va il lavoro") {
            GlassCard {
                VStack(spacing: Theme.Space.m) {
                    Picker("Periodo", selection: $days) { ForEach(spans, id: \.days) { Text($0.title).tag($0.days) } }.pickerStyle(.segmented)
                    if let cmp {
                        let groups = MuscleGroup.allCases
                        RadarChart(axes: groups.map { $0.title.tr }, current: groups.map { cmp.current.groups[$0.rawValue] ?? 0 },
                                   previous: groups.map { cmp.previous.groups[$0.rawValue] ?? 0 }, colors: groups.map(\.tint), tint: settings.accentColor,
                                   summary: groups.map { "\($0.title.tr): \(MuscleStyle.number(cmp.current.groups[$0.rawValue] ?? 0)) \("contro".tr) \(MuscleStyle.number(cmp.previous.groups[$0.rawValue] ?? 0))" }.joined(separator: "; "))
                        HStack(spacing: Theme.Space.l) {
                            legend(settings.accentColor, "Periodo attuale", dashed: false)
                            legend(Theme.textTertiary, "Precedente", dashed: true)
                        }
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())], spacing: Theme.Space.s) {
                            tile("Allenamenti", String(cmp.current.workouts), Double(cmp.delta.workouts), signed(Double(cmp.delta.workouts)) { String(Int($0)) })
                            tile("Durata", Fmt.duration(Double(cmp.current.seconds)), Double(cmp.delta.seconds), signed(Double(cmp.delta.seconds)) { Fmt.duration($0) })
                            tile("Volume", Fmt.volume(cmp.current.volume, unit: settings.unit), cmp.delta.volume, signed(cmp.delta.volume) { Fmt.volume($0, unit: settings.unit) })
                            tile("Serie", String(cmp.current.sets), Double(cmp.delta.sets), signed(Double(cmp.delta.sets)) { String(Int($0)) })
                        }
                    }
                }
            }
        }
        .task(id: StatsKey(generation: generation, a: days)) {
            let ds = digests, d = days, today = Statistics.dayKey(Date())
            cmp = await Task.detached(priority: .userInitiated) { Statistics.comparePeriods(ds, days: d, today: today, groupIds: MuscleGroup.allCases.map(\.rawValue)) }.value
        }
    }

    private func legend(_ color: Color, _ title: String, dashed: Bool) -> some View {
        HStack(spacing: Theme.Space.s) {
            Capsule().fill(dashed ? Color.clear : color).frame(width: 18, height: 3)
                .overlay(dashed ? Capsule().strokeBorder(color, style: StrokeStyle(lineWidth: 2, dash: [3, 2])) : nil)
            Text(title).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
        }
    }

    private func tile(_ name: String, _ value: String, _ delta: Double, _ diff: String) -> some View { DeltaTile(name: name, value: value, delta: delta, diff: diff) }
}

/// Un numero con la differenza dal periodo prima (in verde se è salito): «Dove va il lavoro» e il report del mese.
struct DeltaTile: View {
    let name: String
    let value: String
    let delta: Double
    let diff: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(name.tr).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            Text(verbatim: value).font(Theme.Text.title).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: diff).font(Theme.Text.caption).foregroundStyle(delta > 0 ? Theme.positive : Theme.textTertiary)
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(Theme.stroke))
        .accessibilityElement(children: .combine)
    }

    /// «+3», «−1 h», «0».
    static func signed(_ n: Double, _ f: (Double) -> String) -> String { n > 0 ? "+\(f(n))" : (n < 0 ? "−\(f(-n))" : f(0)) }
}

// MARK: - 3.5 Mappa del corpo per settimana

struct WeekBodyMapCard: View {
    let digests: [Statistics.Digest]
    let generation: Int

    @Environment(AppSettings.self) private var settings
    @State private var weeksBack = 0
    @State private var sets: [String: Double] = [:]
    @State private var maxBack = 0

    private var week: String { Statistics.addDays(Statistics.startOfWeek(Statistics.dayKey(Date())), -7 * weeksBack) }

    var body: some View {
        StatsSection(title: "Mappa del corpo") {
            GlassCard {
                VStack(spacing: Theme.Space.m) {
                    HStack {
                        Button { weeksBack += 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                            .disabled(weeksBack >= maxBack).accessibilityLabel("Settimana precedente")
                        Spacer()
                        VStack(spacing: Theme.Space.xs) {
                            Text(weeksBack == 0 ? "Questa settimana".tr : "Settimana dal \(Fmt.shortDate(Statistics.localDate(week)))".tr).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                            if weeksBack > 0 { Text(weeksBack == 1 ? "1 settimana fa" : "\(weeksBack) settimane fa").font(Theme.Text.micro).foregroundStyle(Theme.textTertiary) }
                        }
                        .accessibilityElement(children: .combine)
                        Spacer()
                        Button { weeksBack -= 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                            .disabled(weeksBack <= 0).accessibilityLabel("Settimana successiva")
                    }
                    .foregroundStyle(settings.accentColor)
                    BodyMapView(sets: sets, tint: settings.accentColor,
                                label: "\("Muscoli allenati in questa settimana".tr): \(sets.isEmpty ? "nessuno".tr : MuscleStyle.text(sets))")
                    if sets.isEmpty {
                        Text("Nessuna serie in questa settimana.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                    } else {
                        VStack(spacing: Theme.Space.s) {
                            ForEach(sets.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }, id: \.key) { id, n in
                                HStack(spacing: Theme.Space.s) {
                                    Circle().fill(MuscleStyle.color(id)).frame(width: 10, height: 10)
                                    Text(MuscleStyle.name(id)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    Spacer(minLength: Theme.Space.s)
                                    Text(n == 1 ? "1 serie" : "\(MuscleStyle.number(n)) serie").font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
            }
        }
        .task(id: StatsKey(generation: generation, a: weeksBack)) {
            let ds = digests, w = week
            let today = Statistics.startOfWeek(Statistics.dayKey(Date()))
            let oldest = ds.map(\.day).min() ?? today
            maxBack = Statistics.daysBetween(Statistics.startOfWeek(oldest), today) / 7
            sets = Statistics.weekMuscles(ds, week: w)
        }
    }
}

// MARK: - 3.6 Esercizi principali

struct TopExercisesCard: View {
    let digests: [Statistics.Digest]
    let generation: Int

    @Query private var exercises: [Exercise]
    @Environment(AppSettings.self) private var settings
    /// nil = sempre
    @State private var days: Int? = 30
    @State private var top: [Statistics.TopExercise] = []

    private var byId: [String: Exercise] { Dictionary(exercises.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { a, _ in a }) }

    var body: some View {
        StatsSection(title: "Esercizi principali") {
            GlassCard {
                VStack(spacing: Theme.Space.m) {
                    Picker("Periodo", selection: $days) {
                        Text("30 giorni").tag(Optional(30))
                        Text("3 mesi").tag(Optional(90))
                        Text("Sempre").tag(Optional<Int>.none)
                    }
                    .pickerStyle(.segmented)
                    let known = byId
                    let rows = top.compactMap { t in known[t.exercise].map { (ex: $0, count: t.workouts) } }.prefix(5)
                    if rows.isEmpty {
                        Text("Nessun esercizio in questo periodo.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                    } else {
                        ForEach(Array(rows), id: \.ex.uuid) { row in
                            NavigationLink { ExerciseDetailView(exercise: row.ex) } label: {
                                HStack(spacing: Theme.Space.m) {
                                    ExerciseThumbnail(exercise: row.ex, size: 36)
                                    Text(row.ex.displayName).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    Spacer(minLength: Theme.Space.s)
                                    Text(row.count == 1 ? "1 volta" : "\(row.count) volte").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                                    Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .task(id: StatsKey(generation: generation, a: days ?? 0)) {
            let ds = digests, d = days, today = Statistics.dayKey(Date())
            top = await Task.detached(priority: .userInitiated) { Statistics.topExercises(ds, days: d, limit: 20, today: today) }.value
        }
    }
}

// MARK: - 3.7 Progressi per esercizio

struct ExerciseProgressCard: View {
    let digests: [Statistics.Digest]
    let generation: Int

    @Query private var exercises: [Exercise]
    @Environment(AppSettings.self) private var settings
    @State private var rows: [Statistics.ExerciseProgress] = []
    @State private var showAll = false

    private var byId: [String: Exercise] { Dictionary(exercises.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { a, _ in a }) }

    var body: some View {
        StatsSection(title: "Progressi per esercizio") {
            GlassCard {
                let known = byId
                let all = rows.compactMap { p in known[p.exercise].map { (ex: $0, p: p) } }
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    if all.isEmpty {
                        Text("Nessun esercizio nelle ultime 12 settimane.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else {
                        Text("Ultime 4 settimane contro le 8 prima.").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                        ForEach(Array((showAll ? all : Array(all.prefix(6))).enumerated()), id: \.element.ex.uuid) { _, row in
                            NavigationLink { ExerciseDetailView(exercise: row.ex) } label: {
                                HStack(spacing: Theme.Space.m) {
                                    Text(row.ex.displayName).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    Spacer(minLength: Theme.Space.s)
                                    Sparkline(points: row.p.points, tint: settings.accentColor)
                                    badge(row.p.label)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(row.ex.displayName)\(row.p.label.map { ", " + ($0 == .growing ? "in crescita" : "stabile").tr } ?? "")")
                        }
                        if all.count > 6 {
                            Button { showAll.toggle() } label: {
                                Text(showAll ? "Mostra meno" : "Mostra tutti (\(all.count))").font(Theme.Text.subhead).foregroundStyle(Theme.textSecondary)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .task(id: generation) {
            let ds = digests, today = Statistics.dayKey(Date())
            rows = await Task.detached(priority: .userInitiated) { Statistics.exerciseProgress(ds, today: today) }.value
        }
    }

    private func badge(_ label: Statistics.ExerciseProgress.Label?) -> some View {
        Text(label == .growing ? "In crescita" : (label == .steady ? "Stabile" : " "))
            .font(Theme.Text.micro)
            .foregroundStyle(label == .growing ? Theme.positive : Theme.textSecondary)
            .padding(.horizontal, Theme.Space.s).padding(.vertical, Theme.Space.xs)
            .background(Capsule().fill(label == nil ? Color.clear : Theme.card))
            .frame(minWidth: 78)
    }
}
