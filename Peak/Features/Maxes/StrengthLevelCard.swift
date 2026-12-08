import SwiftUI

/// Il livello di forza (HEVY 2.6): solo panca, squat e stacco con bilanciere. Indicativo: soglie nostre, in multipli del peso corporeo
/// (`common/strength.json`). Come `ExStrength.svelte`. Sesso e anno di nascita sono facoltativi e privati.
struct StrengthLevelCard: View {
    let exercise: Exercise
    /// L'unità di questo esercizio (HEVY 1.17): la sua, altrimenti quella generale. I dati restano in kg.
    private var unit: WeightUnit { settings.unit(for: exercise) }
    let oneRm: Double
    /// L'ultima pesata, in kg; 0 se non c'è.
    let bodyKg: Double
    let tint: Color

    @Environment(AppSettings.self) private var settings
    @AppStorage("strengthHintDismissed") private var hintDismissed = false
    @State private var showingSettings = false

    private var applies: Bool { StrengthTables.table?.lifts[exercise.catalogID] != nil }
    private var known: Bool { !settings.sex.isEmpty && settings.birthYear > 0 }

    private var result: ExerciseStats.StrengthResult? {
        guard let table = StrengthTables.table else { return nil }
        return ExerciseStats.strengthLevel(table, lift: exercise.catalogID, sex: settings.sex, birthYear: settings.birthYear,
                                           year: Calendar.current.component(.year, from: Date()), bodyKg: bodyKg, oneRmKg: oneRm)
    }

    private func name(_ level: ExerciseStats.Level) -> String {
        switch level {
        case .beginner: return "Principiante".tr
        case .intermediate: return "Intermedio".tr
        case .advanced: return "Avanzato".tr
        case .elite: return "Élite".tr
        }
    }

    var body: some View {
        if applies {
            if !known {
                if !hintDismissed {
                    GlassCard {
                        HStack(alignment: .top, spacing: Theme.Space.s) {
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                Text("Vuoi sapere a che livello sei? Indica sesso e anno di nascita nelle impostazioni.").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                                Button { showingSettings = true } label: { Text("Apri le impostazioni").font(Theme.Text.footnote).foregroundStyle(tint) }
                            }
                            Spacer(minLength: Theme.Space.s)
                            Button { hintDismissed = true } label: { Image(systemName: "xmark").font(Theme.Text.footnote).foregroundStyle(Theme.textTertiary) }
                                .accessibilityLabel("Non mostrare più")
                        }
                    }
                    .sheet(isPresented: $showingSettings) { BodyProfileSheet() }
                }
            } else if bodyKg <= 0 {
                note("Per il livello di forza serve il tuo peso corporeo: registralo nella scheda Me.")
            } else if let result {
                let idx = ExerciseStats.Level.allCases.firstIndex(of: result.level) ?? 0
                GlassCard {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        HStack {
                            SectionHeader(title: "Livello di forza")
                            Text(name(result.level)).font(Theme.Text.footnote).foregroundStyle(tint)
                        }
                        HStack(spacing: Theme.Space.xs) {
                            ForEach(Array(ExerciseStats.Level.allCases.enumerated()), id: \.offset) { i, _ in
                                Capsule().fill(i <= idx ? tint : Theme.cardStrong).frame(height: Theme.Space.s)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Livello \(idx + 1) su 4: \(name(result.level))")
                        Text("1RM stimato \(Fmt.weight(oneRm, unit: unit)) · \(result.ratio.formatted(.number.precision(.fractionLength(0...2))))× il tuo peso")
                            .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                        if let next = result.next {
                            Text("Per diventare \(name(next.level)) servono circa \(Fmt.weight(next.kg, unit: unit)) di 1RM.").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary)
                        }
                        Text("Indicativo: soglie approssimative nostre, per sesso ed età. Non sono un giudizio.").font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                    }
                }
            } else if oneRm <= 0 {
                note("Il livello di forza compare con la prima serie vera.")
            }
        }
    }

    private func note(_ text: String) -> some View {
        GlassCard { Text(text).font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary) }
    }
}

/// Sesso e anno di nascita (facoltativi, privati: servono solo al livello di forza e restano sul tuo account).
struct BodyProfileSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section {
                    Picker("Sesso", selection: $settings.sex) {
                        Text("Non indicato").tag("")
                        Text("Uomo").tag("m")
                        Text("Donna").tag("f")
                    }
                    Picker("Anno di nascita", selection: $settings.birthYear) {
                        Text("Non indicato").tag(0)
                        ForEach((1900...min(2025, Calendar.current.component(.year, from: Date()))).reversed(), id: \.self) { Text(verbatim: String($0)).tag($0) }
                    }
                } footer: {
                    Text("Servono solo al livello di forza. Restano privati: non li vede nessun amico.")
                }
            }
            .navigationTitle("Livello di forza")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fatto") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}
