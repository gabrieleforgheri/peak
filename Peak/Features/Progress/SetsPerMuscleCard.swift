import SwiftUI
import Charts

/// Serie per muscolo nel tempo (HEVY 3.3), come `MultiLineChart` di `Statistics.svelte`: due filtri (periodo; per settimana, mese o
/// anno), una linea per ogni muscolo scelto sopra la fascia consigliata, e l'elenco dei muscoli con casella, colore e totale.
/// Di base i tre più lavorati; appena si tocca una casella la scelta è dell'utente.
struct SetsPerMuscleCard: View {
    let digests: [Statistics.Digest]
    let generation: Int

    private enum Span: String, CaseIterable, Identifiable {
        case threeMonths = "3 mesi", sixMonths = "6 mesi", year = "1 anno", all = "Tutto"
        var id: String { rawValue }
        var days: Int? { self == .threeMonths ? 90 : (self == .sixMonths ? 180 : (self == .year ? 365 : nil)) }
    }

    private struct Key: Hashable { var generation: Int; var span: Span; var bucket: Statistics.Bucket }
    private struct Over { var over: Statistics.SetsOverTime; var dates: [Date]; var band: [[Double]] }

    @State private var span: Span = .threeMonths
    @State private var bucket: Statistics.Bucket = .week
    @State private var picked: [String]?
    @State private var data: Over?

    private var list: [(id: String, total: Double)] {
        (data?.over.totals ?? [:]).sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map { ($0.key, $0.value) }
    }
    private var chosen: [String] { picked ?? list.prefix(3).map(\.id) }

    private func toggle(_ id: String) { picked = chosen.contains(id) ? chosen.filter { $0 != id } : chosen + [id] }

    private func bucketTitle(_ b: Statistics.Bucket) -> String { b == .week ? "Settimana" : (b == .month ? "Mese" : "Anno") }

    var body: some View {
        StatsSection(title: "Serie per muscolo") {
            GlassCard {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Picker("Periodo", selection: $span) { ForEach(Span.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    Picker("Raggruppa per", selection: $bucket) { ForEach(Statistics.Bucket.allCases, id: \.self) { Text(bucketTitle($0)).tag($0) } }.pickerStyle(.segmented)
                    if let data, data.over.buckets.count >= 2, !list.isEmpty {
                        chart(data)
                        HStack(spacing: Theme.Space.s) {
                            RoundedRectangle(cornerRadius: Theme.Space.xs, style: .continuous).fill(Theme.band)
                                .overlay(RoundedRectangle(cornerRadius: Theme.Space.xs, style: .continuous).strokeBorder(Theme.bandEdge, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                                .frame(width: 18, height: 10)
                            Text("Fascia consigliata: \(Int(Statistics.recommendedWeeklySets.low))-\(Int(Statistics.recommendedWeeklySets.high)) serie a settimana")
                                .font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                        VStack(spacing: 0) {
                            ForEach(list, id: \.id) { x in
                                Button { toggle(x.id) } label: {
                                    HStack(spacing: Theme.Space.m) {
                                        Image(systemName: chosen.contains(x.id) ? "checkmark.square.fill" : "square")
                                            .font(Theme.Text.title).foregroundStyle(chosen.contains(x.id) ? MuscleStyle.color(x.id) : Theme.textTertiary)
                                        Circle().fill(MuscleStyle.color(x.id)).frame(width: 10, height: 10)
                                        Text(MuscleStyle.name(x.id)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                        Spacer(minLength: Theme.Space.s)
                                        Text(MuscleStyle.number(x.total)).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                                    }
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(chosen.contains(x.id) ? .isSelected : [])
                            }
                        }
                    } else if data == nil {
                        Color.clear.frame(height: 200)
                    } else {
                        Text("Servono almeno due periodi con serie: prova un intervallo più lungo o raggruppa per settimana.")
                            .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center).multilineTextAlignment(.center)
                            .padding(.vertical, Theme.Space.l)
                    }
                }
            }
        }
        .task(id: Key(generation: generation, span: span, bucket: bucket)) {
            let ds = digests, b = bucket, today = Statistics.dayKey(Date())
            let from = span.days.map { Statistics.addDays(today, -$0) }
            data = await Task.detached(priority: .userInitiated) {
                let over = Statistics.setsOverTime(ds, b, from: from, today: today)
                return Over(over: over, dates: over.buckets.map { Statistics.localDate($0) }, band: over.buckets.map { Statistics.recommendedBand($0, b) })
            }.value
        }
    }

    private func chart(_ data: Over) -> some View {
        let lines = chosen.compactMap { id in data.over.series[id].map { (id: id, values: $0) } }
        return Chart {
            ForEach(data.dates.indices, id: \.self) { i in
                AreaMark(x: .value("Periodo", data.dates[i]), yStart: .value("Minimo", data.band[i][0]), yEnd: .value("Massimo", data.band[i][1]), series: .value("Serie", "fascia"))
                    .foregroundStyle(Theme.band)
            }
            ForEach(lines, id: \.id) { line in
                ForEach(data.dates.indices, id: \.self) { i in
                    LineMark(x: .value("Periodo", data.dates[i]), y: .value("Serie", line.values[i]), series: .value("Muscolo", line.id))
                        .foregroundStyle(MuscleStyle.color(line.id))
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine().foregroundStyle(Theme.stroke)
                AxisValueLabel { if let n = value.as(Double.self) { Text(MuscleStyle.number(n)).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary) } }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: bucket == .year ? .dateTime.year() : (bucket == .month ? .dateTime.month(.abbreviated).year(.twoDigits) : .dateTime.day().month(.abbreviated)), anchor: .top)
                    .font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(height: 200)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Serie per muscolo nel tempo")
        .accessibilityValue(lines.map { "\(MuscleStyle.name($0.id)): \(MuscleStyle.number(data.over.totals[$0.id] ?? 0)) \("serie in tutto".tr)" }.joined(separator: "; "))
    }
}
