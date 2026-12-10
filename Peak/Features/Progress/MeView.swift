import SwiftUI
import SwiftData

/// Il tuo profilo (HEVY 3.1), nell'ordine di Me di Hevy: nome e numeri, obiettivo e medaglie, il grafico dell'attività per settimana,
/// quattro pulsanti (Statistiche, Esercizi, Misure, Calendario), poi i propri allenamenti dal più recente. Come `Me.svelte`.
/// In alto a destra le impostazioni. Le pagine si aprono con `NavigationLink` a destinazione: così non si dichiara due volte lo
/// stesso `navigationDestination` nella pila (le pagine dell'esercizio e dell'allenamento ne hanno uno loro).
struct MeView: View {
    @Environment(AppSettings.self) private var settings

    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.date, order: .reverse) private var finished: [Workout]

    private let nav = AppNav.shared
    private let insights = Insights.shared
    private let social = SocialStore.shared
    private let sync = SyncService.shared
    private let statistics = StatisticsStore.shared

    @State private var showSettings = false
    @State private var choosingGoal = false
    @State private var completing: ProfileSteps?
    @Query(sort: \BodyWeightEntry.date, order: .reverse) private var weights: [BodyWeightEntry]

    private var hasTrainingData: Bool { (insights.stats?.finished ?? 0) > 0 || !insights.latestRecords.isEmpty }

    private var fullName: String { sync.credentials?.name ?? "" }
    private func medals(_ s: HomeStats) -> [Medal] {
        Medals.list(MedalInput(
            sessions: s.finished, records: s.recordCount, streak: s.streak, volumeKg: s.totalVolume,
            bestOneRm: s.bestOneRm, machines: s.machinesUsed, friends: social.friendCount,
            sets: s.totalSets, heaviestKg: s.heaviestVolume
        ))
    }

    var body: some View {
        NavigationStack {
            content
                .screenBackground(settings.accentColor)
                .toolbar(.hidden, for: .navigationBar)
        }
        .fullScreenCover(isPresented: $showSettings) { SettingsView() }
        .sheet(item: $completing) { p in
            ProfileSetupView(steps: p.steps, draft: ProfileDraft(settings: settings, lastWeight: weights.first?.weight))
        }
        .fullScreenCover(isPresented: $choosingGoal) {
            GoalPickerView(current: settings.weeklyGoal, suggested: insights.stats?.goal ?? 3) { choosingGoal = false }
        }
    }

    private var header: some View {
        HStack(spacing: Theme.Space.m) {
            Text(String(fullName.first ?? "P").uppercased())
                .font(Theme.Text.display)
                .foregroundStyle(Theme.bg)
                .frame(width: 64, height: 64)
                .background(Circle().fill(LinearGradient(colors: [settings.accentColor, settings.accentColor.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .shadow(color: settings.accentColor.opacity(0.35), radius: 10, y: 6)
                .accessibilityHidden(true)
            Text(fullName.isEmpty ? "Me" : fullName).font(Theme.Text.title).lineLimit(1).minimumScaleFactor(0.6)
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(Theme.Text.body)
                    .frame(width: 44, height: 44)
                    .glassSurface(radius: 22)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.textPrimary)
            .accessibilityLabel("Impostazioni")
        }
        .padding(.top, Theme.Space.s)
        .appear(0)
    }

    /// 11.8: finché manca qualcosa fra sesso, anno, altezza e peso; apre le stesse pagine del primo avvio, solo per quello che manca.
    @ViewBuilder
    private var profileCard: some View {
        let percent = ProfileFacts.percent(sex: settings.sex, birthYear: settings.birthYear, height: settings.height, hasWeight: !weights.isEmpty)
        if percent < 100 {
            Button { completing = ProfileSteps(steps: ProfileStep.missing(settings, hasWeight: !weights.isEmpty)) } label: {
                GlassCard {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        HStack {
                            Text("Completa il profilo").font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                        }
                        Text("Profilo completo al \(percent)%").font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                        ProgressView(value: Double(percent), total: 100).tint(settings.accentColor)
                    }
                }
            }
            .buttonStyle(PressStyle())
            .appear(1)
        }
    }

    private var friendsButton: some View {
        Button { nav.tab = .friends } label: {
            Label(social.friendCount > 0 ? (social.friendCount == 1 ? "1 amico" : "\(social.friendCount) amici") : "Aggiungi amici", systemImage: "person.2")
                .font(Theme.Text.subhead)
                .frame(maxWidth: .infinity, minHeight: 50)
                .glassSurface(radius: Theme.Radius.m)
        }
        .buttonStyle(PressStyle())
        .foregroundStyle(Theme.textPrimary)
        .appear(1)
    }

    private func overview(_ s: HomeStats) -> some View {
        func cell(_ symbol: String, _ value: Double, _ label: String, format: @escaping (Double) -> String = { String(Int($0.rounded())) }) -> some View {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: symbol).font(Theme.Text.headline).foregroundStyle(settings.accentColor).frame(width: 26)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    CountText(value: value, format: format).font(Theme.Text.title).lineLimit(1).minimumScaleFactor(0.6)
                    Text(label).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
        }
        return GlassCard {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.m), GridItem(.flexible())], alignment: .leading, spacing: Theme.Space.l) {
                cell("flame", Double(s.streak), "Settimane di fila")
                cell("dumbbell", Double(s.finished), "Allenamenti")
                cell("scalemass", s.totalVolume, "Sollevati") { Fmt.volume($0, unit: settings.unit) }
                cell("trophy", Double(s.recordCount), "Record")
            }
        }
    }

    /// L'obiettivo della settimana: si cambia da qui, come nell'Allenamento.
    private func goalCard(_ s: HomeStats) -> some View {
        let goal = settings.weeklyGoal
        return Button { choosingGoal = true } label: {
            GlassCard {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: "target").font(Theme.Text.title).foregroundStyle(settings.accentColor)
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text(goal > 0 ? "Obiettivo della settimana" : "Scegli un obiettivo settimanale").font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                        if goal > 0 {
                            HStack(spacing: Theme.Space.xs) {
                                ForEach(0..<goal, id: \.self) { k in
                                    Capsule().fill(k < s.weekSessions ? settings.accentColor : Theme.cardStrong).frame(maxWidth: 40).frame(height: 6)
                                }
                            }
                            .accessibilityHidden(true)
                        }
                    }
                    Spacer(minLength: 0)
                    if goal > 0 { Text("\(s.weekSessions) / \(goal)").font(Theme.Text.headline).foregroundStyle(Theme.textPrimary) }
                    Image(systemName: "chevron.right").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                }
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(goal > 0 ? "Obiettivo: \(s.weekSessions) su \(goal) questa settimana. Cambia".tr : "Scegli un obiettivo settimanale".tr)
    }

    private func section<Content: View>(_ title: String, trailing: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionHeader(title: title, trailing: trailing).padding(.top, Theme.Space.xs)
            content()
        }
        .appear()
    }

    private func pageButton<Page: View>(_ title: String, symbol: String, @ViewBuilder page: @escaping () -> Page) -> some View {
        NavigationLink(destination: page) { pageLabel(title, symbol) }
            .buttonStyle(PressStyle())
    }

    private func pageLabel(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: symbol).font(Theme.Text.title).foregroundStyle(settings.accentColor).frame(width: 28)
            Text(title).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(Theme.Space.m)
        .frame(maxWidth: .infinity, minHeight: 56)
        .glassSurface(radius: Theme.Radius.m)
        .contentShape(Rectangle())
    }

    /// I quattro pulsanti sotto l'attività: due per riga.
    private var pageButtons: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.m), GridItem(.flexible())], spacing: Theme.Space.m) {
            pageButton("Statistiche", symbol: "chart.bar.xaxis") { StatisticsView() }
            Button { nav.tab = .machines } label: { pageLabel("Esercizi", "dumbbell") }
                .buttonStyle(PressStyle())
            pageButton("Misure", symbol: "ruler") { MeasurementsView() }
            pageButton("Calendario", symbol: "calendar") { TrainingCalendarView() }
        }
        .accessibilityElement(children: .contain)
        .appear()
    }

    /// Il peso corporeo si registra anche senza aver mai fatto un allenamento: i pulsanti e la lista stanno sempre a schermo.
    private var content: some View {
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                header

                profileCard

                if let s = insights.stats, hasTrainingData {
                    section("Panoramica") {
                        overview(s)
                        goalCard(s)
                    }
                    let medalList = medals(s)
                    let totals = Medals.totals(medalList)
                    section("Medaglie", trailing: "\(totals.earned) / \(totals.total)") { MedalsCard(medals: medalList) }
                }

                section("Attività", trailing: "ultime 12 settimane") { MeActivityCard(digests: statistics.digests, generation: statistics.generation) }

                pageButtons

                friendsButton

                if finished.isEmpty {
                    emptyHint
                } else {
                    section("Allenamenti") {
                        MonthStack(items: finished, date: \.date, count: { $0 == 1 ? "1 allenamento" : "\($0) allenamenti" }) { workout in
                            NavigationLink { WorkoutDestination(workout: workout) } label: { MeWorkoutRow(workout: workout) }
                                .buttonStyle(PressStyle())
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
    }

    private var emptyHint: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Label("Ancora nessun allenamento", systemImage: "chart.line.uptrend.xyaxis")
                    .font(Theme.Text.subhead)
                    .foregroundStyle(Theme.textPrimary)
                Text("Qui compariranno gli allenamenti conclusi.")
                    .font(Theme.Text.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

/// Un allenamento nell'elenco di Me: nome o giorno, record, durata, serie e volume. Come la riga di `Me.svelte`.
private struct MeWorkoutRow: View {
    @Environment(AppSettings.self) private var settings
    let workout: Workout

    private var prCount: Int { workout.setList.filter(\.isPersonalRecord).count }

    var body: some View {
        GlassCard(padding: Theme.Space.m) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack(spacing: Theme.Space.s) {
                    Text(workout.name.isEmpty ? Fmt.relativeDay(workout.date) : workout.name).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    if prCount > 0 { PRBadge(text: "\(prCount) PR") }
                    Spacer(minLength: 0)
                    if let duration = workout.duration { Text(Fmt.duration(duration)).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary) }
                }
                HStack(spacing: Theme.Space.l) {
                    MiniStat(value: "\(workout.workingSetCount)", label: "serie")
                    MiniStat(value: Fmt.volume(workout.totalVolume, unit: settings.unit), label: "volume")
                    Spacer(minLength: 0)
                    if !workout.name.isEmpty { Text(Fmt.relativeDay(workout.date)).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary) }
                }
            }
        }
    }
}

/// Le pagine di «Completa il profilo» come elemento del foglio.
private struct ProfileSteps: Identifiable {
    let steps: [ProfileStep]
    var id: String { steps.map(\.rawValue).joined(separator: ",") }
}
