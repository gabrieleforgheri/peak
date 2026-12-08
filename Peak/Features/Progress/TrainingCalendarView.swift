import SwiftUI
import SwiftData

/// Il Calendario (HEVY 4.1 e 4.5), come `Calendar.svelte`: mese (cerchi pieni col nome dell'allenamento sotto), anno (dodici mesi
/// piccoli) e più anni; in testata la serie di settimane e i giorni di riposo. Il tocco apre l'allenamento, o ne fa scegliere uno se
/// quel giorno sono due. Il primo giorno della settimana vale solo qui (`AppSettings.weekStart`), mai per serie, obiettivo e statistiche.
struct TrainingCalendarView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.date, order: .reverse) private var finished: [Workout]

    private let store = StatisticsStore.shared
    private let insights = Insights.shared

    private enum Mode: String, CaseIterable, Identifiable { case month = "Mese", year = "Anno", years = "Anni"; var id: String { rawValue } }

    /// Quello che serve a disegnare il calendario, calcolato una volta per cambio dei dati.
    private struct Layout {
        var byDay: [String: [Workout]] = [:]
        var names: [String: [String]] = [:]
        var years: [Statistics.YearOverview] = []
        var rest: Int?
    }

    @State private var mode: Mode = .month
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var month = Calendar.current.component(.month, from: Date())
    @State private var layout = Layout()
    @State private var opened: Workout?
    @State private var choosing: String?
    /// Il giorno vuoto toccato (si chiede, perché un tocco per sbaglio non lasci un allenamento vuoto) e l'allenamento appena creato.
    @State private var adding: String?
    @State private var confirmingAdd = false
    @State private var added: Workout?

    private var today: String { Statistics.dayKey(Date()) }
    private var thisYear: Int { Int(today.prefix(4)) ?? year }
    private var thisMonth: Int { Int(today.dropFirst(5).prefix(2)) ?? month }
    private var firstYear: Int { layout.years.last?.year ?? thisYear }
    private var prevOK: Bool { mode == .month ? year * 12 + month > firstYear * 12 + 1 : year > firstYear }
    private var nextOK: Bool { mode == .month ? year * 12 + month < thisYear * 12 + thisMonth : year < thisYear }

    /// Il nome sul calendario: quello dato, altrimenti i gruppi allenati, altrimenti «Allenamento».
    private func nameOf(_ w: Workout) -> String {
        let given = w.name.trimmingCharacters(in: .whitespaces)
        if !given.isEmpty { return given }
        let groups = MuscleGroup.allCases.filter { w.focus.contains($0) }.map { $0.title.tr }
        return groups.isEmpty ? "Allenamento".tr : groups.joined(separator: ", ")
    }

    private func shift(_ d: Int) {
        if mode == .month {
            let n = year * 12 + (month - 1) + d
            year = n / 12; month = n % 12 + 1
        } else { year += d }
    }

    private var heading: String {
        let date = Statistics.localDate(String(format: "%04d-%02d-01", year, month))
        return mode == .month ? date.formatted(.dateTime.month(.wide).year()).localizedCapitalized : String(year)
    }

    private func pick(_ day: String) {
        guard let list = layout.byDay[day] else { return }
        if list.count == 1 { opened = list[0] } else if list.count > 1 { choosing = day }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                consistency
                Picker("Vista", selection: $mode) { ForEach(Mode.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                if mode != .years { navigation }
                switch mode {
                case .month:
                    GlassCard { MonthGridView(year: year, month: month, first: settings.weekStart, names: layout.names, today: today, onPick: pick, onAdd: { adding = $0; confirmingAdd = true }) }
                    if finished.isEmpty { empty }
                case .year:
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.s), GridItem(.flexible())], spacing: Theme.Space.s) {
                        ForEach(1...12, id: \.self) { mo in
                            GlassCard(padding: Theme.Space.s) {
                                MonthGridView(year: year, month: mo, first: settings.weekStart, names: layout.names, today: today, compact: true, onPick: pick, onTitle: { month = mo; mode = .month })
                            }
                        }
                    }
                case .years:
                    if layout.years.isEmpty { empty } else { yearsList }
                }
                weekStartPicker
                if let s = insights.stats {
                    StatsSection(title: "Attività") { HeatmapCard(perDay: s.perDay, count: s.last98Days) }
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Calendario")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { WorkoutDestination(workout: $0) }
        .navigationDestination(item: $added) { WorkoutSessionView(workout: $0) }
        .confirmSheet(
            isPresented: $confirmingAdd,
            title: "Aggiungere un allenamento il \(adding.map(dayTitle) ?? "")?", confirm: "Aggiungi", cancel: "Annulla", tint: settings.accentColor
        ) { if let day = adding { added = WorkoutService.past(day: Statistics.localDate(day), context: context) } }
        .sheet(item: Binding(get: { choosing.map(DayID.init) }, set: { choosing = $0?.day })) { id in
            DayWorkoutsSheet(day: id.day, workouts: layout.byDay[id.day] ?? [], name: nameOf) { opened = $0; choosing = nil }
        }
        .task(id: store.generation) { rebuild() }
        .onChange(of: finished.count) { rebuild() }
    }

    private func dayTitle(_ day: String) -> String { Statistics.localDate(day).formatted(.dateTime.weekday(.wide).day().month(.wide)) }

    private struct DayID: Identifiable { let day: String; var id: String { day } }

    private func rebuild() {
        var next = Layout()
        for (day, items) in Statistics.workoutsByDay(finished, date: \.date) {
            next.byDay[day] = items
            next.names[day] = items.map(nameOf)
        }
        next.years = Statistics.yearOverview(finished.map(\.date), today: today)
        next.rest = Statistics.restDays(finished.map(\.date), today: today)
        layout = next
    }

    private var consistency: some View {
        GlassCard {
            HStack(spacing: Theme.Space.m) {
                stat("flame", "\(insights.stats?.streak ?? 0)", "Settimane di fila")
                stat("timer", layout.rest.map(String.init) ?? "–", layout.rest == 0 ? "Ti sei allenato oggi" : (layout.rest == 1 ? "Giorno di riposo" : "Giorni di riposo"))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func stat(_ symbol: String, _ value: String, _ label: String) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: symbol).font(Theme.Text.headline).foregroundStyle(settings.accentColor).frame(width: 26)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: value).font(Theme.Text.title).foregroundStyle(Theme.textPrimary)
                Text(label).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var navigation: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .disabled(!prevOK).accessibilityLabel(mode == .month ? "Mese precedente" : "Anno precedente")
            Spacer()
            Text(verbatim: heading).font(Theme.Text.headline).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .disabled(!nextOK).accessibilityLabel(mode == .month ? "Mese successivo" : "Anno successivo")
        }
        .foregroundStyle(settings.accentColor)
    }

    private var empty: some View {
        Text("Quando concludi un allenamento comparirà qui, nel suo giorno.")
            .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary).multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }

    private var yearsList: some View {
        GlassCard {
            VStack(spacing: Theme.Space.m) {
                ForEach(layout.years, id: \.year) { y in
                    Button { year = y.year; mode = .year } label: {
                        HStack(spacing: Theme.Space.m) {
                            Text(verbatim: String(y.year)).font(Theme.Text.title).foregroundStyle(Theme.textPrimary).frame(minWidth: 64, alignment: .leading)
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                Text("\((y.workouts == 1 ? "1 allenamento" : "\(y.workouts) allenamenti").tr) · \((y.trainedDays == 1 ? "1 giorno" : "\(y.trainedDays) giorni").tr)")
                                    .font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                                HStack(alignment: .bottom, spacing: Theme.Space.xs) {
                                    let top = Double(max(1, y.months.max() ?? 1))
                                    ForEach(y.months.indices, id: \.self) { i in
                                        RoundedRectangle(cornerRadius: Theme.Space.xs / 2, style: .continuous)
                                            .fill(y.months[i] > 0 ? settings.accentColor : Theme.cardStrong)
                                            .frame(height: y.months[i] > 0 ? 3 + 21 * min(1, Double(y.months[i]) / top) : 3)
                                    }
                                }
                                .frame(height: 24, alignment: .bottom)
                                .accessibilityHidden(true)
                            }
                            Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var weekStartPicker: some View {
        @Bindable var settings = settings
        return VStack(spacing: Theme.Space.s) {
            Picker("Primo giorno della settimana", selection: $settings.weekStart) {
                Text("Lunedì").tag(Statistics.WeekStart.mon)
                Text("Domenica").tag(Statistics.WeekStart.sun)
                Text("Sabato").tag(Statistics.WeekStart.sat)
            }
            .pickerStyle(.segmented)
            Text("Vale solo per il calendario: serie di settimane, obiettivo e statistiche partono sempre da lunedì.")
                .font(Theme.Text.caption).foregroundStyle(Theme.textTertiary).multilineTextAlignment(.center)
        }
    }
}

/// I due (o più) allenamenti di uno stesso giorno: se ne sceglie uno.
private struct DayWorkoutsSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let day: String
    let workouts: [Workout]
    let name: (Workout) -> String
    let onOpen: (Workout) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                GlassCard {
                    VStack(spacing: Theme.Space.m) {
                        ForEach(workouts, id: \.uuid) { w in
                            Button { onOpen(w) } label: {
                                HStack(spacing: Theme.Space.m) {
                                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                        Text(verbatim: name(w)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                        Text(verbatim: "\(w.date.formatted(.dateTime.hour().minute())) · \((w.workingSetCount == 1 ? "1 serie" : "\(w.workingSetCount) serie").tr) · \(Fmt.volume(w.totalVolume, unit: settings.unit))")
                                            .font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle(Statistics.localDate(day).formatted(.dateTime.weekday(.wide).day().month(.wide)).localizedCapitalized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fine") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
