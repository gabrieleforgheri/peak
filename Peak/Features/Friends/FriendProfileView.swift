import SwiftUI
import SwiftData
import Charts

/// Il profilo di un amico: i suoi massimali (confrontati ai tuoi) e le sue schede, che si copiano fra le tue.
struct FriendProfileView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    @Query private var exercises: [Exercise]

    let person: FriendPerson

    @State private var profile: FriendProfileData?
    @State private var failed = false
    @State private var copiedMessage: String?
    @State private var confirmRemove = false
    @State private var stats: FriendStats?
    @State private var workouts: [FeedItem]?
    @State private var next: String?
    @State private var metric = 0 // 0 allenamenti, 1 volume, 2 tempo

    /// Silenziare: l'impostazione (sincronizzata) che il server legge per non mandarti avvisi di questa persona.
    private var muted: Binding<Bool> {
        Binding(get: { settings.mutedFriends.contains { $0.lowercased() == person.username.lowercased() } }, set: { on in
            let rest = settings.mutedFriends.filter { $0.lowercased() != person.username.lowercased() }
            settings.mutedFriends = on ? rest + [person.username] : rest
        })
    }

    /// Il tuo miglior 1RM per voce del catalogo, per il confronto.
    private var mine: [String: Double] {
        var out: [String: Double] = [:]
        for e in exercises where !e.catalogID.isEmpty && !e.isArchived {
            var best = e.twoArmRecords.map(\.estimatedOneRepMax).max() ?? 0
            best = max(best, e.setList.filter { !$0.isWarmup && !$0.isOneLimbLine }.map(\.estimatedOneRepMax).max() ?? 0)
            if best > 0 { out[e.catalogID] = max(out[e.catalogID] ?? 0, best) }
        }
        return out
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                if let profile {
                    if let stats { activity(stats).appear(0) }
                    NavigationLink { CompareView(person: person) } label: { Label("Confronta", systemImage: "chart.bar.xaxis") }
                        .buttonStyle(SecondaryButtonStyle())
                    GlassCard {
                        Toggle(isOn: muted) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Silenzia gli avvisi").font(Theme.Text.subhead)
                                Text("Niente avvisi per i suoi mi piace e commenti.").mutedCaption()
                            }
                        }
                        .tint(settings.accentColor)
                    }

                    SectionHeader(title: "Allenamenti").padding(.top, Theme.Space.s)
                    workoutList

                    SectionHeader(title: "Massimali").padding(.top, Theme.Space.s)
                    if profile.maxes.isEmpty {
                        note("Ancora nessun massimale.")
                    } else {
                        GlassCard(padding: Theme.Space.xs) {
                            VStack(spacing: 0) {
                                ForEach(Array(profile.maxes.enumerated()), id: \.offset) { i, m in
                                    maxRow(m)
                                    if i < profile.maxes.count - 1 { Divider().overlay(Theme.stroke) }
                                }
                            }
                        }
                        .appear(0)
                    }

                    SectionHeader(title: "Schede").padding(.top, Theme.Space.s)
                    if profile.templates.isEmpty {
                        note("Nessuna scheda condivisa.")
                    } else {
                        ForEach(Array(profile.templates.enumerated()), id: \.element.id) { i, t in templateCard(t).appear(i + 1) }
                    }

                    Button(role: .destructive) { confirmRemove = true } label: { Label("Togli dagli amici", systemImage: "person.badge.minus") }
                        .buttonStyle(SecondaryButtonStyle()).padding(.top, Theme.Space.m)
                } else if failed {
                    note("Non riesco a caricare questo profilo.")
                } else {
                    ProgressView().tint(settings.accentColor).frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground(settings.accentColor)
        .navigationTitle("@\(person.username)")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard let api = SyncService.shared.peakAPI else { failed = true; return }
            async let s = try? api.friendStats(person.id)
            async let w = try? api.friendWorkouts(person.id, cursor: nil)
            do { profile = try await api.profile(person.id) } catch { failed = true }
            stats = await s
            let page = await w
            workouts = page?.workouts ?? []
            next = page?.next
        }
        .alert(copiedMessage ?? "", isPresented: Binding(get: { copiedMessage != nil }, set: { if !$0 { copiedMessage = nil } })) {
            Button("Ok", role: .cancel) {}
        }
        .confirmationDialog("Togliere @\(person.username) dagli amici?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Togli", role: .destructive) {
                Task {
                    try? await SyncService.shared.peakAPI?.removeFriend(person.id)
                    await SocialStore.shared.reload()
                    dismiss()
                }
            }
            Button("Annulla", role: .cancel) {}
        }
    }

    // MARK: - Attività e allenamenti (9.4)

    private func activity(_ st: FriendStats) -> some View {
        let values: [(Date, Double)] = st.weeks.map { w in
            (Statistics.localDate(w.week), metric == 0 ? w.workouts : metric == 1 ? w.volume : w.seconds)
        }
        return GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack(spacing: Theme.Space.xl) {
                    number("Allenamenti condivisi", "\(st.shared.workouts)")
                    number("Serie", "\(st.shared.sets)")
                    number("Ultimo", st.shared.last.map { Fmt.relativeDay(Date(timeIntervalSince1970: $0 / 1000)) } ?? "–")
                }
                Picker("Metrica", selection: $metric) {
                    Text("Allenamenti").tag(0)
                    Text("Volume").tag(1)
                    Text("Tempo").tag(2)
                }
                .pickerStyle(.segmented)
                Chart(values, id: \.0) { v in
                    BarMark(x: .value("Settimana", v.0, unit: .weekOfYear), y: .value("Attività", v.1))
                        .foregroundStyle(settings.accentColor.gradient)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.xs / 2, style: .continuous))
                }
                .chartYAxis(.hidden)
                .chartXAxis { AxisMarks(values: .stride(by: .month)) { AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
                .frame(height: 120)
                .accessibilityLabel("Attività delle ultime 12 settimane")
            }
        }
    }

    private func number(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).mutedCaption()
            Text(verbatim: value).font(Theme.Text.subhead.weight(.bold).monospacedDigit())
        }
    }

    @ViewBuilder
    private var workoutList: some View {
        if let workouts {
            if workouts.isEmpty {
                note("Nessun allenamento condiviso.")
            } else {
                GlassCard(padding: Theme.Space.xs) {
                    VStack(spacing: 0) {
                        ForEach(Array(workouts.enumerated()), id: \.element.id) { i, w in
                            NavigationLink { FriendWorkoutView(ref: WorkoutRef(owner: w.owner.id, uuid: w.uuid)) } label: { workoutRow(w) }
                                .buttonStyle(.plain)
                            if i < workouts.count - 1 { Divider().overlay(Theme.stroke) }
                        }
                    }
                }
                if next != nil {
                    Button("Carica altri") { Task { await more() } }.buttonStyle(SecondaryButtonStyle())
                }
            }
        } else {
            ProgressView().tint(settings.accentColor).frame(maxWidth: .infinity)
        }
    }

    private func workoutRow(_ w: FeedItem) -> some View {
        HStack(spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: w.name).font(Theme.Text.subhead.weight(.bold)).lineLimit(1)
                Text(verbatim: Fmt.relativeDay(w.ended) + " · " + (w.sets == 1 ? "1 serie" : "\(w.sets) serie").tr
                     + (w.volume > 0 ? " · " + Fmt.volume(w.volume, unit: settings.unit) : "")).mutedCaption().lineLimit(1)
            }
            Spacer(minLength: Theme.Space.s)
            Label { Text(verbatim: "\(w.likes.n)") } icon: { Image(systemName: "heart") }.font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
            Image(systemName: "chevron.right").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
        }
        .padding(Theme.Space.s)
        .contentShape(Rectangle())
    }

    private func more() async {
        guard let api = SyncService.shared.peakAPI, let page = try? await api.friendWorkouts(person.id, cursor: next) else { return }
        workouts = (workouts ?? []) + page.workouts
        next = page.next
    }

    private func note(_ text: String) -> some View {
        Text(text).mutedCaption(Theme.Text.footnote).frame(maxWidth: .infinity).padding(.vertical, Theme.Space.m)
    }

    private func maxRow(_ m: SharedMax) -> some View {
        let entry = Catalog.entry(id: m.catalog)
        let me = m.catalog.isEmpty ? nil : mine[m.catalog]
        let diff = me.map { Int(((m.oneRm - $0) / $0 * 100).rounded()) }
        return HStack(spacing: Theme.Space.m) {
            Circle().fill((entry?.muscleGroup ?? .core).tint).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: entry?.name ?? m.name).font(Theme.Text.subhead.weight(.bold)).lineLimit(1)
                Text((entry != nil && entry?.name != m.name ? "\(m.name) · " : "") + Fmt.relativeDay(m.date))
                    .mutedCaption().lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(Fmt.setLine(weight: m.weight, reps: m.reps, unit: settings.unit)).font(Theme.Text.footnote.weight(.bold))
                if let diff, diff != 0 {
                    Text(diff > 0 ? "\(diff)% sopra di te" : "\(-diff)% sotto di te").mutedCaption()
                }
            }
        }
        .padding(.horizontal, Theme.Space.s).padding(.vertical, Theme.Space.s)
    }

    private func templateCard(_ t: SharedTemplate) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack {
                    Text(t.name).font(Theme.Text.subhead.weight(.bold))
                    Spacer()
                    Text(t.rows.count == 1 ? "1 esercizio" : "\(t.rows.count) esercizi").mutedCaption()
                }
                ForEach(Array(t.rows.enumerated()), id: \.offset) { _, r in
                    HStack {
                        Text(verbatim: Catalog.entry(id: r.catalog)?.name ?? r.name).font(Theme.Text.footnote.weight(.medium)).lineLimit(1)
                        Spacer()
                        Text(target(r)).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                Button("Copia nelle mie schede") { copy(t) }.buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private func target(_ r: SharedRow) -> String {
        let reps = r.repsMax == 0 ? "" : (r.repsMin == r.repsMax ? "\(r.repsMax)" : "\(r.repsMin)–\(r.repsMax)")
        return (r.sets > 0 ? "\(r.sets)×" : "") + reps
    }

    private func copy(_ shared: SharedTemplate) {
        Programs.copyShared(name: shared.name, rows: shared.rows, context: context, settings: settings)
        Haptics.success()
        copiedMessage = "Giorno copiato fra i tuoi."
    }
}
