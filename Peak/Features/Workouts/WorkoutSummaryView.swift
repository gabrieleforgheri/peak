import SwiftUI
import SwiftData

/// Riepilogo di fine sessione, con i record ottenuti.
struct WorkoutSummaryView: View {
    /// I muscoli di tutti gli esercizi della seduta, senza doppioni.
    private var workoutMuscles: [MuscleId] {
        var seen = Set<MuscleId>()
        var out: [MuscleId] = []
        for exercise in workout.exercisesInOrder {
            for muscle in exercise.figureMuscles where !seen.contains(muscle) {
                seen.insert(muscle)
                out.append(muscle)
            }
        }
        return out
    }
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query private var exercises: [Exercise]
    @Query(sort: \Workout.date, order: .reverse) private var allWorkouts: [Workout]
    @State private var showingSaveTemplate = false
    @State private var sharing: ShareCard?
    @State private var side = AnatomyView.front

    // I dettagli si salvano da soli: l'allenamento è già chiuso e salvato da «Termina», qui non c'è un tasto «Salva».
    @State private var name = ""
    @State private var note = ""
    @State private var photos: [String] = []
    @State private var friends = false
    @State private var detailsLoaded = false
    /// La prima volta si chiede chi può vedere gli allenamenti; finché non si risponde vale «solo io».
    @State private var asking = false
    @State private var change: (template: WorkoutTemplate, changes: Plan.Changes)?

    // La festa: ogni pezzo parte spento e `play` lo accende lungo la sequenza (una volta sola).
    @State private var played = false
    @State private var heroIn = false
    @State private var tilesIn = false
    @State private var counted = false
    @State private var daysFilled = 0
    @State private var ringTick = 0
    @State private var goalFilled = 0
    @State private var goalReached = false
    @State private var flameTick = 0
    @State private var streakRolled = false
    @State private var streakBadge = false
    @State private var medalsFilled = false
    @State private var tierUp = false
    @State private var recordsIn = false
    @State private var trophyTick = 0
    @State private var heroBurst = 0
    @State private var goalBurst = 0

    let workout: Workout
    let onDone: () -> Void

    /// Tutto quello che il riepilogo mostra e che costa un giro sul database: si calcola una volta
    /// sola (i dati non cambiano mentre il riepilogo è aperto) e poi si disegna da qui.
    private struct Snapshot {
        /// I giorni della settimana con un allenamento (0 = lunedì) e il giorno di questo allenamento.
        let days: Set<Int>
        let today: Int
        let goal: Int
        /// Gli allenamenti della settimana, questo compreso.
        let thisWeek: Int
        let streakNow: Int
        let streakBefore: Int
        /// Le medaglie che questo allenamento ha fatto salire: dopo e prima.
        let movedMedals: [(after: Medal, before: Medal)]
        let records: [WorkoutSet]
        /// Quanti allenamenti conclusi fino a questo, compreso: «Il tuo N° allenamento».
        let nth: Int
        /// Gli ultimi 7 giorni fino a quello dell'allenamento: lettera e se ci si è allenati; poi i totali.
        let last7: [(label: String, on: Bool)]
        let last7Workouts: Int
        let last7Volume: Double
        let last7Sets: Int
    }

    /// Fissata alla prima comparsa; fino ad allora si calcola al volo, così il primo disegno è già completo.
    @State private var cached: Snapshot?

    /// 0 = lunedì.
    private func weekday(_ d: Date) -> Int { (Calendar.current.component(.weekday, from: d) + 5) % 7 }

    private func makeSnapshot() -> Snapshot {
        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let done = allWorkouts.filter { !$0.isActive && $0.date <= workout.date }
        let start = calendar.dateInterval(of: .weekOfYear, for: workout.date)?.start ?? workout.date
        let week = done.filter { $0.date >= start }
        let end = Calendar.current.startOfDay(for: workout.date)
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0 - 6, to: end) }
        let byDay = days.map { d in done.filter { Calendar.current.isDate($0.date, inSameDayAs: d) } }
        let last7 = byDay.flatMap { $0 }
        let friends = SocialStore.shared.friendCount
        let before = Medals.at(workouts: allWorkouts, exercises: exercises, friends: friends, until: workout.date, inclusive: false)
        let after = Medals.at(workouts: allWorkouts, exercises: exercises, friends: friends, until: workout.date, inclusive: true)
        return Snapshot(
            days: Set(week.map { weekday($0.date) }),
            today: weekday(workout.date),
            goal: settings.weeklyGoal > 0 ? settings.weeklyGoal : Stats.weeklyGoal(workouts: done, now: workout.date),
            thisWeek: week.count,
            streakNow: Stats.weeklyStreak(workouts: done, now: workout.date),
            streakBefore: Stats.weeklyStreak(workouts: done.filter { $0.uuid != workout.uuid }, now: workout.date),
            movedMedals: zip(after, before).filter { $0.value > $1.value }.map { ($0, $1) },
            records: RecordService.personalRecords(in: workout),
            nth: done.count,
            last7: zip(days, byDay).map { ($0.formatted(.dateTime.weekday(.narrow)), !$1.isEmpty) },
            last7Workouts: last7.count,
            last7Volume: last7.reduce(0) { $0 + $1.totalVolume },
            last7Sets: last7.reduce(0) { $0 + $1.workingSetCount }
        )
    }

    // MARK: - I dettagli

    /// Appena finito (meno di 10 minuti): solo allora si chiede chi lo vede e se aggiornare il giorno di partenza.
    private var justFinished: Bool { workout.endedAt.map { Date().timeIntervalSince($0) < 600 } ?? false }

    private func loadDetails() {
        guard !detailsLoaded else { return } // tornando dalla fotocamera non si tocca quello che si è scelto
        detailsLoaded = true
        name = workout.name
        note = workout.note
        photos = workout.photoShas
        friends = workout.visibilityRaw == "friends"
        guard justFinished else { return }
        change = WorkoutService.templateChanges(workout, context: context)
        // senza account non c'è nessuno a cui farlo vedere
        asking = settings.defaultVisibility.isEmpty && SyncService.shared.isConnected
    }

    private func persist() {
        guard detailsLoaded else { return }
        let before = Set(workout.photoShas)
        WorkoutService.apply(.init(name: name, note: note, photos: photos, friends: friends, date: nil, seconds: nil), to: workout)
        try? context.save()
        for sha in before.subtracting(photos) { ProgressPhotoActions.dropIfUnused(sha, in: context) }
    }

    private func answer(_ value: Bool) {
        settings.defaultVisibility = value ? "friends" : "me"
        friends = value
        asking = false
    }

    private var detailsSection: some View {
        VStack(spacing: Theme.Space.m) {
            StatsSection(title: "Dettagli") {
                GlassCard {
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        TextField(text: $name) { Text(verbatim: Fmt.dateTime(workout.date)) }
                            .font(Theme.Text.headline).textInputAutocapitalization(.sentences).submitLabel(.done).accessibilityLabel("Nome")
                            .onChange(of: name) { if name.count > 80 { name = String(name.prefix(80)) }; persist() }
                        Divider()
                        TextField("Com'è andata?", text: $note, axis: .vertical)
                            .font(Theme.Text.body).lineLimit(2...8).accessibilityLabel("Descrizione")
                            .onChange(of: note) { if note.count > 2000 { note = String(note.prefix(2000)) }; persist() }
                    }
                }
            }
            StatsSection(title: "Foto") { WorkoutPhotosRow(photos: photos) { photos = $0; persist() } }
            StatsSection(title: "Chi può vederlo") {
                Picker("Chi può vederlo", selection: $friends) {
                    Text("Solo io").tag(false)
                    Text("Amici").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: friends) { persist() }
            }
            if let change {
                GlassCard {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text("Aggiornare il giorno «\(change.template.name)»?").font(Theme.Text.headline)
                        Text(verbatim: WorkoutService.changeLine(change.changes)).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                        HStack(spacing: Theme.Space.s) {
                            Button("Tieni l'originale") { self.change = nil }.buttonStyle(SecondaryButtonStyle())
                            Button("Aggiorna") {
                                WorkoutService.update(change.template, from: workout, context: context)
                                Haptics.commit()
                                self.change = nil
                            }
                            .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                        }
                    }
                }
            }
        }
    }

    // MARK: - La sequenza

    private func pause(_ seconds: Double) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }

    /// La festa, a partire dalla comparsa (t in secondi): 0 eroe, coriandoli e suono · 0,25 tessere e numeri · 0,8 i giorni della
    /// settimana uno a uno (ogni giorno una nota più alta) · le capsule dell'obiettivo · obiettivo raggiunto · serie di settimane ·
    /// medaglie · record. Ogni gruppo parte dopo il colpo principale del suono precedente. Se la vista sparisce a metà
    /// (tasto «Fine») il task si ferma da solo: lo stato che resta non viene più disegnato.
    @MainActor
    private func play(_ snap: Snapshot) async {
        guard !played else { return }
        played = true

        // la Home non rifà la festa di quello che il riepilogo sta per mostrare
        let weekStart = Celebrated.weekStart(of: workout.date)
        if weekStart == Celebrated.weekStart() {
            Celebrated.streak = snap.streakNow
            Celebrated.store(week: snap.thisWeek, start: weekStart)
        }
        if reduceMotion { counted = true } // i numeri si vedono già finali

        do {
            // 0,0
            heroIn = true
            heroBurst += 1
            SoundFX.play(.finish)

            // 0,25
            try await pause(0.25)
            tilesIn = true
            if !reduceMotion { withAnimation(.smooth(duration: 0.8)) { counted = true } }

            // 0,8: i giorni allenati, in ordine di settimana
            try await pause(0.55)
            for k in snap.days.sorted().indices {
                daysFilled = k + 1
                SoundFX.playDay(k)
                Haptics.tap()
                try await pause(0.14)
            }
            ringTick += 1
            try await pause(0.2)

            // le capsule dell'obiettivo
            let n = snap.thisWeek
            if n > 0 {
                let step = min(0.1, 0.7 / Double(n))
                for k in 1...n {
                    goalFilled = k
                    try await pause(step)
                }
            }
            if snap.thisWeek >= snap.goal, snap.thisWeek - 1 < snap.goal {
                try await pause(0.1)
                goalReached = true
                goalBurst += 1
                SoundFX.play(.goal)
                Haptics.success()
                try await pause(0.5)
            }

            // la serie di settimane
            if snap.streakNow > snap.streakBefore {
                flameTick += 1
                streakBadge = true
                if reduceMotion { streakRolled = true } else { withAnimation(.smooth(duration: 0.8)) { streakRolled = true } }
                SoundFX.play(.streak)
                Haptics.commit()
                try await pause(0.55)
            }

            // le medaglie: le barre salgono, poi il livello nuovo
            if !snap.movedMedals.isEmpty {
                medalsFilled = true
                if snap.movedMedals.contains(where: { $0.after.tier > $0.before.tier }) {
                    try await pause(0.5)
                    tierUp = true
                    SoundFX.play(.medal)
                    Haptics.commit()
                    try await pause(0.5)
                } else {
                    try await pause(0.4)
                }
            }

            // i record
            if !snap.records.isEmpty {
                recordsIn = true
                trophyTick += 1
                SoundFX.play(.record)
                Haptics.personalRecord()
            }
        } catch {
            // interrotta (la vista è sparita): niente da sistemare
        }
    }

    // MARK: - Pezzi

    private func weekCard(_ snap: Snapshot) -> some View {
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols // da domenica
        let letters = (1...7).map { symbols[$0 % 7] }
        let order = snap.days.sorted()
        let reached = snap.thisWeek >= snap.goal
        // se è stato questo allenamento a raggiungerlo, la scritta cambia al momento della festa
        let showReached = reached && (goalReached || snap.thisWeek - 1 >= snap.goal)
        let streakShown = snap.streakNow > snap.streakBefore && !streakRolled ? snap.streakBefore : snap.streakNow
        return GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Image(systemName: "flame.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(settings.accentColor)
                        .bounce(trigger: flameTick, peak: 1.3, wobble: 10)
                    Text("\(streakShown)").font(Theme.rounded(24, .heavy))
                        .contentTransition(.numericText(value: Double(streakShown)))
                    Text(snap.streakNow == 1 ? "settimana di fila" : "settimane di fila")
                        .font(Theme.rounded(13, .medium)).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if snap.streakNow > snap.streakBefore { PRBadge(text: "+1").pop(streakBadge, from: 0.6) }
                }
                HStack {
                    ForEach(0..<7, id: \.self) { i in
                        VStack(spacing: 4) {
                            DayDot(
                                on: snap.days.contains(i) && (order.firstIndex(of: i) ?? 0) < daysFilled,
                                isToday: i == snap.today,
                                ringTick: ringTick
                            )
                            Text(letters[i]).font(Theme.rounded(10, .medium)).foregroundStyle(Theme.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(showReached ? "Obiettivo raggiunto!" : "Obiettivo della settimana")
                            .font(Theme.rounded(12, .medium)).foregroundStyle(showReached ? Theme.positive : Theme.textSecondary)
                            .id(showReached)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.8, anchor: .leading).combined(with: .opacity))
                        Spacer()
                        Text("\(goalFilled) / \(snap.goal)").font(Theme.rounded(13, .bold))
                            .contentTransition(.numericText(value: Double(goalFilled)))
                            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: goalFilled)
                    }
                    .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.35), value: showReached)
                    HStack(spacing: 6) {
                        ForEach(0..<max(1, snap.goal), id: \.self) { k in
                            let filled = k < goalFilled
                            Capsule().fill(Color.white.opacity(0.1)).frame(height: 12)
                                .overlay {
                                    Capsule().fill(settings.accentColor)
                                        .scaleEffect(x: filled || reduceMotion ? 1 : 0.3, anchor: .leading)
                                        .opacity(filled ? 1 : 0)
                                }
                        }
                    }
                    .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0.15), value: goalFilled)
                    if snap.thisWeek > snap.goal {
                        Text("+\(snap.thisWeek - snap.goal) oltre l'obiettivo").font(Theme.rounded(11, .medium)).foregroundStyle(Theme.textTertiary)
                            .enter(goalFilled >= snap.thisWeek, offset: 4)
                    }
                }
            }
        }
    }

    private func medalsCard(_ snap: Snapshot) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Medaglie")
                ForEach(Array(snap.movedMedals.enumerated()), id: \.element.after.id) { index, pair in
                    let leveled = pair.after.tier > pair.before.tier
                    let from = leveled ? 0 : pair.before.progress
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: pair.after.kind.symbol).foregroundStyle(settings.accentColor)
                            Text(pair.after.kind.title).font(Theme.rounded(14, .bold))
                            Spacer()
                            if leveled { PRBadge(text: ["", "BRONZO", "ARGENTO", "ORO"][pair.after.tier]).pop(tierUp, from: 0.6) }
                        }
                        // la barra sale dal valore di prima a quello di adesso, una dopo l'altra
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.1))
                                Capsule().fill(settings.accentColor.opacity(0.55)).frame(width: geo.size.width * from)
                                Capsule().fill(settings.accentColor)
                                    .frame(width: geo.size.width * (medalsFilled ? pair.after.progress : from))
                                    .mask(Rectangle().padding(.leading, geo.size.width * from))
                            }
                        }
                        .frame(height: 8)
                        .animation(.easeOut(duration: 0.6).delay(0.15 * Double(index)), value: medalsFilled)
                    }
                }
            }
        }
    }

    // MARK: - Le schede da scorrere (7.2): ognuna si condivide come immagine

    private enum Slide { case records, week, muscles, exercises, compare }

    /// Gli esercizi che esistono ancora, con le loro serie.
    private var byExercise: [(exercise: Exercise, sets: [WorkoutSet])] {
        workout.exerciseSets.compactMap { e in e.exercise.map { ($0, e.sets) } }
    }

    private func numbers(_ snap: Snapshot) -> [ShareCard.Stat] {
        [.init(value: workout.duration.map { Fmt.duration($0) } ?? "-", label: "Durata".tr), .init(value: Fmt.volume(workout.totalVolume, unit: settings.unit), label: "Volume".tr),
         .init(value: "\(workout.workingSetCount)", label: "Serie".tr), .init(value: "\(workout.exercisesInOrder.count)", label: "Esercizi".tr)]
    }

    /// Come `share()` in web/src/pages/Summary.svelte.
    private func shareCard(_ kind: Slide, _ snap: Snapshot) -> ShareCard {
        let sub = workout.titleText
        let title = "Il tuo \(snap.nth)° allenamento".tr
        switch kind {
        case .records:
            return ShareCard(title: "Record di oggi".tr, subtitle: sub, stats: [.init(value: "\(snap.records.count)", label: "Record".tr)],
                             list: snap.records.map { .init(label: $0.exercise?.displayName ?? "Esercizio rimosso".tr, value: recordLine($0)) })
        case .week:
            return ShareCard(title: "Ultimi 7 giorni".tr, subtitle: sub, stats: [.init(value: "\(snap.last7Workouts)", label: "Allenamenti".tr),
                             .init(value: Fmt.volume(snap.last7Volume, unit: settings.unit), label: "Volume".tr), .init(value: "\(snap.last7Sets)", label: "Serie".tr)])
        case .muscles:
            return ShareCard(title: title, subtitle: sub, stats: numbers(snap), listTitle: "Muscoli lavorati".tr,
                             list: workout.musclePercent.prefix(6).map { .init(label: MuscleStyle.name($0.muscle.rawValue), value: "\($0.percent)%") })
        case .exercises:
            return ShareCard(title: title, subtitle: sub, listTitle: "Esercizi".tr,
                             list: byExercise.map { .init(label: $0.exercise.displayName, value: workout.bestSetText($0.sets, settings)) })
        case .compare:
            return ShareCard(title: "Hai sollevato \(Fmt.volume(workout.totalVolume, unit: settings.unit))".tr, subtitle: sub,
                             stats: [.init(value: workout.liftText ?? "", label: "Come questi".tr)])
        }
    }

    private func recordLine(_ set: WorkoutSet) -> String {
        Fmt.setLine(weight: set.weight, reps: set.reps, unit: settings.unit(for: set.exercise), singleArm: set.isOneLimbLine, group: set.exercise?.muscleGroup)
    }

    /// Una scheda: titolo, tasto di condivisione, contenuto. Larga quasi quanto la pagina, così si vede che ce n'è un'altra.
    private func slide<C: View>(_ title: String, _ kind: Slide, _ snap: Snapshot, tint: Color? = nil, @ViewBuilder _ content: () -> C) -> some View {
        GlassCard(tint: tint) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                HStack {
                    SectionHeader(title: title)
                    Button { sharing = shareCard(kind, snap) } label: {
                        Image(systemName: "square.and.arrow.up").font(Theme.Text.subhead).frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Condividi questa scheda")
                }
                content()
                Spacer(minLength: 0)
            }
        }
        .containerRelativeFrame(.horizontal) { width, _ in min(width * 0.88, 420) }
    }

    private func slides(_ snap: Snapshot) -> some View {
        let muscles = workout.musclePercent
        let exercises = byExercise
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                if !snap.records.isEmpty {
                    slide("Record di oggi", .records, snap, tint: Theme.positive) {
                        ForEach(Array(snap.records.enumerated()), id: \.element.id) { index, set in
                            HStack(spacing: Theme.Space.s) {
                                Text(verbatim: set.exercise?.displayName ?? "Esercizio rimosso".tr).font(Theme.Text.subhead.weight(.semibold)).lineLimit(1)
                                Spacer(minLength: Theme.Space.s)
                                Text(verbatim: recordLine(set)).font(Theme.Text.footnote.monospacedDigit()).foregroundStyle(Theme.textSecondary).lineLimit(1)
                                PRBadge(text: "PR")
                            }
                            .enter(recordsIn, offset: 12, delay: 0.06 * Double(index))
                        }
                    }
                }
                slide("Ultimi 7 giorni", .week, snap) {
                    HStack {
                        ForEach(Array(snap.last7.enumerated()), id: \.offset) { _, d in
                            VStack(spacing: Theme.Space.xs) {
                                DayDot(on: d.on, isToday: false, ringTick: 0)
                                Text(verbatim: d.label).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    Text(verbatim: [(snap.last7Workouts == 1 ? "1 allenamento" : "\(snap.last7Workouts) allenamenti").tr, Fmt.volume(snap.last7Volume, unit: settings.unit),
                                    (snap.last7Sets == 1 ? "1 serie" : "\(snap.last7Sets) serie").tr].joined(separator: " · "))
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                }
                if !muscles.isEmpty {
                    slide("Muscoli lavorati", .muscles, snap) {
                        HStack(alignment: .center, spacing: Theme.Space.l) {
                            MuscleFigureView(muscles: workoutMuscles, view: side, zoom: false).frame(width: 96)
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                ForEach(muscles.prefix(5), id: \.muscle) { row in
                                    HStack {
                                        Text(verbatim: MuscleStyle.name(row.muscle.rawValue)).lineLimit(1)
                                        Spacer(minLength: Theme.Space.s)
                                        Text(verbatim: "\(row.percent)%").fontWeight(.bold).monospacedDigit()
                                    }
                                    .font(Theme.Text.footnote)
                                }
                                Button(side == .front ? "Vedi di schiena" : "Vedi di fronte") { side = side == .front ? .back : .front }
                                    .font(Theme.Text.caption.weight(.semibold)).foregroundStyle(settings.accentColor).frame(minHeight: 44)
                            }
                        }
                    }
                }
                if !exercises.isEmpty {
                    slide("Esercizi", .exercises, snap) {
                        ForEach(Array(exercises.prefix(6).enumerated()), id: \.offset) { _, e in
                            HStack {
                                Text(verbatim: e.exercise.displayName).font(Theme.Text.subhead.weight(.semibold)).lineLimit(1)
                                Spacer(minLength: Theme.Space.s)
                                Text(verbatim: workout.bestSetText(e.sets, settings)).font(Theme.Text.footnote.monospacedDigit()).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                        }
                        if exercises.count > 6 {
                            Text(verbatim: "e altri \(exercises.count - 6)".tr).font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
                if let lift = workout.liftText {
                    slide("Quanto hai sollevato", .compare, snap) {
                        VStack(alignment: .leading, spacing: Theme.Space.xs) {
                            Text(verbatim: Fmt.volume(workout.totalVolume, unit: settings.unit)).font(Theme.Text.headline)
                            Text(verbatim: "come".tr).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                            Text(verbatim: lift).font(Theme.Text.title.weight(.heavy)).lineLimit(2).minimumScaleFactor(0.7)
                        }
                    }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .contentMargins(.horizontal, Theme.Space.l, for: .scrollContent)
        .padding(.horizontal, -Theme.Space.l)
        .accessibilityLabel("Schede del riepilogo")
    }

    private func hero(_ snap: Snapshot) -> some View {
        VStack(spacing: 6) {
            Image(systemName: snap.records.isEmpty ? "checkmark.circle.fill" : "trophy.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(snap.records.isEmpty ? settings.accentColor : Theme.positive)
                .pop(heroIn, from: 0.6, rotation: -12)
                .bounce(trigger: trophyTick, peak: 1.2, wobble: 8)
                .padding(.top, 12)
            Text(snap.records.isEmpty ? "Allenamento concluso" : "Nuovi massimali!")
                .font(Theme.rounded(24, .bold))
                .foregroundStyle(Theme.textPrimary)
                .enter(heroIn, offset: 8, delay: 0.08)
            Text(verbatim: "Il tuo \(snap.nth)° allenamento".tr)
                .font(Theme.rounded(12, .medium))
                .foregroundStyle(Theme.textTertiary)
                .enter(heroIn, offset: 8, delay: 0.14)
        }
        .padding(.bottom, 4)
        .confettiSpot("hero")
    }

    var body: some View {
        let snap = cached ?? makeSnapshot()
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero(snap)

                    // le tessere entrano a cascata (60 ms) e i numeri scorrono fino al valore vero
                    HStack(spacing: 10) {
                        StatTile(
                            symbol: "clock",
                            title: "Durata",
                            value: workout.duration.map { Fmt.duration($0) } ?? "—",
                            tint: settings.accentColor
                        )
                        .enter(tilesIn, delay: 0)
                        StatTile(
                            symbol: "scalemass",
                            title: "Volume",
                            value: Fmt.volume(counted ? workout.totalVolume : 0, unit: settings.unit),
                            tint: settings.accentColor
                        )
                        .enter(tilesIn, delay: 0.06)
                    }

                    HStack(spacing: 10) {
                        StatTile(
                            symbol: "list.number",
                            title: "Serie",
                            value: "\(counted ? workout.workingSetCount : 0)",
                            tint: settings.accentColor
                        )
                        .enter(tilesIn, delay: 0.12)
                        StatTile(
                            symbol: "dumbbell",
                            title: "Esercizi",
                            value: "\(counted ? workout.exercisesInOrder.count : 0)",
                            tint: settings.accentColor
                        )
                        .enter(tilesIn, delay: 0.18)
                    }

                    slides(snap)
                    weekCard(snap).confettiSpot("week").zIndex(1)
                    if !snap.movedMedals.isEmpty { medalsCard(snap) }


                    detailsSection

                    if !workout.setList.isEmpty {
                        Button {
                            showingSaveTemplate = true
                        } label: {
                            Label("Salva come giorno", systemImage: "list.bullet")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, 4)
                    }

                    Button {
                        dismiss()
                        onDone()
                    } label: {
                        Text("Fine")
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                    .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .confettiLayer(["hero": heroBurst, "week": goalBurst])
            .screenBackground(settings.accentColor)
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled()
            .onAppear { cached = snap; loadDetails() }
            .sheet(isPresented: $asking) {
                SessionSheet(title: "Chi può vedere i tuoi allenamenti?", detents: [.medium]) {
                    Text("Lo chiediamo una volta. Il valore vale per quelli nuovi e lo cambi in ogni allenamento; quelli vecchi restano privati.")
                        .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                    Button { answer(false) } label: { Label("Solo io", systemImage: "person") }.buttonStyle(SecondaryButtonStyle())
                    Button { answer(true) } label: { Label("I miei amici", systemImage: "person.2") }.buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                }
            }
            .task { await play(snap) }
            .sheet(item: $sharing) { ShareImageSheet(card: $0) }
            .sheet(isPresented: $showingSaveTemplate) {
                let known = Set(exercises.map(\.uuid))
                TemplateEditorView(initialName: workout.name, initialItems: workout.items(.done, exists: { known.contains($0) }))
            }
        }
    }
}

/// Un giorno della settimana: il cerchio si riempie con un piccolo rimbalzo quando `on` diventa vero; l'anello di oggi pulsa.
private struct DayDot: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let on: Bool
    let isToday: Bool
    let ringTick: Int

    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.black.opacity(0.8))
            .opacity(on ? 1 : 0)
            .scaleEffect(on || reduceMotion ? 1 : 0.4)
            .frame(width: 34, height: 34)
            .background(Circle().fill(on ? settings.accentColor : Color.white.opacity(0.08)))
            .bounce(trigger: on ? 1 : 0, peak: 1.2)
            .overlay(
                Circle().strokeBorder(settings.accentColor.opacity(isToday ? 0.8 : 0), lineWidth: 2).padding(-3)
                    .bounce(trigger: ringTick, peak: 1.25)
            )
            .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.3, bounce: 0.15), value: on)
    }
}
