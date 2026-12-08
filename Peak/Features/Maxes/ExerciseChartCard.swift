import SwiftUI
import Charts

/// Il grafico della pagina dell'esercizio (HEVY 2.1): un punto per allenamento, spaziati nel tempo (un periodo fermo si vede come
/// un vuoto), una metrica alla volta (pillole) e un intervallo. Si tocca o si trascina: sopra compaiono valore e data del punto,
/// che apre l'allenamento. Come `ExerciseChart.svelte`.
struct ExerciseChartCard: View {
    let exercise: Exercise
    /// L'unità di questo esercizio (HEVY 1.17): la sua, altrimenti quella generale. I dati restano in kg.
    private var unit: WeightUnit { settings.unit(for: exercise) }
    let data: ExercisePageData
    let workouts: [String: Workout]
    let tint: Color

    @Environment(AppSettings.self) private var settings

    private enum Range: String, CaseIterable, Identifiable {
        case threeMonths = "3 mesi", year = "1 anno", all = "Tutto"
        var id: String { rawValue }
        var days: Double? { self == .threeMonths ? 90 : (self == .year ? 365 : nil) }
    }

    private struct Pt: Identifiable { let id: String; let date: Date; let value: Double }

    @State private var range: Range = .all
    @State private var picked: ExerciseStats.Metric?
    @State private var selectedDate: Date?
    @State private var selectedIndex: Int?

    private var metrics: [ExerciseStats.Metric] { ExerciseStats.metrics(for: exercise.measure) }
    private var metric: ExerciseStats.Metric { picked.flatMap { metrics.contains($0) ? $0 : nil } ?? metrics[0] }

    private var allPoints: [Pt] {
        (data.series[metric] ?? []).map { Pt(id: $0.workout, date: Date(timeIntervalSince1970: $0.date / 1000), value: $0.value) }
    }

    private var points: [Pt] {
        guard let days = range.days else { return allPoints }
        let cutoff = Date().addingTimeInterval(-days * 86_400)
        return allPoints.filter { $0.date >= cutoff }
    }

    private var selection: Int? {
        guard !points.isEmpty else { return nil }
        return min(max(selectedIndex ?? points.count - 1, 0), points.count - 1)
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack {
                    SectionHeader(title: "Andamento")
                    Picker("Intervallo", selection: $range) {
                        ForEach(Range.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 260)
                }

                if allPoints.isEmpty {
                    placeholder("Registra qualche serie per vedere l'andamento.")
                } else if points.isEmpty {
                    placeholder("Nessun allenamento in questo intervallo.")
                } else {
                    readout
                    chart
                }

                if metrics.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.Space.s) {
                            ForEach(metrics, id: \.self) { m in
                                SelectablePill(isOn: m == metric, tint: tint, action: { picked = m; selectedIndex = nil }) { Text(m.title) }
                                    .accessibilityAddTraits(m == metric ? .isSelected : [])
                            }
                        }
                    }
                    .accessibilityLabel("Metrica")
                }
            }
        }
        .onChange(of: range) { selectedIndex = nil; selectedDate = nil }
        .onChange(of: selectedDate) { _, date in
            guard let date, !points.isEmpty else { return }
            selectedIndex = points.indices.min { abs(points[$0].date.timeIntervalSince(date)) < abs(points[$1].date.timeIntervalSince(date)) }
        }
    }

    private func placeholder(_ text: String) -> some View {
        Text(text)
            .font(Theme.Text.footnote)
            .foregroundStyle(Theme.textTertiary)
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
    }

    // MARK: Valore del punto scelto

    @ViewBuilder private var readout: some View {
        if let i = selection {
            let p = points[i]
            let label = "\(metric.text(p.value, unit: unit)), \(Fmt.date(p.date))"
            let content = HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                Text(metric.text(p.value, unit: unit)).font(Theme.Text.title).foregroundStyle(Theme.textPrimary)
                Text(Fmt.date(p.date)).font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                Spacer(minLength: Theme.Space.s)
                if let workout = workouts[p.id], !workout.isActive {
                    Text(verbatim: "Apri allenamento".tr + " ›").font(Theme.Text.footnote).foregroundStyle(tint)
                }
            }
            if let workout = workouts[p.id], !workout.isActive {
                NavigationLink(value: workout) { content }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                    .accessibilityHint("Apre l'allenamento")
            } else {
                content.accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Grafico

    /// Il valore come si disegna: pesi e volumi nell'unità scelta, così i numeri dell'asse sono quelli che si leggono sopra.
    private func plotted(_ value: Double) -> Double {
        metric.kind == .weight || metric.kind == .volume ? unit.fromKilograms(value) : value
    }

    private var yDomain: ClosedRange<Double> {
        let values = points.map { plotted($0.value) }
        guard let lo = values.min(), let hi = values.max() else { return 0...1 }
        let pad = max((hi - lo) * 0.18, hi == lo ? max(1, abs(hi) * 0.1) : 0)
        return (lo - pad)...(hi + pad)
    }

    private var xDomain: ClosedRange<Date> {
        let first = points.first!.date, last = points.last!.date
        // un punto solo (o tutti nello stesso istante): un giorno di respiro ai lati
        return last > first ? first...last : first.addingTimeInterval(-86_400)...last.addingTimeInterval(86_400)
    }

    private var chart: some View {
        Chart {
            ForEach(points) { p in
                LineMark(x: .value("Data", p.date), y: .value(metric.title, plotted(p.value)))
                    .foregroundStyle(tint)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                // con migliaia di punti i pallini si fondono: restano la linea e il punto scelto
                if points.count <= 120 {
                    PointMark(x: .value("Data", p.date), y: .value(metric.title, plotted(p.value))).foregroundStyle(tint).symbolSize(30)
                }
            }
            if let i = selection {
                RuleMark(x: .value("Data", points[i].date))
                    .foregroundStyle(Theme.strokeStrong)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                PointMark(x: .value("Data", points[i].date), y: .value(metric.title, plotted(points[i].value)))
                    .foregroundStyle(tint).symbolSize(110)
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartXSelection(value: $selectedDate)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine().foregroundStyle(Theme.stroke)
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text(number.formatted(.number.precision(.fractionLength(0)))).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated), anchor: .top).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(height: 190)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .accessibilityValue(selection.map { "\(Fmt.date(points[$0].date)): \(metric.text(points[$0].value, unit: unit))" } ?? "")
        .accessibilityAdjustableAction { direction in
            let i = selection ?? 0
            selectedIndex = direction == .increment ? min(points.count - 1, i + 1) : max(0, i - 1)
        }
    }

    private var summary: String {
        guard let first = points.first, let last = points.last else { return metric.title }
        return "\(metric.title): \(points.count) allenamenti, da \(metric.text(first.value, unit: unit)) a \(metric.text(last.value, unit: unit))."
    }
}
