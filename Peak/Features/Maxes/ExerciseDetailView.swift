import SwiftUI
import SwiftData
import Charts

struct ExerciseDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    let exercise: Exercise
    /// L'unità di questo esercizio (HEVY 1.17): la sua, altrimenti quella generale. I dati restano in kg.
    private var unit: WeightUnit { settings.unit(for: exercise) }

    @Query private var weights: [BodyWeightEntry]

    /// Le tre schede in alto (HEVY fase 2): andamento e record, un allenamento per card, come si fa.
    private enum Tab: String, CaseIterable, Identifiable {
        case summary = "Riepilogo", history = "Storico", howTo = "Come si fa"
        var id: String { rawValue }
    }

    private struct PageKey: Hashable { var oneLimb: Bool; var sets: Int; var records: Int; var saves: Int }

    @State private var showingNewRecord = false
    @State private var showingEditor = false
    @State private var tab: Tab = .summary
    /// Dove il macchinario si fa nei due modi: la linea a un arto è separata.
    @State private var oneLimb = false
    @State private var page = ExercisePageData.empty
    @State private var workouts: [String: Workout] = [:]
    @State private var saves = 0

    private var tint: Color { exercise.muscleGroup.tint }

    private var records: [MaxRecord] { exercise.recordsByDateDesc }

    private var hasArmLine: Bool { exercise.limbs == .either && (!exercise.singleArmRecords.isEmpty || exercise.setList.contains { $0.isOneLimbLine }) }
    private var line: Bool { hasArmLine && oneLimb }
    private var bodyKg: Double { weights.max { $0.date < $1.date }?.weight ?? 0 }

    private var warmupPlan: [Warmup.Step] { exercise.warmupPlan(unit: unit) }

    @State private var board: [BoardRow]?

    /// La classifica con gli amici: solo per i macchinari del catalogo, e solo se hai degli amici.
    @ViewBuilder
    private var leaderboardCard: some View {
        if exercise.catalogID.isEmpty {
            GlassCard(padding: 16) {
                Text("Per la classifica con gli amici collega questo macchinario al catalogo (Modifica → Catalogo).")
                    .font(Theme.rounded(12, .medium)).foregroundStyle(Theme.textTertiary)
            }
        } else if SocialStore.shared.friendCount > 0, let board, board.count > 1 {
            GlassCard(padding: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "Classifica amici")
                    ForEach(Array(board.enumerated()), id: \.element.id) { i, row in
                        HStack {
                            Text("\(i + 1)").font(Theme.rounded(14, .heavy)).foregroundStyle(i == 0 ? tint : Theme.textTertiary).frame(width: 22, alignment: .leading)
                            Text(row.isMe ? "Tu" : "@\(row.username)").font(Theme.rounded(15, row.isMe ? .heavy : .semibold))
                            Spacer()
                            Text(Fmt.weight(row.oneRm, unit: unit)).font(Theme.rounded(15, .heavy))
                            Text("1RM").font(Theme.rounded(11, .medium)).foregroundStyle(Theme.textTertiary)
                        }
                    }
                    Text("1RM stimato dalle serie migliori.").font(Theme.rounded(10, .medium)).foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.m) {
                Picker("Scheda", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                switch tab {
                case .summary: summary
                case .history: ExerciseHistoryTab(exercise: exercise, tint: tint)
                case .howTo: ExerciseHowToTab(exercise: exercise, tint: tint)
                }
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.bottom, Theme.Space.xl)
        }
        .task(id: PageKey(oneLimb: line, sets: exercise.setList.count, records: exercise.recordList.count, saves: saves)) {
            // una volta per ogni cambio dei dati, fuori dal corpo della vista
            let entries = exercise.statEntries(oneLimb: line), manual = exercise.statManual(oneLimb: line), measure = exercise.measure
            workouts = exercise.workoutsByID
            page = await Task.detached(priority: .userInitiated) { ExercisePageData.make(entries: entries, manual: manual, measure: measure) }.value
        }
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in saves += 1 }
        .navigationDestination(for: Workout.self) { WorkoutDestination(workout: $0) }
        .screenBackground(settings.accentColor)
        .task(id: exercise.catalogID) {
            board = nil
            guard !exercise.catalogID.isEmpty, let api = SyncService.shared.peakAPI else { return }
            await SocialStore.shared.refresh()
            board = try? await api.board(catalog: exercise.catalogID)
        }
        .navigationTitle(exercise.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingEditor = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("Modifica macchinario")
            }
        }
        .sheet(isPresented: $showingNewRecord) {
            EditMaxSheet(exercise: exercise)
        }
        .sheet(isPresented: $showingEditor) {
            ExerciseEditorView(exercise: exercise) { dismiss() }
        }
    }

    /// La scheda Riepilogo: massimale, grafico subito sotto, poi livello di forza, classifica, cosa fare e i record.
    @ViewBuilder private var summary: some View {
        heroCard.appear(0)
        if hasArmLine {
            Picker("Linea", selection: $oneLimb) {
                Text(exercise.muscleGroup.side(.two)).tag(false)
                Text(exercise.muscleGroup.side(.one)).tag(true)
            }
            .pickerStyle(.segmented)
        }
        ExerciseChartCard(exercise: exercise, data: page, workouts: workouts, tint: tint).appear(1)
        StrengthLevelCard(exercise: exercise, oneRm: page.oneRm, bodyKg: bodyKg, tint: tint).appear(2)
        leaderboardCard.appear(3)
        if settings.progressionEnabled, let next = exercise.progression(range: settings.repRange, unit: unit) {
            GlassCard(padding: 16) {
                HStack {
                    SectionHeader(title: "Prossima volta")
                    Spacer()
                    Text(Fmt.setLine(weight: next.weight, reps: next.reps, unit: unit))
                        .font(Theme.Text.headline)
                        .foregroundStyle(tint)
                }
            }
            .appear(4)
        }
        if !warmupPlan.isEmpty { warmupCard.appear(5) }
        ExerciseRecordsCard(exercise: exercise, data: page, workouts: workouts, oneLimb: line, tint: tint).appear(6)
        if !records.isEmpty { recordsCard(title: "Storico massimali", records: records).appear(7) }
        // una linea a parte, solo se ci sono massimali a un braccio
        if exercise.limbs == .either, !exercise.singleArmRecords.isEmpty {
            VStack(spacing: Theme.Space.s) {
                recordsCard(title: exercise.worksLegs ? "Massimale a una gamba" : "Massimale a un braccio", records: exercise.singleArmRecordsByDateDesc)
                if let comparison = limbComparison {
                    Text(comparison)
                        .font(Theme.Text.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.Space.xs)
                }
            }
            .appear(8)
        }
    }

    // MARK: - Testata

    private var heroCard: some View {
        GlassCard(padding: 20, tint: tint) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            MuscleGroupChip(group: exercise.muscleGroup)
                            if exercise.limbs == .one {
                                Text(exercise.worksLegs ? "Una gamba" : "Un braccio")
                                    .font(Theme.rounded(11, .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            if exercise.perSide {
                                Text("Per lato")
                                    .font(Theme.rounded(11, .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            if exercise.barWeight > 0 {
                                Text("Sbarra \(Fmt.weight(exercise.barWeight, unit: unit))")
                                    .font(Theme.rounded(11, .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            if exercise.barWeight > 0, exercise.weightDisplay == "relative", !exercise.perSide {
                                Text("Dischi")
                                    .font(Theme.rounded(11, .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            if let best = exercise.bestRecord, best.isEstimated {
                                Text("da allenamento")
                                    .font(Theme.rounded(11, .medium))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }

                        if let best = exercise.bestRecord {
                            VStack(alignment: .leading, spacing: 4) {
                                if exercise.measure != .weightReps {
                                    Text(verbatim: ExerciseText.max(exercise, best, unit: unit))
                                        .font(Theme.display(34))
                                        .foregroundStyle(Theme.textPrimary)
                                } else { HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    CountText(value: best.weight) { Fmt.weightValue($0, unit: unit) }
                                        .font(Theme.display(52))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(unit.symbol)
                                        .font(Theme.rounded(18, .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                    Text("× \(best.reps)")
                                        .font(Theme.rounded(18, .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                } }
                                HStack(spacing: 8) {
                                    Text("Massimale attuale · \(Fmt.date(best.date))")
                                        .font(Theme.rounded(12, .medium))
                                        .foregroundStyle(Theme.textTertiary)
                                    if let previous = exercise.bestWeight(before: best.date), previous > 0 {
                                        DeltaBadge(percent: (best.weight - previous) / previous * 100)
                                    }
                                }
                                if best.reps > 1 && best.estimatedOneRepMax > 0 {
                                    Text("≈ \(Fmt.weight(best.estimatedOneRepMax, unit: unit)) di 1RM stimato")
                                        .font(Theme.rounded(11, .medium))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("—")
                                    .font(Theme.display(52))
                                    .foregroundStyle(Theme.textTertiary)
                                Text("Nessun massimale registrato")
                                    .font(Theme.rounded(12, .medium))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    let animated = ExerciseAnimations.shared.has(exercise.catalogID)
                    if animated || !exercise.figureMuscles.isEmpty {
                        Button {
                            tab = .howTo
                        } label: {
                            VStack(spacing: 5) {
                                if animated {
                                    // La GIF (sfondo bianco) al posto della figura; «Muscoli» sotto apre «Come si fa».
                                    ExerciseAnimationView(catalogID: exercise.catalogID, animated: true, size: 88)
                                        .background(Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
                                } else {
                                    ExerciseFigure(exercise: exercise, size: 68)
                                }

                                HStack(spacing: 3) {
                                    Text("Muscoli".tr)
                                        .font(Theme.rounded(11, .semibold))
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .foregroundStyle(exercise.muscleGroup.tint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(exercise.muscleGroup.tint.opacity(0.14), in: Capsule())
                            }
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("Come si fa".tr)
                    }
                }

                if ExerciseText.manualMax(exercise) {
                    Button {
                        showingNewRecord = true
                    } label: {
                        Label("Aggiorna massimale", systemImage: "arrow.up.circle.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: tint))
                }
            }
            .background {
                ExerciseCardBackground(exercise: exercise)
                    .padding(-20)
            }
        }
    }

    // MARK: - Riscaldamento

    private var warmupCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Riscaldamento consigliato", trailing: "sul massimale reale")

                HStack(spacing: 8) {
                    ForEach(warmupPlan) { step in
                        VStack(spacing: 4) {
                            Text(step.percentLabel)
                                .font(Theme.rounded(10, .bold))
                                .foregroundStyle(tint)
                            Text(Fmt.weightValue(step.weight, unit: unit))
                                .font(Theme.display(22))
                                .foregroundStyle(Theme.textPrimary)
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                            Text("\(unit.symbol) × \(step.reps)")
                                .font(Theme.rounded(11, .medium))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .strokeBorder(tint.opacity(0.22), lineWidth: 1)
                        )
                    }
                }

                Text("Pesi sulla griglia del macchinario, a passi (\(Fmt.weight(unit.toKilograms(unit.displayStep(forKilograms: exercise.incrementStep)), unit: unit))).")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    // MARK: - Storico record

    /// «Per gamba: 70 kg · a due 62,5 kg»: il massimale a un arto accanto alla metà di quello a due. Solo dove il peso
    /// è quello di un arto solo e non di un manico (manubri e cavi), cioè la pila unica.
    private var limbComparison: String? {
        guard !exercise.twoHandles, let one = exercise.singleArmBestRecord, let two = exercise.bestRecord else { return nil }
        let halved = Fmt.weight(two.weight / 2, unit: unit)
        let limb = exercise.worksLegs ? "Per gamba".tr : "Per braccio".tr
        return "\(limb): \(Fmt.weight(one.weight, unit: unit)) · \("a due".tr) \(halved)"
    }

    private func recordsCard(title: String, records: [MaxRecord]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: title, trailing: "\(records.count)")

                MonthStack(
                    items: records,
                    date: \.date,
                    count: { $0 == 1 ? "1 massimale" : "\($0) massimali" },
                    dividers: true
                ) { record in
                    HStack(spacing: 12) {
                        Circle()
                            .fill(record.isEstimated ? tint.opacity(0.45) : tint)
                            .frame(width: 8, height: 8)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(ExerciseText.max(exercise, record, unit: unit))
                                .font(Theme.rounded(14, .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(Fmt.date(record.date) + (record.isEstimated ? " · da allenamento".tr : ""))
                                .font(Theme.rounded(11, .medium))
                                .foregroundStyle(Theme.textTertiary)
                        }

                        Spacer()

                        if record.reps > 1 && record.estimatedOneRepMax > 0 {
                            Text("≈ \(Fmt.weight(record.estimatedOneRepMax, unit: unit))")
                                .font(Theme.rounded(12, .semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }

                        Button {
                            delete(record)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func delete(_ record: MaxRecord) {
        withAnimation {
            RecordService.delete(record, context: context)
        }
        Haptics.warning()
    }
}

