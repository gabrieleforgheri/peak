import SwiftUI
import Charts

/// L'attività di Me (HEVY 3.1): le ultime 12 settimane, una barra ciascuna, a scelta durata, volume o ripetizioni. Come `WeekBars.svelte`.
/// Si tocca una barra per leggerne il valore. I riassunti arrivano già fatti (`StatisticsStore`): qui si sommano solo le settimane.
struct MeActivityCard: View {
    let digests: [Statistics.Digest]
    let generation: Int

    @Environment(AppSettings.self) private var settings

    private enum Metric: String, CaseIterable, Identifiable {
        case seconds = "Durata", volume = "Volume", reps = "Ripetizioni"
        var id: String { rawValue }
    }

    @State private var metric: Metric = .volume
    @State private var weeks: [Statistics.ActivityWeek] = []
    @State private var selectedDate: Date?

    private func value(_ w: Statistics.ActivityWeek) -> Double {
        switch metric {
        case .seconds: return Double(w.seconds)
        case .volume: return w.volume
        case .reps: return Double(w.reps)
        }
    }

    private func text(_ v: Double) -> String {
        switch metric {
        case .seconds: return Fmt.duration(v)
        case .volume: return Fmt.volume(v, unit: settings.unit)
        case .reps: return String(Int(v.rounded()))
        }
    }

    /// La settimana toccata, altrimenti questa.
    private var shown: Statistics.ActivityWeek? {
        if let selectedDate, let hit = weeks.last(where: { Statistics.localDate($0.week) <= selectedDate }) { return hit }
        return weeks.last
    }

    private var label: String {
        switch metric {
        case .seconds: return "Durata per settimana".tr
        case .volume: return "Volume sollevato per settimana".tr
        case .reps: return "Ripetizioni per settimana".tr
        }
    }

    private var summary: String {
        weeks.map { "\(Fmt.shortDate(Statistics.localDate($0.week))): \(text(value($0)))" }.joined(separator: "; ")
    }

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(Metric.allCases) { m in
                        SelectablePill(isOn: m == metric, tint: settings.accentColor, action: { metric = m; selectedDate = nil }) { Text(m.rawValue) }
                            .accessibilityAddTraits(m == metric ? .isSelected : [])
                    }
                }
                if digests.isEmpty {
                    Text("Quando concludi gli allenamenti, qui vedrai come va settimana per settimana.")
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, minHeight: 120, alignment: .center).multilineTextAlignment(.center)
                } else {
                    if let w = shown {
                        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                            Text(text(value(w))).font(Theme.Text.title).foregroundStyle(Theme.textPrimary)
                            Text(Statistics.localDate(w.week) == weeks.last.map({ Statistics.localDate($0.week) }) ? "questa settimana".tr
                                 : "Settimana dal \(Fmt.shortDate(Statistics.localDate(w.week)))".tr)
                                .font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                        }
                    }
                    chart
                }
            }
        }
        .task(id: generation) { weeks = Statistics.weeklyActivity(digests, weeks: 12, today: Statistics.dayKey(Date())) }
    }

    private var chart: some View {
        Chart(weeks, id: \.week) { w in
            BarMark(x: .value("Settimana", Statistics.localDate(w.week), unit: .weekOfYear), y: .value(metric.rawValue, value(w)))
                .foregroundStyle(w.week == shown?.week ? settings.accentColor : settings.accentColor.opacity(0.45))
                .cornerRadius(Theme.Space.xs)
        }
        .chartXSelection(value: $selectedDate)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .weekOfYear, count: 3)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated), anchor: .top).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
            }
        }
        .frame(height: 140)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(summary)
    }
}
