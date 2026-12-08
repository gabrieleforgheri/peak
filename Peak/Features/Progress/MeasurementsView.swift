import SwiftUI
import SwiftData
import Charts

/// Misure (HEVY fase 5), come `Measurements.svelte`: un grafico con una pillola per misura (il peso, con la media della settimana,
/// e ogni campo che ha dei dati), lo storico di voci e pesate, le foto dei progressi e le opzioni. Il peso resta in `BodyWeightEntry`
/// (anche Salute lo scrive lì): la pagina legge da entrambi, così lo storico dei pesi non cambia.
struct MeasurementsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    @Query(sort: \BodyMeasurement.date) private var measurements: [BodyMeasurement]
    @Query(sort: \BodyWeightEntry.date) private var weights: [BodyWeightEntry]

    private let sync = SyncService.shared

    /// Una pillola del grafico: il peso o un campo delle misure.
    private enum Pill: Hashable { case weight; case field(String) }
    private enum Sheet: Identifiable {
        case new, newWeight, measurement(BodyMeasurement), weight(BodyWeightEntry)
        var id: String {
            switch self {
            case .new: return "new"
            case .newWeight: return "new-weight"
            case .measurement(let m): return "m-\(m.uuid)"
            case .weight(let w): return "w-\(w.uuid)"
            }
        }
    }

    @State private var picked: Pill?
    @State private var sheet: Sheet?
    @State private var showAll = false
    @State private var importMessage: String?
    @State private var importing = false
    @State private var confirmingPhotosOn = false
    @State private var confirmingRemoval = false
    @State private var selectedDate: Date?

    // MARK: Dati del grafico

    private var pills: [Pill] {
        (weights.isEmpty ? [] : [.weight]) + Measurements.valueFields.filter { f in measurements.contains { $0[f] != nil } }.map { .field($0) }
    }
    private var current: Pill? { picked.flatMap { pills.contains($0) ? $0 : nil } ?? pills.first }

    private func name(_ p: Pill) -> String { if case .field(let f) = p { return MeasureNames.name(f) }; return "Peso" }
    private func unit(_ p: Pill) -> String {
        switch p {
        case .weight: return settings.unit.symbol
        case .field(let f): return f == "bodyFat" ? "%" : (f == "leanMass" ? settings.unit.symbol : settings.lengthUnit.rawValue)
        }
    }
    private func shown(_ p: Pill, _ v: Double) -> Double {
        switch p {
        case .weight: return settings.unit.fromKilograms(v)
        case .field(let f): return f == "bodyFat" ? v : (f == "leanMass" ? settings.unit.fromKilograms(v) : Measurements.lengthShown(v, settings.lengthUnit))
        }
    }
    private func rounded(_ x: Double) -> Double { (x * 100).rounded() / 100 }
    private func number(_ x: Double) -> String { x.formatted(.number.precision(.fractionLength(0...1))) }

    private func series(_ p: Pill) -> [(date: Date, value: Double)] {
        switch p {
        case .weight: return weights.map { ($0.date, $0.weight) }
        case .field(let f): return Measurements.series(measurements.map(\.entry), f)
        }
    }

    // MARK: Corpo

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                if pills.isEmpty && measurements.isEmpty { empty } else { chartCard; historyCard }
                ProgressPhotosCard()
                optionsCard
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Misure")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { sheet = .new } label: { Label("Aggiungi misure", systemImage: "ruler") }
                    Button { sheet = .newWeight } label: { Label("Aggiungi pesata", systemImage: "scalemass") }
                    if settings.healthSyncEnabled { Button { Task { await importFromHealth() } } label: { Label(importing ? "Importo…" : "Da Salute", systemImage: "heart.fill") }.disabled(importing) }
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Aggiungi")
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .new: MeasureSheet(entry: nil)
            case .measurement(let m): MeasureSheet(entry: m)
            case .newWeight: BodyWeightSheet(lastWeight: weights.last?.weight)
            case .weight(let w): BodyWeightSheet(lastWeight: w.weight, entry: w)
            }
        }
        .alert(importMessage ?? "", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) { Button("OK") {} }
    }

    private var empty: some View {
        GlassCard {
            VStack(spacing: Theme.Space.m) {
                Image(systemName: "scalemass").font(Theme.Text.display).foregroundStyle(Theme.textTertiary)
                Text("Nessuna misura").font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                Text("Peso, massa grassa, circonferenze e foto: ogni voce è facoltativa e vale per un giorno.")
                    .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                Button { sheet = .new } label: { Label("Aggiungi misure", systemImage: "plus") }
                    .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Grafico

    private var chartCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if let cur = current {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Space.s) {
                            ForEach(pills, id: \.self) { p in
                                SelectablePill(isOn: p == cur, tint: settings.accentColor, action: { picked = p; selectedDate = nil }) { Text(name(p)) }
                                    .accessibilityAddTraits(p == cur ? .isSelected : [])
                            }
                        }
                    }
                    .accessibilityLabel("Misura da mostrare")
                    detail(cur)
                } else {
                    Text("Compila qualche misura per vedere i grafici.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    @ViewBuilder private func detail(_ cur: Pill) -> some View {
        let data = series(cur)
        if let latest = data.last {
            let change = data.count >= 2 ? rounded(shown(cur, latest.value)) - rounded(shown(cur, data[data.count - 2].value)) : 0
            HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text(verbatim: number(shown(cur, latest.value))).font(Theme.Text.display).foregroundStyle(Theme.textPrimary)
                Text(verbatim: unit(cur)).font(Theme.Text.subhead).foregroundStyle(Theme.textSecondary)
                if abs(change) >= 0.05 {
                    Text(verbatim: "\(change > 0 ? "+" : "−")\(number(abs(change))) \(unit(cur))").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                }
            }
            .accessibilityElement(children: .combine)
            Text(verbatim: Fmt.date(latest.date)).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
            if data.count >= 2 { chart(cur, data) } else {
                Text("Servono almeno due voci per vedere l'andamento.").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, Theme.Space.l)
            }
        }
    }

    private func chart(_ cur: Pill, _ data: [(date: Date, value: Double)]) -> some View {
        // la media settimanale va accanto alle pesate (5.2)
        let trend: [Double]? = cur == .weight ? Measurements.weeklyTrend(weights.map { .init(date: $0.date, weight: $0.weight) }).map { rounded(settings.unit.fromKilograms($0)) } : nil
        let points = data.map { ($0.date, rounded(shown(cur, $0.value))) }
        let ys = points.map(\.1) + (trend ?? [])
        let lo = ys.min() ?? 0, hi = ys.max() ?? 1, pad = max(0.5, (hi - lo) * 0.2)
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            Chart {
                ForEach(points.indices, id: \.self) { i in
                    LineMark(x: .value("Data", points[i].0), y: .value(name(cur), points[i].1), series: .value("Serie", "valori"))
                        .foregroundStyle(settings.accentColor).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).interpolationMethod(.monotone)
                    PointMark(x: .value("Data", points[i].0), y: .value(name(cur), points[i].1)).foregroundStyle(settings.accentColor).symbolSize(points.count > 60 ? 8 : 30)
                }
                if let trend, trend.count == points.count {
                    ForEach(points.indices, id: \.self) { i in
                        LineMark(x: .value("Data", points[i].0), y: .value("Media", trend[i]), series: .value("Serie", "media"))
                            .foregroundStyle(Theme.textPrimary.opacity(0.75)).lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 4]))
                    }
                }
            }
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Theme.stroke)
                    AxisValueLabel { if let n = value.as(Double.self) { Text(number(n)).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary) } }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated), anchor: .top).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                }
            }
            .frame(height: 180)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name(cur).tr): \(number(points.last?.1 ?? 0)) \(unit(cur))")
            .accessibilityValue("\(points.count) \("voci".tr)")
            if let avg = trend?.last {
                HStack(spacing: Theme.Space.s) {
                    Capsule().fill(Theme.textPrimary.opacity(0.75)).frame(width: 18, height: 2)
                    Text("Media della settimana: \(number(avg)) \(unit(cur))").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Storico

    private enum Row: Identifiable {
        case measurement(BodyMeasurement), weight(BodyWeightEntry)
        var id: String { switch self { case .measurement(let m): return "m\(m.uuid)"; case .weight(let w): return "w\(w.uuid)" } }
        var date: Date { switch self { case .measurement(let m): return m.date; case .weight(let w): return w.date } }
        var isWeight: Bool { if case .weight = self { return true }; return false }
    }

    private var history: [Row] { (measurements.map(Row.measurement) + weights.map(Row.weight)).sorted { $0.date > $1.date } }

    private func summary(_ m: BodyMeasurement) -> String {
        let parts = Measurements.valueFields.compactMap { f in m[f].map { "\(MeasureNames.name(f).tr) \(number(shown(.field(f), $0)))" } }
        if parts.isEmpty { return m.note.isEmpty ? "Solo foto".tr : m.note }
        return parts.prefix(3).joined(separator: " · ") + (parts.count > 3 ? " · +\(parts.count - 3)" : "")
    }

    private var historyCard: some View {
        let rows = history
        return StatsSection(title: "Storico") {
            GlassCard {
                VStack(spacing: Theme.Space.m) {
                    ForEach(showAll ? rows : Array(rows.prefix(8))) { row in
                        Button {
                            switch row {
                            case .measurement(let m): sheet = .measurement(m)
                            case .weight(let w): sheet = .weight(w)
                            }
                        } label: {
                            HStack(spacing: Theme.Space.m) {
                                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                    Text(verbatim: Fmt.date(row.date)).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                                    switch row {
                                    case .measurement(let m): Text(verbatim: summary(m)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).fixedSize(horizontal: false, vertical: true)
                                    case .weight(let w): Text(verbatim: "\("Peso".tr) \(Fmt.weight(w.weight, unit: settings.unit))").font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                                    }
                                }
                                Spacer(minLength: Theme.Space.s)
                                if case .measurement(let m) = row, !m.photoSha.isEmpty { Image(systemName: "camera").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary) }
                                Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(row.isWeight ? "Modifica pesata del \(Fmt.date(row.date))".tr : "Modifica voce del \(Fmt.date(row.date))".tr)
                    }
                    if rows.count > 8 {
                        Button { showAll.toggle() } label: {
                            Text(showAll ? "Mostra meno" : "Mostra tutto (\(rows.count))").font(Theme.Text.subhead).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: Opzioni

    private var optionsCard: some View {
        @Bindable var settings = settings
        let counts = sync.progressPhotoCounts(measurements)
        return StatsSection(title: "Opzioni") {
            GlassCard {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text("Unità delle lunghezze").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                    Picker("Unità delle lunghezze", selection: $settings.lengthUnit) {
                        ForEach(Measurements.LengthUnit.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Toggle(isOn: Binding(
                        get: { settings.photosOnAccount },
                        set: { on in
                            if on { confirmingPhotosOn = true } else { settings.photosOnAccount = false; sync.requestSync(); if counts.onAccount > 0 { confirmingRemoval = true } }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text("Foto anche sull'account").font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                            Text("Di base le foto restano su questo dispositivo. Se le salvi sull'account le ritrovi sugli altri dispositivi e nel backup. Gli amici non le vedono mai.")
                                .font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                        }
                    }
                    if sync.progressPhotosFull {
                        Text("Hai raggiunto il limite di foto sull'account: alcune restano solo su questo dispositivo. Elimina qualche foto (anche degli esercizi) per caricarle.")
                            .font(Theme.Text.caption).foregroundStyle(Theme.negative)
                    }
                }
            }
        }
        .confirmationDialog(counts.deviceOnly > 1
                            ? "Le \(counts.deviceOnly) foto che ora sono solo su questo dispositivo verranno caricate sul tuo account yG. Gli amici non le vedono mai. Continuare?".tr
                            : (counts.deviceOnly == 1 ? "La foto che ora è solo su questo dispositivo verrà caricata sul tuo account yG. Gli amici non le vedono mai. Continuare?".tr
                               : "Le foto dei progressi saranno salvate anche sul tuo account yG: le ritrovi sugli altri dispositivi e nel backup. Gli amici non le vedono mai. Continuare?".tr),
                            isPresented: $confirmingPhotosOn, titleVisibility: .visible) {
            Button("Continua") { settings.photosOnAccount = true; sync.requestSync() }
        }
        .confirmationDialog(counts.onAccount == 1
                            ? "Togliere dall'account la foto già caricata? Resta su questo dispositivo.".tr
                            : "Togliere dall'account le \(counts.onAccount) foto già caricate? Restano su questo dispositivo.".tr,
                            isPresented: $confirmingRemoval, titleVisibility: .visible) {
            Button("Togli dall'account", role: .destructive) { sync.removeProgressPhotosFromAccount() }
            Button("Lascia sull'account", role: .cancel) {}
        }
    }

    // MARK: Salute

    /// Prende l'ultima pesata da Salute, saltandola se è la stessa già registrata.
    private func importFromHealth() async {
        importing = true
        defer { importing = false }
        do {
            guard let sample = try await HealthService.latestBodyWeight() else { importMessage = "Salute non ha ancora nessuna pesata."; return }
            if let latest = weights.last, abs(latest.date.timeIntervalSince(sample.date)) < 60 { importMessage = "Già aggiornato."; return }
            context.insert(BodyWeightEntry(weight: sample.weight, date: sample.date, fromHealth: true))
            try context.save()
            importMessage = "Importata la pesata del \(Fmt.date(sample.date))."
            Haptics.success()
        } catch {
            importMessage = error.localizedDescription
        }
    }
}
