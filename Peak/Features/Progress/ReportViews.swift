import SwiftUI
import SwiftData

/// Report del mese, riepilogo dell'anno e il loro avviso in «Allenamento» (HEVY 7.4, 7.5). Come `MonthReport.svelte`, `YearReview.svelte` e
/// `ReportNotice.svelte`; i numeri vengono tutti da `Reports` sopra i riassunti di `StatisticsStore`.

/// I record per i report: manuali e automatici (le serie segnate), solo la linea a due braccia. Come `recordsByExercise` del web.
@MainActor
enum ReportRecords {
    static func all(_ exercises: [Exercise]) -> [Reports.Record] {
        exercises.flatMap { e -> [Reports.Record] in
            let id = e.uuid.uuidString
            func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }
            let manual = e.twoArmRecords.map {
                Reports.Record(uuid: $0.uuid.uuidString, exercise: id, date: ms($0.date), weight: $0.weight, reps: $0.reps, seconds: $0.seconds, distance: $0.distance, day: Statistics.dayKey($0.date))
            }
            let auto = e.setList.filter { $0.isPersonalRecord && !$0.isOneLimbLine }.map {
                Reports.Record(uuid: $0.uuid.uuidString, exercise: id, date: ms($0.createdAt), weight: $0.weight, reps: $0.reps, seconds: $0.seconds, distance: $0.distance, day: Statistics.dayKey($0.createdAt))
            }
            return manual + auto
        }
    }

    static func text(_ r: Reports.Record, _ ex: Exercise, _ settings: AppSettings) -> String {
        ExerciseText.set(ex, weight: r.weight, reps: r.reps, seconds: r.seconds, distance: r.distance, singleArm: false, unit: settings.unit(for: ex))
    }
}

private enum MonthText {
    static func date(_ month: String) -> Date { Statistics.localDate(month + "-01") }
    /// «Novembre 2026».
    static func long(_ month: String) -> String { date(month).formatted(.dateTime.month(.wide).year()).localizedCapitalized }
    /// «novembre».
    static func name(_ month: String) -> String { date(month).formatted(.dateTime.month(.wide)) }
}

/// Dodici barre, una per mese; quella scelta (o, senza scelta, ogni mese con un valore) nel colore dell'accento.
private struct MonthBars: View {
    @Environment(AppSettings.self) private var settings
    let months: [(month: String, value: Double)]
    var selected: String?
    let format: (Double) -> String
    var onPick: ((String) -> Void)?

    var body: some View {
        let top = max(1, months.map(\.value).max() ?? 1)
        HStack(alignment: .bottom, spacing: Theme.Space.xs) {
            ForEach(months, id: \.month) { m in
                let on = selected.map { $0 == m.month } ?? (m.value > 0)
                Button { onPick?(m.month) } label: {
                    VStack(spacing: Theme.Space.xs) {
                        Spacer(minLength: 0)
                        Capsule().fill(on ? settings.accentColor : Theme.cardStrong)
                            .frame(height: m.value > 0 ? max(8, 110 * m.value / top) : 6)
                        Text(verbatim: MonthText.date(m.month).formatted(.dateTime.month(.narrow))).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(onPick == nil)
                .accessibilityLabel(Text(verbatim: "\(MonthText.long(m.month)): \(format(m.value))"))
                .accessibilityAddTraits(on && selected != nil ? .isSelected : [])
            }
        }
        .frame(height: 140)
    }
}

/// Una riga «muscolo, barra, serie» nei colori della tavolozza.
private struct MuscleRow: View {
    let id: String
    let sets: Double
    let top: Double

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            Circle().fill(MuscleStyle.color(id)).frame(width: 10, height: 10)
            Text(verbatim: MuscleStyle.name(id)).font(Theme.Text.subhead).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            ProgressView(value: sets, total: top).tint(MuscleStyle.color(id)).frame(maxWidth: .infinity).accessibilityHidden(true)
            Text(verbatim: MuscleStyle.number(sets)).font(Theme.Text.subhead.monospacedDigit()).frame(minWidth: 32, alignment: .trailing)
        }
        .foregroundStyle(Theme.textPrimary)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 7.4 Report del mese

struct MonthReportView: View {
    @Environment(AppSettings.self) private var settings
    @Query private var exercises: [Exercise]
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.date) private var finished: [Workout]

    private let store = StatisticsStore.shared
    private let today = Statistics.dayKey(Date())

    private enum Metric: String, CaseIterable, Identifiable {
        case workouts = "Allenamenti", seconds = "Durata", volume = "Volume", sets = "Serie"
        var id: String { rawValue }
    }

    @State private var month: String
    @State private var metric = Metric.workouts
    @State private var report: Reports.Month?
    @State private var opened: Workout?
    @State private var sharing: ShareCard?

    /// Di base il mese appena finito se ha allenamenti, altrimenti questo.
    init(month asked: String? = nil) {
        let today = Statistics.dayKey(Date()), thisMonth = Reports.month(of: today)
        let valid = asked.map { $0.range(of: #"^\d{4}-(0[1-9]|1[0-2])$"#, options: .regularExpression) != nil && $0 <= thisMonth } ?? false
        let prev = Reports.addMonths(thisMonth, -1)
        _month = State(initialValue: valid ? asked! : (StatisticsStore.shared.digests.contains { Reports.month(of: $0.day) == prev } ? prev : thisMonth))
    }

    private var range: (first: String, last: String)? { Reports.months(store.digests, today: today) }
    private var byId: [String: Exercise] { Dictionary(exercises.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { a, _ in a }) }
    private var prevName: String { MonthText.name(Reports.addMonths(month, -1)) }

    private func value(_ b: Reports.MonthBar) -> Double {
        switch metric {
        case .workouts: Double(b.workouts)
        case .seconds: Double(b.seconds)
        case .volume: b.volume
        case .sets: Double(b.sets)
        }
    }

    private func format(_ n: Double) -> String {
        switch metric {
        case .workouts: "\(Int(n.rounded()))"
        case .seconds: Fmt.duration(n)
        case .volume: Fmt.volume(n, unit: settings.unit)
        case .sets: MuscleStyle.number(n)
        }
    }

    private func tiles(_ c: Statistics.PeriodComparison) -> [(name: String, value: String, delta: Double, diff: String)] {
        let v = { (n: Double) in Fmt.volume(n, unit: settings.unit) }
        return [
            ("Allenamenti", "\(c.current.workouts)", Double(c.delta.workouts), DeltaTile.signed(Double(c.delta.workouts)) { "\(Int($0))" }),
            ("Durata", Fmt.duration(Double(c.current.seconds)), Double(c.delta.seconds), DeltaTile.signed(Double(c.delta.seconds)) { Fmt.duration($0) }),
            ("Volume", v(c.current.volume), c.delta.volume, DeltaTile.signed(c.delta.volume, v)),
            ("Serie", "\(c.current.sets)", Double(c.delta.sets), DeltaTile.signed(Double(c.delta.sets)) { "\(Int($0))" })
        ]
    }

    private func shareCard(_ r: Reports.Month) -> ShareCard {
        let known = byId
        return ShareCard(
            title: MonthText.long(month), subtitle: "Il mio mese".tr,
            stats: tiles(r.compare).map { .init(value: $0.value, label: $0.name.tr, note: r.compare.previous.workouts > 0 ? "\($0.diff) su \(prevName)".tr : nil) },
            listTitle: "Esercizi principali".tr,
            list: r.exercises.compactMap { x in known[x.exercise].map { .init(label: $0.displayName, value: (x.workouts == 1 ? "1 volta" : "\(x.workouts) volte").tr) } }.prefix(3).map { $0 },
            bars: { let top = Double(max(1, r.bars.map(\.workouts).max() ?? 1)); return r.bars.map { (Double($0.workouts) / top, $0.month == month) } }()
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                if let range { content(range) } else { emptyState }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Report del mese")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let report, report.compare.current.workouts > 0 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sharing = shareCard(report) } label: { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Condividi")
                }
            }
        }
        .navigationDestination(item: $opened) { WorkoutDestination(workout: $0) }
        .sheet(item: $sharing) { ShareImageSheet(card: $0) }
        // aprire il report di un mese lo segna come visto: l'avviso in «Allenamento» non torna
        .onChange(of: month, initial: true) { settings.markReport(Reports.noticeKey(month: month)) }
        .task(id: StatsKey(generation: store.generation, a: (Int(month.prefix(4)) ?? 0) * 12 + (Int(month.suffix(2)) ?? 0))) {
            let ds = store.digests, records = ReportRecords.all(exercises), m = month, t = today
            report = await Task.detached(priority: .userInitiated) { Reports.month(ds, records, m, today: t) }.value
        }
    }

    private var emptyState: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Ancora nessun report").font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                Text("Concludi il primo allenamento: a fine mese qui troverai i numeri del mese.").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    @ViewBuilder private func content(_ range: (first: String, last: String)) -> some View {
        HStack {
            Button { month = Reports.addMonths(month, -1) } label: { Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44) }
                .disabled(month <= range.first).accessibilityLabel("Mese precedente")
            Spacer()
            VStack(spacing: Theme.Space.xs) {
                Text(verbatim: MonthText.long(month)).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                if report?.partial == true { Text("Mese in corso").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary) }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button { month = Reports.addMonths(month, 1) } label: { Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44) }
                .disabled(month >= Reports.month(of: today)).accessibilityLabel("Mese successivo")
        }
        .tint(settings.accentColor)

        if let r = report {
            StatsSection(title: "Ultimi 12 mesi") {
                GlassCard {
                    VStack(spacing: Theme.Space.m) {
                        Picker("Cosa mostrare", selection: $metric) { ForEach(Metric.allCases) { Text($0.rawValue.tr).tag($0) } }.pickerStyle(.segmented)
                        MonthBars(months: r.bars.map { ($0.month, value($0)) }, selected: month, format: format) { month = $0 }
                    }
                }
            }
            if r.compare.current.workouts == 0 {
                GlassCard {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text(verbatim: "Nessun allenamento in \(MonthText.long(month))".tr).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                        Text("Scegli un altro mese, o tocca una barra.").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                    }
                }
            } else {
                details(r)
            }
        }
    }

    @ViewBuilder private func details(_ r: Reports.Month) -> some View {
        let known = byId
        let cmp = r.compare
        StatsSection(title: "Il mese in numeri") {
            GlassCard {
                VStack(spacing: Theme.Space.m) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())], spacing: Theme.Space.s) {
                        ForEach(tiles(cmp), id: \.name) { DeltaTile(name: $0.name, value: $0.value, delta: $0.delta, diff: $0.diff) }
                    }
                    Text(verbatim: cmp.previous.workouts > 0 ? "La differenza è con \(prevName).".tr : "Il mese prima non hai fatto allenamenti.".tr)
                        .font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                }
            }
        }
        StatsSection(title: "Record") {
            GlassCard {
                let recs = r.records.reversed().compactMap { x in known[x.exercise].map { (record: x, ex: $0) } }
                if recs.isEmpty {
                    Text("Nessun record questo mese.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: Theme.Space.m) {
                        ForEach(recs, id: \.record.uuid) { x in
                            NavigationLink { ExerciseDetailView(exercise: x.ex) } label: {
                                HStack(spacing: Theme.Space.m) {
                                    Image(systemName: "trophy.fill").font(Theme.Text.footnote).foregroundStyle(Theme.gold)
                                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                        Text(verbatim: x.ex.displayName).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                        Text(verbatim: Statistics.localDate(x.record.day).formatted(.dateTime.day().month(.abbreviated))).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                    }
                                    Spacer(minLength: Theme.Space.s)
                                    Text(verbatim: ReportRecords.text(x.record, x.ex, settings)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        StatsSection(title: "Calendario") {
            GlassCard {
                VStack(spacing: Theme.Space.m) {
                    let inMonth = finished.filter { Reports.month(of: Statistics.dayKey($0.date)) == month }
                    let byDay = Dictionary(grouping: inMonth) { Statistics.dayKey($0.date) }
                    MonthGridView(year: Int(month.prefix(4)) ?? 0, month: Int(month.suffix(2)) ?? 1, first: settings.weekStart,
                                  names: byDay.mapValues { $0.map(\.calendarName) }, today: today) { opened = byDay[$0]?.first }
                    Text(verbatim: (r.days.count == 1 ? "1 giorno di allenamento" : "\(r.days.count) giorni di allenamento").tr)
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        StatsSection(title: "Dove è andato il lavoro") {
            GlassCard {
                VStack(spacing: Theme.Space.m) {
                    let groups = MuscleGroup.allCases
                    RadarChart(axes: groups.map { $0.title.tr }, current: groups.map { cmp.current.groups[$0.rawValue] ?? 0 },
                               previous: groups.map { cmp.previous.groups[$0.rawValue] ?? 0 }, colors: groups.map(\.tint), tint: settings.accentColor,
                               summary: groups.map { "\($0.title.tr): \(MuscleStyle.number(cmp.current.groups[$0.rawValue] ?? 0)) \("contro".tr) \(MuscleStyle.number(cmp.previous.groups[$0.rawValue] ?? 0))" }.joined(separator: "; "))
                    Text(verbatim: "\(MonthText.name(month)) · \("contro".tr) \(prevName)").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        StatsSection(title: "Serie per muscolo") {
            GlassCard {
                let list = r.muscles.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
                if list.isEmpty {
                    Text("Nessuna serie in questo mese.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: Theme.Space.s) {
                        ForEach(list, id: \.key) { MuscleRow(id: $0.key, sets: $0.value, top: max(1, list[0].value)) }
                    }
                }
            }
        }
        StatsSection(title: "Esercizi principali") {
            GlassCard {
                let top = r.exercises.compactMap { x in known[x.exercise].map { (ex: $0, count: x.workouts) } }
                if top.isEmpty {
                    Text("Nessun esercizio in questo mese.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
                } else {
                    VStack(spacing: Theme.Space.m) {
                        ForEach(top, id: \.ex.uuid) { row in
                            NavigationLink { ExerciseDetailView(exercise: row.ex) } label: {
                                HStack(spacing: Theme.Space.m) {
                                    ExerciseThumbnail(exercise: row.ex, size: 36)
                                    Text(verbatim: row.ex.displayName).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    Spacer(minLength: Theme.Space.s)
                                    Text(verbatim: (row.count == 1 ? "1 volta" : "\(row.count) volte").tr).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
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
        Button { sharing = shareCard(r) } label: { Label("Condividi il report", systemImage: "square.and.arrow.up") }
            .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
    }
}

// MARK: - 7.5 Il tuo anno

/// Schede a tutto schermo da sfogliare (trascinando, o toccando a sinistra e a destra); ognuna si salva come immagine.
struct YearReviewView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var exercises: [Exercise]
    let year: Int

    private let store = StatisticsStore.shared
    @State private var report: Reports.Year?
    @State private var at = 0
    @State private var sharing: ShareCard?

    private enum Kind: Hashable { case intro, totals, days, best, muscles, exercises, records }

    private var byId: [String: Exercise] { Dictionary(exercises.map { ($0.uuid.uuidString, $0) }, uniquingKeysWith: { a, _ in a }) }
    private func dayLong(_ day: String) -> String { Statistics.localDate(day).formatted(.dateTime.day().month(.wide)) }
    private func weekShort(_ day: String) -> String { Statistics.localDate(day).formatted(.dateTime.day().month(.abbreviated)) }

    private struct Facts {
        var top: [(ex: Exercise, count: Int)]
        var recs: [(id: String, name: String, text: String)]
        var muscles: [(id: String, sets: Double)]
        var best: Reports.MonthBar?
        var kinds: [Kind]
    }

    private func facts(_ r: Reports.Year) -> Facts {
        let known = byId
        let top = r.exercises.compactMap { x in known[x.exercise].map { (ex: $0, count: x.workouts) } }
        let recs = r.records.reversed().compactMap { x in known[x.exercise].map { (id: x.uuid, name: $0.displayName, text: ReportRecords.text(x, $0, settings)) } }.prefix(6)
        let muscles = r.muscles.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(6).map { (id: $0.key, sets: $0.value) }
        let kinds: [Kind] = [.intro, .totals, .days, .best, .muscles] + (top.isEmpty ? [] : [.exercises]) + (recs.isEmpty ? [] : [.records])
        return Facts(top: top, recs: Array(recs), muscles: muscles, best: r.months.first { $0.month == r.bestMonth }, kinds: kinds)
    }

    private func range(_ r: Reports.Year) -> String {
        guard let first = r.first, let last = r.last else { return "" }
        return "\(dayLong(first.day)) – \(dayLong(last.day))"
    }

    private func streakText(_ r: Reports.Year) -> String {
        guard let s = r.streak, s.weeks > 1 else { return "" }
        return "\(weekShort(s.from)) – \(weekShort(s.to))"
    }

    private func bars(_ r: Reports.Year, mark: String?) -> [(value: Double, on: Bool)] {
        let top = Double(max(1, r.months.map(\.workouts).max() ?? 1))
        return r.months.map { b in
            let on = mark.map { $0 == b.month } ?? (b.workouts > 0)
            return (Double(b.workouts) / top, on)
        }
    }

    private func card(_ kind: Kind, _ r: Reports.Year, _ f: Facts) -> ShareCard {
        let title = "Il mio \(year)".tr
        switch kind {
        case .intro: return ShareCard(title: title, subtitle: range(r), stats: [.init(value: "\(r.totals.workouts)", label: "Allenamenti".tr)])
        case .totals:
            return ShareCard(title: title, stats: [.init(value: "\(r.totals.workouts)", label: "Allenamenti".tr), .init(value: Fmt.duration(Double(r.totals.seconds)), label: "Durata".tr),
                                                   .init(value: Fmt.volume(r.totals.volume, unit: settings.unit), label: "Volume".tr), .init(value: MuscleStyle.number(Double(r.totals.sets)), label: "Serie".tr)])
        case .days:
            return ShareCard(title: "Costanza".tr, subtitle: "\(year)", stats: [.init(value: "\(r.trainedDays)", label: "Giorni di allenamento".tr),
                             .init(value: "\(r.streak?.weeks ?? 0)", label: "Settimane di fila".tr, note: streakText(r).isEmpty ? nil : streakText(r))], bars: bars(r, mark: nil))
        case .best:
            return ShareCard(title: r.bestMonth.map(MonthText.name)?.localizedCapitalized ?? "", subtitle: "Il mio mese migliore".tr,
                             stats: f.best.map { [.init(value: "\($0.workouts)", label: "Allenamenti".tr), .init(value: Fmt.volume($0.volume, unit: settings.unit), label: "Volume".tr)] } ?? [],
                             bars: bars(r, mark: r.bestMonth))
        case .muscles:
            return ShareCard(title: "Dove è andato il lavoro".tr, subtitle: "\(year)", listTitle: "Serie per muscolo".tr, list: f.muscles.map { .init(label: MuscleStyle.name($0.id), value: MuscleStyle.number($0.sets)) })
        case .exercises:
            return ShareCard(title: "Esercizi principali".tr, subtitle: "\(year)", list: f.top.map { .init(label: $0.ex.displayName, value: ($0.count == 1 ? "1 volta" : "\($0.count) volte").tr) })
        case .records:
            return ShareCard(title: "Record".tr, subtitle: "\(year)", list: f.recs.map { .init(label: $0.name, value: $0.text) })
        }
    }

    var body: some View {
        Group {
            if let r = report {
                if Reports.yearAvailable(store.digests, year, today: Statistics.dayKey(Date())) { review(r, facts(r)) } else { unavailable }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .screenBackground(settings.accentColor)
        .sheet(item: $sharing) { ShareImageSheet(card: $0) }
        .task(id: store.generation) {
            let ds = store.digests, records = ReportRecords.all(exercises), y = year, t = Statistics.dayKey(Date())
            report = await Task.detached(priority: .userInitiated) { Reports.year(ds, records, y, today: t) }.value
            // aprire il riepilogo lo segna come visto: l'avviso in «Allenamento» non torna
            if Reports.yearAvailable(ds, y, today: t) { settings.markReport(Reports.noticeKey(year: y)) }
        }
    }

    private var closeButton: some View {
        Button { dismiss() } label: { Image(systemName: "xmark").font(Theme.Text.headline).frame(minWidth: 44, minHeight: 44) }
            .foregroundStyle(Theme.textPrimary).accessibilityLabel("Chiudi")
    }

    private var unavailable: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack { Spacer(); closeButton }
            Spacer()
            Text(verbatim: "Il riepilogo del \(year) non c'è ancora".tr).font(Theme.Text.title).foregroundStyle(Theme.textPrimary)
            Text(verbatim: "Serve almeno \(Reports.yearMinWorkouts) allenamenti nell'anno; il riepilogo dell'anno in corso arriva a dicembre.".tr)
                .font(Theme.Text.body).foregroundStyle(Theme.textSecondary)
            Spacer()
        }
        .padding(Theme.Space.l)
    }

    private func review(_ r: Reports.Year, _ f: Facts) -> some View {
        let count = f.kinds.count
        return VStack(spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.xs) {
                ForEach(0..<count, id: \.self) { i in Capsule().fill(i <= at ? settings.accentColor : Theme.cardStrong).frame(height: Theme.Space.xs) }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: at)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: "Scheda \(at + 1) di \(count)".tr))
            HStack {
                Text(verbatim: "Il tuo \(year)".tr).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                Spacer()
                closeButton
            }
            GeometryReader { geo in
                TabView(selection: $at) {
                    ForEach(Array(f.kinds.enumerated()), id: \.offset) { i, kind in
                        ScrollView { page(kind, r, f).frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .leading) }
                            .scrollBounceBehavior(.basedOnSize)
                            .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                // tocco a sinistra = indietro, altrove = avanti
                .onTapGesture { p in
                    let next = at + (p.x < geo.size.width / 3 ? -1 : 1)
                    if next >= 0, next < count { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { at = next } }
                }
            }
            Button { sharing = card(f.kinds[min(at, count - 1)], r, f) } label: { Label("Salva come immagine", systemImage: "square.and.arrow.up") }
                .buttonStyle(SecondaryButtonStyle())
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
    }

    private func kicker(_ text: String) -> some View {
        Text(verbatim: text.tr.uppercased()).font(Theme.Text.footnote.weight(.heavy)).tracking(1).foregroundStyle(settings.accentColor)
    }

    @ViewBuilder private func page(_ kind: Kind, _ r: Reports.Year, _ f: Facts) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Spacer(minLength: 0)
            switch kind {
            case .intro:
                kicker("Il tuo anno in allenamento")
                Text(verbatim: "\(year)").font(Theme.display(88)).foregroundStyle(Theme.textPrimary)
                Text(verbatim: (r.totals.workouts == 1 ? "1 allenamento" : "\(r.totals.workouts) allenamenti").tr).font(Theme.Text.title).foregroundStyle(Theme.textPrimary)
                Text(verbatim: range(r)).font(Theme.Text.body).foregroundStyle(Theme.textSecondary)
            case .totals:
                kicker("In tutto")
                ForEach(Array(card(.totals, r, f).stats.enumerated()), id: \.offset) { _, s in
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text(verbatim: s.value).font(Theme.display(40)).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
                        Text(verbatim: s.label).font(Theme.Text.subhead).foregroundStyle(Theme.textSecondary)
                    }
                    .padding(Theme.Space.l)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.card))
                    .accessibilityElement(children: .combine)
                }
            case .days:
                kicker("Costanza")
                Text(verbatim: "\(r.trainedDays)").font(Theme.display(88)).foregroundStyle(Theme.textPrimary)
                Text(verbatim: (r.trainedDays == 1 ? "giorno di allenamento" : "giorni di allenamento").tr).font(Theme.Text.title).foregroundStyle(Theme.textPrimary)
                if let s = r.streak {
                    let longest = (s.weeks == 1 ? "Al massimo 1 settimana di fila" : "Al massimo \(s.weeks) settimane di fila").tr
                    Text(verbatim: streakText(r).isEmpty ? longest : "\(longest), \(streakText(r))").font(Theme.Text.body).foregroundStyle(Theme.textSecondary)
                }
                MonthBars(months: r.months.map { ($0.month, Double($0.workouts)) }, format: { "\(Int($0))" })
            case .best:
                kicker("Il mese migliore")
                Text(verbatim: r.bestMonth.map(MonthText.name)?.localizedCapitalized ?? "").font(Theme.display(52)).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
                if let b = f.best {
                    Text(verbatim: (b.workouts == 1 ? "1 allenamento" : "\(b.workouts) allenamenti").tr).font(Theme.Text.title).foregroundStyle(Theme.textPrimary)
                    Text(verbatim: "\(Fmt.volume(b.volume, unit: settings.unit)) · \(Fmt.duration(Double(b.seconds)))").font(Theme.Text.body).foregroundStyle(Theme.textSecondary)
                }
                MonthBars(months: r.months.map { ($0.month, Double($0.workouts)) }, selected: r.bestMonth ?? "", format: { "\(Int($0))" })
            case .muscles:
                kicker("Dove è andato il lavoro")
                let groups = MuscleGroup.allCases
                RadarChart(axes: groups.map { $0.title.tr }, current: groups.map { r.groups[$0.rawValue] ?? 0 }, colors: groups.map(\.tint), tint: settings.accentColor,
                           summary: groups.map { "\($0.title.tr): \(MuscleStyle.number(r.groups[$0.rawValue] ?? 0))" }.joined(separator: "; "))
                ForEach(f.muscles, id: \.id) { MuscleRow(id: $0.id, sets: $0.sets, top: max(1, f.muscles.first?.sets ?? 1)) }
            case .exercises:
                kicker("Esercizi principali")
                ForEach(Array(f.top.enumerated()), id: \.offset) { i, x in
                    rankRow {
                        Text(verbatim: "\(i + 1)").font(Theme.Text.headline).foregroundStyle(settings.accentColor).frame(minWidth: Theme.Space.xl, alignment: .leading)
                        Text(verbatim: x.ex.displayName).lineLimit(1)
                        Spacer(minLength: Theme.Space.s)
                        Text(verbatim: (x.count == 1 ? "1 volta" : "\(x.count) volte").tr).foregroundStyle(Theme.textSecondary)
                    }
                }
            case .records:
                kicker("Record")
                Text(verbatim: "\(r.records.count)").font(Theme.display(88)).foregroundStyle(Theme.textPrimary)
                ForEach(f.recs, id: \.id) { x in
                    rankRow {
                        Image(systemName: "trophy.fill").foregroundStyle(Theme.gold)
                        Text(verbatim: x.name).lineLimit(1)
                        Spacer(minLength: Theme.Space.s)
                        Text(verbatim: x.text).fontWeight(.bold).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func rankRow<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: Theme.Space.m) { content() }
            .font(Theme.Text.subhead)
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(Theme.card))
            .accessibilityElement(children: .combine)
    }
}

// MARK: - L'avviso in «Allenamento»

/// «Il report di novembre è pronto» (nei primi 7 giorni del mese nuovo) e «Il tuo 2026 è pronto» (a dicembre). Si chiude con la X o aprendo
/// il report; il «già visto» resta su questo iPhone (`AppSettings.seenReports`).
struct ReportNoticeCards: View {
    @Environment(AppSettings.self) private var settings
    private let store = StatisticsStore.shared
    /// Chi la mostra apre il report: dentro una `List` un `navigationDestination` verrebbe ignorato.
    let openMonth: (String) -> Void
    let openYear: (Int) -> Void

    var body: some View {
        let notices = Reports.notices(store.digests, seen: Set(settings.seenReports), today: Statistics.dayKey(Date()))
        VStack(spacing: Theme.Space.s) {
            if let m = notices.month {
                notice(symbol: "chart.bar.xaxis", title: "Il report di \(MonthText.name(m)) è pronto", detail: "Allenamenti, record e muscoli del mese",
                       open: { settings.markReport(Reports.noticeKey(month: m)); openMonth(m) }, close: { settings.markReport(Reports.noticeKey(month: m)) })
            }
            if let y = notices.year {
                notice(symbol: "trophy.fill", title: "Il tuo \(y) è pronto", detail: "Sfoglia il riepilogo dell'anno",
                       open: { settings.markReport(Reports.noticeKey(year: y)); openYear(y) }, close: { settings.markReport(Reports.noticeKey(year: y)) })
            }
        }
    }

    private func notice(symbol: String, title: String, detail: String, open: @escaping () -> Void, close: @escaping () -> Void) -> some View {
        GlassCard(padding: Theme.Space.m) {
            HStack(spacing: Theme.Space.m) {
                Button(action: open) {
                    HStack(spacing: Theme.Space.m) {
                        Image(systemName: symbol).font(Theme.Text.title).foregroundStyle(Theme.bg)
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).fill(settings.accentColor))
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text(verbatim: title.tr).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                            Text(verbatim: detail.tr).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button(action: close) { Image(systemName: "xmark").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).frame(minWidth: 44, minHeight: 44) }
                    .accessibilityLabel("Chiudi")
            }
        }
    }
}

/// Le voci «Report del mese» e «Il tuo 2026» in testa alle Statistiche.
struct ReportLinks: View {
    private let store = StatisticsStore.shared
    @State private var openYear: Int?

    var body: some View {
        let today = Statistics.dayKey(Date())
        let hasMonths = Reports.months(store.digests, today: today) != nil
        let years = Reports.years(store.digests, today: today)
        if hasMonths || !years.isEmpty {
            StatsSection(title: "Report") {
                GlassCard {
                    VStack(spacing: Theme.Space.m) {
                        if hasMonths {
                            NavigationLink { MonthReportView() } label: { row("chart.bar.xaxis", "Report del mese", "Numeri, record e muscoli di un mese") }.buttonStyle(.plain)
                        }
                        ForEach(years, id: \.self) { y in
                            Button { openYear = y } label: { row("trophy.fill", "Il tuo \(y)", "Il riepilogo dell'anno, da sfogliare") }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .fullScreenCover(isPresented: Binding(get: { openYear != nil }, set: { if !$0 { openYear = nil } })) { YearReviewView(year: openYear ?? 0) }
        }
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: symbol).font(Theme.Text.headline).foregroundStyle(Theme.textSecondary).frame(minWidth: 28)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: title.tr).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                Text(verbatim: detail.tr).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: Theme.Space.s)
            Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
