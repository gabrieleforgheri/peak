import SwiftUI
import SwiftData
import Charts

struct ExerciseDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    let exercise: Exercise

    typealias ChartRange = Massimali.ChartRange

    @State private var showingNewRecord = false
    @State private var showingEditor = false
    @State private var showingMuscleDetail = false
    @State private var range: ChartRange = .all

    private var availableRanges: [ChartRange] {
        guard let earliest = records.map(\.date).min() else { return [.all] }
        let spanDays = max(0, Date().timeIntervalSince(earliest) / 86_400)
        return ChartRange.available(forSpanDays: spanDays)
    }

    private var tint: Color { exercise.muscleGroup.tint }

    private var records: [MaxRecord] { exercise.recordsByDateDesc }

    private var chartPoints: [ChartPoint] {
        let activeRange = availableRanges.contains(range) ? range : (availableRanges.first ?? .all)
        let cutoff = activeRange.days.map { Date().addingTimeInterval(-$0 * 86_400) }
        return records
            .filter { cutoff == nil || $0.date >= cutoff! }
            .sorted { $0.date < $1.date }
            .enumerated()
            .map { index, record in
                ChartPoint(
                    index: index,
                    date: record.date,
                    value: settings.unit.fromKilograms(record.weight),
                    isEstimated: record.isEstimated
                )
            }
    }

    private var warmupPlan: [Warmup.Step] { exercise.warmupPlan(unit: settings.unit) }

    /// Le serie eseguite in allenamento su questo macchinario, dalla più recente.
    private var recentSets: [WorkoutSet] {
        exercise.setList.sorted { $0.createdAt > $1.createdAt }
    }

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
                            Text(Fmt.weight(row.oneRm, unit: settings.unit)).font(Theme.rounded(15, .heavy))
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
            VStack(spacing: 14) {
                heroCard.appear(0)
                if settings.progressionEnabled, let next = exercise.progression(range: settings.repRange, unit: settings.unit) {
                    GlassCard(padding: 16) {
                        HStack {
                            SectionHeader(title: "Prossima volta")
                            Spacer()
                            Text(Fmt.setLine(weight: next.weight, reps: next.reps, unit: settings.unit))
                                .font(Theme.rounded(17, .bold))
                                .foregroundStyle(tint)
                        }
                    }
                    .appear(1)
                }
                leaderboardCard.appear(2)
                if !warmupPlan.isEmpty { warmupCard.appear(3) }
                if records.count >= 2 { chartCard.appear(4) }
                if !records.isEmpty { recordsCard(title: "Storico massimali", records: records).appear(5) }
                // una linea a parte, solo se ci sono massimali a un braccio
                if exercise.limbs == .either, !exercise.singleArmRecords.isEmpty {
                    VStack(spacing: 8) {
                        recordsCard(title: exercise.worksLegs ? "Massimale a una gamba" : "Massimale a un braccio", records: exercise.singleArmRecordsByDateDesc)
                        if let comparison = limbComparison {
                            Text(comparison)
                                .font(Theme.rounded(12, .medium))
                                .foregroundStyle(Theme.textTertiary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }
                    }
                    .appear(6)
                }
                if !recentSets.isEmpty { setsCard.appear(7) }
                if !exercise.notes.isEmpty { notesCard.appear(8) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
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
        .sheet(isPresented: $showingMuscleDetail) {
            MuscleDetailSheet(exercise: exercise)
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
                                Text("Sbarra \(Fmt.weight(exercise.barWeight, unit: settings.unit))")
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
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    CountText(value: best.weight) { Fmt.weightValue($0, unit: settings.unit) }
                                        .font(Theme.display(52))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(settings.unit.symbol)
                                        .font(Theme.rounded(18, .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                    Text("× \(best.reps)")
                                        .font(Theme.rounded(18, .semibold))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                HStack(spacing: 8) {
                                    Text("Massimale attuale · \(Fmt.date(best.date))")
                                        .font(Theme.rounded(12, .medium))
                                        .foregroundStyle(Theme.textTertiary)
                                    if let previous = exercise.bestWeight(before: best.date), previous > 0 {
                                        DeltaBadge(percent: (best.weight - previous) / previous * 100)
                                    }
                                }
                                if best.reps > 1 && best.estimatedOneRepMax > 0 {
                                    Text("≈ \(Fmt.weight(best.estimatedOneRepMax, unit: settings.unit)) di 1RM stimato")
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

                    if !exercise.figureMuscles.isEmpty {
                        Button {
                            showingMuscleDetail = true
                        } label: {
                            VStack(spacing: 5) {
                                ExerciseFigure(exercise: exercise, size: 68)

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
                        .accessibilityLabel("Mappa muscolare".tr)
                    }
                }

                Button {
                    showingNewRecord = true
                } label: {
                    Label("Aggiorna massimale", systemImage: "arrow.up.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle(tint: tint))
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
                            Text(Fmt.weightValue(step.weight, unit: settings.unit))
                                .font(Theme.display(22))
                                .foregroundStyle(Theme.textPrimary)
                                .minimumScaleFactor(0.6)
                                .lineLimit(1)
                            Text("\(settings.unit.symbol) × \(step.reps)")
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

                Text("Pesi sulla griglia del macchinario, a passi (\(Fmt.weight(settings.unit.toKilograms(settings.unit.displayStep(forKilograms: exercise.incrementStep)), unit: settings.unit))).")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    // MARK: - Grafico

    private var chartCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    SectionHeader(title: "Andamento")
                    Spacer()
                }

                if availableRanges.count > 1 {
                    Picker("Intervallo", selection: $range) {
                        ForEach(availableRanges) { Text(LocalizedStringKey($0.title)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if chartPoints.count >= 2 {
                    Chart(chartPoints) { point in
                        AreaMark(
                            x: .value("Misurazione", Double(point.index)),
                            y: .value("Carico", point.value)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [tint.opacity(0.35), tint.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .interpolationMethod(.monotone)

                        LineMark(
                            x: .value("Misurazione", Double(point.index)),
                            y: .value("Carico", point.value)
                        )
                        .foregroundStyle(tint)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .interpolationMethod(.monotone)

                        PointMark(
                            x: .value("Misurazione", Double(point.index)),
                            y: .value("Carico", point.value)
                        )
                        .foregroundStyle(point.isEstimated ? tint.opacity(0.55) : tint)
                        .symbolSize(point.isEstimated ? 28 : 55)
                    }
                    .drawIn()
                    .chartXScale(domain: xDomain)
                    .chartYScale(domain: yDomain)
                    .chartYAxis {
                        AxisMarks(position: .leading) { value in
                            AxisGridLine().foregroundStyle(Theme.stroke)
                            AxisValueLabel {
                                if let number = value.as(Double.self) {
                                    Text(number.formatted(.number.precision(.fractionLength(0))))
                                        .font(Theme.rounded(10, .medium))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: Stats.tickIndices(count: chartPoints.count).map(Double.init)) { value in
                            AxisValueLabel {
                                if let index = value.as(Double.self).map({ Int($0.rounded()) }), chartPoints.indices.contains(index) {
                                    Text(Fmt.shortDate(chartPoints[index].date))
                                        .font(Theme.rounded(10, .medium))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                        }
                    }
                    .frame(height: 190)

                    HStack(spacing: 14) {
                        LegendDot(color: tint, label: "Registrato")
                        LegendDot(color: tint.opacity(0.55), label: "Da allenamento")
                    }
                } else {
                    Text("Dati non sufficienti per questo intervallo")
                        .font(Theme.rounded(12, .medium))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .frame(height: 120)
                }
            }
        }
    }

    /// Un quarto di passo di respiro ai lati: senza, l'etichetta dell'ultima
    /// misurazione finisce mezza fuori dal riquadro.
    private var xDomain: ClosedRange<Double> {
        -0.5...(Double(Swift.max(chartPoints.count - 1, 1)) + 0.5)
    }

    private var yDomain: ClosedRange<Double> {
        let values = chartPoints.map(\.value)
        guard let min = values.min(), let max = values.max() else { return 0...100 }
        if min == max { return (min * 0.9)...(max * 1.1 + 1) }
        let padding = (max - min) * 0.18
        return Swift.max(0, min - padding)...(max + padding)
    }

    // MARK: - Storico record

    /// «Per gamba: 70 kg · a due 62,5 kg»: il massimale a un arto accanto alla metà di quello a due. Solo dove il peso
    /// è quello di un arto solo e non di un manico (manubri e cavi), cioè la pila unica.
    private var limbComparison: String? {
        guard !exercise.twoHandles, let one = exercise.singleArmBestRecord, let two = exercise.bestRecord else { return nil }
        let halved = Fmt.weight(two.weight / 2, unit: settings.unit)
        let limb = exercise.worksLegs ? "Per gamba".tr : "Per braccio".tr
        return "\(limb): \(Fmt.weight(one.weight, unit: settings.unit)) · \("a due".tr) \(halved)"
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
                            Text(Fmt.setLine(weight: record.weight, reps: record.reps, unit: settings.unit, singleArm: record.isOneLimbLine, group: exercise.muscleGroup))
                                .font(Theme.rounded(14, .semibold))
                                .foregroundStyle(Theme.textPrimary)
                            Text(Fmt.date(record.date) + (record.isEstimated ? " · da allenamento" : ""))
                                .font(Theme.rounded(11, .medium))
                                .foregroundStyle(Theme.textTertiary)
                        }

                        Spacer()

                        if record.reps > 1 && record.estimatedOneRepMax > 0 {
                            Text("≈ \(Fmt.weight(record.estimatedOneRepMax, unit: settings.unit))")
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

    // MARK: - Serie recenti

    private var setsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Serie in allenamento")

                MonthStack(
                    items: recentSets,
                    date: \.createdAt,
                    count: { $0 == 1 ? "1 serie" : "\($0) serie" }
                ) { set in
                    HStack(spacing: 10) {
                        if exercise.weightDisplay == "relative", !exercise.perSide, exercise.barWeight > 0 {
                            let relWeight = max(0, set.weight - exercise.barWeight)
                            HStack(spacing: 4) {
                                Text(Fmt.setLine(weight: relWeight, reps: set.reps, unit: settings.unit, singleArm: set.isOneLimbLine, group: exercise.muscleGroup))
                                Text("(tot. \(Fmt.weight(set.weight, unit: settings.unit)))")
                                    .font(Theme.rounded(11, .medium))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .font(Theme.rounded(14, .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        } else {
                            Text(Fmt.setLine(weight: set.weight, reps: set.reps, unit: settings.unit, singleArm: set.isOneLimbLine, group: exercise.muscleGroup))
                                .font(Theme.rounded(14, .semibold))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        if set.isPersonalRecord { PRBadge() }
                        if set.isWarmup {
                            Text("riscaldamento")
                                .font(Theme.rounded(11, .medium))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Spacer()
                        Text(Fmt.relativeDay(set.createdAt))
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var notesCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Note")
                Text(exercise.notes)
                    .font(Theme.rounded(14, .regular))
                    .foregroundStyle(Theme.textSecondary)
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

// MARK: - Supporto

struct ChartPoint: Identifiable {
    let id = UUID()
    /// Posizione sull'asse: una misurazione, un passo. I giorni senza allenamento
    /// non esistono nel grafico, altrimenti disegnerebbero solo righe piatte.
    let index: Int
    let date: Date
    let value: Double
    var isEstimated: Bool = false
}

struct LegendDot: View {
    let color: Color
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(Theme.rounded(10, .medium))
                .foregroundStyle(Theme.textTertiary)
        }
    }
}
