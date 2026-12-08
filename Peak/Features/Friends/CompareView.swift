import SwiftUI

/// Tu e un amico a confronto nel periodo scelto (HEVY 9.5): totali, radar dei gruppi muscolari, esercizi in comune con la differenza.
/// Come `Compare.svelte`.
struct CompareView: View {
    @Environment(AppSettings.self) private var settings
    let person: FriendPerson
    @State private var days = 30
    @State private var c: Comparison?
    @State private var failed = false

    private static let periods: [(Int, String)] = [(7, "7 giorni"), (30, "30 giorni"), (90, "90 giorni"), (365, "1 anno"), (0, "Sempre")]
    private var friend: String { c.map { $0.with.name.isEmpty ? "@" + $0.with.username : $0.with.name } ?? "" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                Picker("Periodo", selection: $days) {
                    ForEach(Self.periods, id: \.0) { Text($0.1.tr).tag($0.0) }
                }
                .pickerStyle(.segmented)
                if let c { content(c) } else if failed {
                    Text("Non riesco a caricare il confronto.").mutedCaption(Theme.Text.footnote).frame(maxWidth: .infinity)
                } else {
                    ProgressView().tint(settings.accentColor).frame(maxWidth: .infinity).padding(.top, Theme.Space.xl)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("Confronto")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: days) {
            c = nil
            failed = false
            do { c = try await SyncService.shared.peakAPI?.compare(person.id, days: days) } catch { failed = true }
            if c == nil { failed = true }
        }
    }

    @ViewBuilder
    private func content(_ c: Comparison) -> some View {
        HStack(spacing: Theme.Space.l) {
            legend("Tu".tr, settings.accentColor)
            legend(friend, Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        if c.with.shared < 3 {
            Text(verbatim: c.with.shared == 0 ? String(format: "%@ non ha ancora condiviso allenamenti: i suoi numeri sono a zero.".tr, friend)
                 : c.with.shared == 1 ? String(format: "%@ ha condiviso 1 allenamento: i suoi numeri vengono solo da quello.".tr, friend)
                 : String(format: "%@ ha condiviso %@ allenamenti: i suoi numeri vengono solo da quelli.".tr, friend, "\(c.with.shared)"))
                .mutedCaption(Theme.Text.footnote)
        }

        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                total("Allenamenti", c.me.workouts, c.friend.workouts) { "\(Int($0))" }
                total("Tempo", c.me.seconds, c.friend.seconds) { $0 > 0 ? Fmt.duration(seconds: Int($0)) : "–" }
                total("Volume", c.me.volume, c.friend.volume) { $0 > 0 ? Fmt.volume($0, unit: settings.unit) : "–" }
                total("Serie", c.me.sets, c.friend.sets) { "\(Int($0))" }
            }
        }

        SectionHeader(title: "Serie per gruppo")
        GlassCard {
            VStack(spacing: Theme.Space.s) {
                RadarChart(axes: MuscleGroup.allCases.map { $0.title.tr }, current: MuscleGroup.allCases.map { c.me.groups[$0.rawValue] ?? 0 },
                           previous: MuscleGroup.allCases.map { c.friend.groups[$0.rawValue] ?? 0 }, colors: MuscleGroup.allCases.map(\.tint),
                           tint: settings.accentColor, summary: String(format: "Serie per gruppo muscolare: tu e %@".tr, friend))
                    .frame(height: 240)
                Text(verbatim: String(format: "Linea piena: tu. Tratteggiata: %@.".tr, friend)).mutedCaption()
            }
        }

        SectionHeader(title: "Esercizi in comune")
        if c.exercises.isEmpty {
            Text("Nessun esercizio fatto da tutti e due in questo periodo.").mutedCaption(Theme.Text.footnote).frame(maxWidth: .infinity)
        }
        ForEach(c.exercises, id: \.catalog) { e in
            GlassCard {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    Text(verbatim: Catalog.entry(id: e.catalog)?.name ?? e.name).font(Theme.Text.subhead.weight(.bold))
                    ForEach(lines(e), id: \.label) { l in
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            HStack {
                                Text(verbatim: l.label).mutedCaption(Theme.Text.footnote)
                                Spacer()
                                Text(verbatim: l.diff).font(Theme.Text.footnote.monospacedDigit())
                                    .foregroundStyle(l.sign > 0 ? Theme.positive : l.sign < 0 ? Theme.negative : Theme.textSecondary)
                            }
                            pair(l.a, l.fa, settings.accentColor)
                            pair(l.b, l.fb, Theme.textTertiary)
                        }
                    }
                }
            }
        }
    }

    private func legend(_ text: String, _ color: Color) -> some View {
        HStack(spacing: Theme.Space.s) {
            Capsule().fill(color).frame(width: 18, height: 3)
            Text(verbatim: text).font(Theme.Text.caption).lineLimit(1)
        }
    }

    private func pair(_ text: String, _ fraction: Double, _ color: Color) -> some View {
        HStack(spacing: Theme.Space.m) {
            Text(verbatim: text).font(Theme.Text.footnote.monospacedDigit()).frame(width: 96, alignment: .trailing)
            ProgressBar(fraction: fraction, tint: color)
        }
    }

    private func total(_ title: String, _ a: Double, _ b: Double, _ text: (Double) -> String) -> some View {
        let top = max(a, b)
        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(title.tr).mutedCaption()
            pair(text(a), top > 0 ? a / top : 0, settings.accentColor)
            pair(text(b), top > 0 ? b / top : 0, Theme.textTertiary)
        }
    }

    private struct Line { let label: String; let a: String; let b: String; let fa: Double; let fb: Double; let diff: String; let sign: Double }
    private static let order = ["oneRm", "best", "bestSetVolume"]

    /// Per ogni esercizio: 1RM, peso massimo (o l'equivalente del tipo), miglior serie, e gli altri record che avete tutti e due.
    private func lines(_ e: Comparison.Common) -> [Line] {
        let measure = Measure(raw: e.measure)
        func metric(_ k: String) -> ExerciseStats.Metric? { k == "best" ? ExerciseStats.bestKind(measure) : ExerciseStats.Metric(rawValue: k) }
        var mine = Dictionary(e.me.records.map { ($0.kind, $0.value) }, uniquingKeysWith: { a, _ in a })
        var his = Dictionary(e.friend.records.map { ($0.kind, $0.value) }, uniquingKeysWith: { a, _ in a })
        if e.me.oneRm > 0, mine["oneRm"] == nil { mine["oneRm"] = e.me.oneRm }
        if e.friend.oneRm > 0, his["oneRm"] == nil { his["oneRm"] = e.friend.oneRm }
        let rank = { (k: String) in Self.order.firstIndex(of: k) ?? 9 }
        let kinds = mine.keys.filter { his[$0] != nil && metric($0) != nil }.sorted { (rank($0), $0) < (rank($1), $1) }
        return kinds.prefix(4).map { k in
            let a = mine[k]!, b = his[k]!, m = metric(k)!
            let dv = k == "oneRm" ? e.delta.oneRm : e.delta.records[k] ?? a - b
            let top = max(a, b)
            return Line(label: m.title, a: m.text(a, unit: settings.unit), b: m.text(b, unit: settings.unit),
                        fa: top > 0 ? a / top : 0, fb: top > 0 ? b / top : 0,
                        diff: dv == 0 ? "=" : (dv > 0 ? "+" : "−") + m.text(abs(dv), unit: settings.unit), sign: dv)
        }
    }
}
