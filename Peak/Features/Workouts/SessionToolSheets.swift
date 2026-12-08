import SwiftUI

// Gli strumenti dell'allenamento in corso: durata e pausa (HEVY 1.14), riscaldamento in un colpo (1.10), dischi dalla tastiera (1.11).
// Stesso stile degli altri fogli (`SessionSheet`); le scritture passano da `SessionService`.

// MARK: - Durata e pausa

struct WorkoutTimeSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let workout: Workout

    /// Vale l'ultimo toccato: l'inizio oppure la durata (come sul web).
    private enum Touched { case start, duration }
    @State private var start: Date
    @State private var hours: Int
    @State private var minutes: Int
    @State private var touched: Touched?

    init(workout: Workout) {
        self.workout = workout
        let seconds = workout.seconds()
        _start = State(initialValue: workout.date)
        _hours = State(initialValue: min(23, seconds / 3600))
        _minutes = State(initialValue: (seconds % 3600) / 60)
    }

    var body: some View {
        SessionSheet(title: "Durata") {
            if workout.isActive {
                Button {
                    SessionService.setPaused(workout, !workout.isPaused)
                    Haptics.tap()
                    dismiss()
                } label: {
                    Label(workout.isPaused ? "Riprendi" : "Metti in pausa", systemImage: workout.isPaused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                .frame(minHeight: 44)
                Text(workout.isPaused ? "In pausa: la durata è ferma." : "In pausa la durata si ferma, il resto dell'allenamento resta com'è.")
                    .font(Theme.Text.caption)
                    .foregroundStyle(Theme.textTertiary)
            }

            DatePicker("Inizio", selection: $start, in: ...Date.now)
                .font(Theme.Text.subhead)
                .tint(settings.accentColor)
                .onChange(of: start) { touched = .start }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Durata").font(Theme.Text.subhead)
                Stepper(value: $hours, in: 0...23) { Text("\(hours) h").font(Theme.Text.body.monospacedDigit()) }
                    .onChange(of: hours) { touched = .duration }
                Stepper(value: $minutes, in: 0...59) { Text("\(minutes) min").font(Theme.Text.body.monospacedDigit()) }
                    .onChange(of: minutes) { touched = .duration }
                Text(workout.isActive ? "Cambiando la durata si sposta l'inizio." : "Cambiando la durata si sposta la fine.")
                    .font(Theme.Text.caption)
                    .foregroundStyle(Theme.textTertiary)
            }

            Button("Salva") {
                switch touched {
                case .start: SessionService.editTimes(workout, date: start, seconds: nil)
                case .duration: SessionService.editTimes(workout, date: nil, seconds: hours * 3600 + minutes * 60)
                case nil: break
                }
                Haptics.commit()
                dismiss()
            }
            .buttonStyle(SecondaryButtonStyle())
            .frame(minHeight: 44)
            .disabled(touched == nil)
        }
    }
}

// MARK: - Riscaldamento

/// «Aggiungi riscaldamento»: peso di arrivo, passi modificabili (si salvano nelle impostazioni), anteprima, «Inserisci».
/// Le righe finiscono in cima alla tabella (`SessionService.insertWarmup`).
struct WarmupSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise
    /// Il carico di arrivo proposto, in kg (`SessionService.warmupTarget`).
    let target: Double?
    let onInsert: ([(weight: Double, reps: Int)]) -> Void

    @State private var text = ""
    @State private var steps: [Warmup.Setting] = []

    private var unit: WeightUnit { settings.unit(for: exercise) }
    /// La sbarra, se l'esercizio si carica a dischi: il riscaldamento non scende sotto.
    private var barKg: Double {
        guard settings.plateCalculatorEnabled else { return 0 }
        let glyph = exercise.glyph ?? .suggested(for: exercise.name, group: exercise.muscleGroup)
        return Plates.barBase(glyph: glyph, name: exercise.name, barWeight: exercise.barWeight, plateLoaded: exercise.plateLoaded) ?? 0
    }

    /// La rampa sulla griglia dell'unità mostrata (in lb col passo in lb), riportata in kg.
    private var plan: [Warmup.Step] {
        guard let value = SessionNumber.parse(text), value > 0 else { return [] }
        let step = unit == .kg ? exercise.incrementStep : unit.displayStep(forKilograms: exercise.incrementStep)
        return Warmup.plan(for: exercise.measure, base: value, step: step, steps: steps, bar: (unit.fromKilograms(barKg) * 100).rounded() / 100)
            .map { Warmup.Step(percent: $0.percent, reps: $0.reps, weight: unit.toKilograms($0.weight)) }
    }

    var body: some View {
        SessionSheet(title: "Riscaldamento") {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Peso di arrivo (\(unit.symbol))").font(Theme.Text.subhead)
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .font(Theme.Text.title.monospacedDigit())
                    .padding(Theme.Space.m)
                    .glassSurface(radius: Theme.Radius.s)
                    .accessibilityLabel("Peso di arrivo")
            }

            Text("Passi").font(Theme.Text.subhead)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, _ in
                HStack(spacing: Theme.Space.s) {
                    Stepper(value: $steps[index].percent, in: 0...95, step: 5) {
                        Text(steps[index].percent == 0 ? "Sbarra" : "\(steps[index].percent)%").font(Theme.Text.body.monospacedDigit())
                    }
                    Stepper(value: $steps[index].reps, in: 1...30) {
                        Text("× \(steps[index].reps)").font(Theme.Text.body.monospacedDigit())
                    }
                    Button { steps.remove(at: index) } label: { Image(systemName: "minus.circle") }
                        .frame(width: 44, height: 44)
                        .accessibilityLabel("Togli il passo")
                }
            }
            if steps.count < Warmup.maxSteps {
                Button {
                    steps.append(Warmup.Setting(percent: min(95, (steps.last?.percent ?? 30) + 10), reps: max(1, (steps.last?.reps ?? 8) - 2)))
                } label: { Label("Aggiungi un passo", systemImage: "plus") }
                    .frame(minHeight: 44)
            }

            if !plan.isEmpty {
                Text("Anteprima").font(Theme.Text.subhead)
                ForEach(plan) { step in
                    HStack {
                        Text(step.percentLabel).foregroundStyle(Theme.textTertiary)
                        Spacer()
                        Text("\(Fmt.weight(step.weight, unit: unit)) × \(step.reps)").monospacedDigit()
                    }
                    .font(Theme.Text.body)
                }
            }

            Button("Inserisci") {
                if steps != settings.warmupSteps { settings.warmupSteps = steps }
                onInsert(plan.map { (weight: $0.weight, reps: $0.reps) })
                Haptics.commit()
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
            .frame(minHeight: 44)
            .disabled(plan.isEmpty)
        }
        .onAppear {
            steps = settings.warmupSteps
            if let target, target > 0 { text = Fmt.weightValue(target, unit: unit) }
        }
    }
}

// MARK: - Dischi

/// Il tasto «Dischi» sopra la tastiera: disegno della sbarra, sbarra e dischi da accendere e spegnere qui (si salvano nelle impostazioni),
/// e il carico più vicino quando quello scritto non si può montare.
struct PlatesSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise
    /// Il carico totale scritto, in kg.
    let total: Double
    let onPick: (Double) -> Void

    @State private var barKg: Double = 0

    private var unit: WeightUnit { settings.unit(for: exercise) }
    private struct Bar: Identifiable { let id: String; let name: String; let kg: Double }
    private var bars: [Bar] {
        var out = [Bar(id: "standard", name: "Sbarra", kg: Plates.defaultBar(for: unit))]
        let glyph = exercise.glyph ?? .suggested(for: exercise.name, group: exercise.muscleGroup)
        if let own = Plates.barBase(glyph: glyph, name: exercise.name, barWeight: exercise.barWeight, plateLoaded: exercise.plateLoaded),
           own > 0, !out.contains(where: { abs($0.kg - own) < 0.001 }) {
            out.append(Bar(id: "exercise", name: exercise.displayName, kg: own))
        }
        out += settings.bars.map { Bar(id: $0.id, name: $0.name, kg: $0.weight) }
        return out
    }
    /// Nell'unità mostrata, a due decimali: in lb i dischi sono numeri tondi e il confronto resta esatto.
    private func u(_ kg: Double) -> Double { (unit.fromKilograms(kg) * 100).rounded() / 100 }
    private var near: PlateNearest.Near {
        PlateNearest.near(total: u(total), bar: u(barKg), plates: settings.availablePlates.map(u))
    }

    var body: some View {
        SessionSheet(title: "Dischi") {
            Text(Fmt.weight(total, unit: unit)).font(Theme.Text.title.monospacedDigit())
            PlateBarView(load: Plates.load(total: total, bar: barKg, plates: settings.availablePlates), unit: unit, tint: settings.accentColor)

            if !near.exact {
                let nearestKg = unit.toKilograms(near.nearest)
                Button {
                    onPick(nearestKg)
                    Haptics.commit()
                    dismiss()
                } label: {
                    Text("Non si può montare: usa \(Fmt.weight(nearestKg, unit: unit))")
                }
                .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                .frame(minHeight: 44)
            }

            Text("Sbarra").font(Theme.Text.subhead)
            ForEach(bars) { bar in
                ChoiceRow(name: bar.name, text: Fmt.weight(bar.kg, unit: unit), selected: abs(bar.kg - barKg) < 0.001, action: { barKg = bar.kg }) {
                    Image(systemName: "minus").foregroundStyle(Theme.textSecondary)
                }
            }

            Text("Dischi").font(Theme.Text.subhead)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: Theme.Space.s)], spacing: Theme.Space.s) {
                ForEach(Plates.catalog(for: unit), id: \.self) { plate in
                    let isOn = settings.availablePlates.contains { abs($0 - plate) < 0.001 }
                    Button {
                        if isOn { settings.availablePlates.removeAll { abs($0 - plate) < 0.001 } } else { settings.availablePlates.append(plate) }
                    } label: {
                        Text(Fmt.weightValue(plate, unit: unit))
                            .font(Theme.Text.subhead.monospacedDigit())
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isOn ? PlateBarView.color(for: plate).opacity(0.3) : Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .onAppear {
            let glyph = exercise.glyph ?? .suggested(for: exercise.name, group: exercise.muscleGroup)
            barKg = Plates.barBase(glyph: glyph, name: exercise.name, barWeight: exercise.barWeight, plateLoaded: exercise.plateLoaded) ?? Plates.defaultBar(for: unit)
        }
    }
}
