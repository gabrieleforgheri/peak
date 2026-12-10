import SwiftUI
import SwiftData

/// Impostazioni → Allenamento: timer di recupero, progressione e calcolatore dischi.
struct TrainingSettingsView: View {
    @Environment(AppSettings.self) private var settings

    @State private var newBarName = ""
    @State private var newBarWeight = ""

    var body: some View {
        SettingsPage {
            trainingCard
            sessionCard
            warmupCard
            barsCard
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
    }

    /// Durante l'allenamento (HEVY 1.17): schermo acceso, volumi dei suoni, riscaldamento nelle statistiche.
    private var sessionCard: some View {
        @Bindable var settings = settings
        return GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeader(title: "Durante l'allenamento")
                Toggle(isOn: $settings.keepAwake) {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text("Schermo sempre acceso").font(Theme.Text.subhead)
                        caption("Finché l'allenamento in corso è a schermo il telefono non si blocca.")
                    }
                }
                .tint(settings.accentColor)
                volume("Fine del recupero", value: $settings.timerVolume)
                volume("Spunta di una serie", value: $settings.checkVolume)
                volume("Record", value: $settings.recordVolume)
                Toggle(isOn: $settings.warmupInStats) {
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        Text("Riscaldamento nelle statistiche").font(Theme.Text.subhead)
                        caption("Conta nel volume e nelle serie dei grafici. Nei record non conta mai.")
                    }
                }
                .tint(settings.accentColor)
            }
        }
    }

    private func volume(_ title: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            HStack {
                Text(title).font(Theme.Text.subhead)
                Spacer()
                Text(value.wrappedValue == 0 ? String(localized: "Spento") : "\(value.wrappedValue)%")
                    .font(Theme.Text.caption.monospacedDigit())
                    .foregroundStyle(Theme.textTertiary)
            }
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }), in: 0...100, step: 5)
                .tint(settings.accentColor)
                .accessibilityLabel(title)
        }
    }

    /// I passi del riscaldamento inserito in un colpo (HEVY 1.10): percentuale del carico di arrivo (0 = sbarra vuota) e ripetizioni.
    private var warmupCard: some View {
        @Bindable var settings = settings
        return GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeader(title: "Riscaldamento")
                caption("I passi di «Aggiungi riscaldamento». I pesi vanno sulla griglia del macchinario.")
                ForEach(Array(settings.warmupSteps.enumerated()), id: \.offset) { index, _ in
                    HStack(spacing: Theme.Space.s) {
                        Stepper(value: $settings.warmupSteps[index].percent, in: 0...95, step: 5) {
                            Text(settings.warmupSteps[index].percent == 0 ? String(localized: "Sbarra") : "\(settings.warmupSteps[index].percent)%")
                                .font(Theme.Text.body.monospacedDigit())
                        }
                        Stepper(value: $settings.warmupSteps[index].reps, in: 1...30) {
                            Text("× \(settings.warmupSteps[index].reps)").font(Theme.Text.body.monospacedDigit())
                        }
                        Button { settings.warmupSteps.remove(at: index) } label: { Image(systemName: "minus.circle").frame(width: 44, height: 44).contentShape(.rect) }
                            .accessibilityLabel("Togli il passo")
                    }
                }
                HStack {
                    if settings.warmupSteps.count < Warmup.maxSteps {
                        Button {
                            let last = settings.warmupSteps.last
                            settings.warmupSteps.append(Warmup.Setting(percent: min(95, (last?.percent ?? 30) + 10), reps: max(1, (last?.reps ?? 8) - 2)))
                        } label: { Label("Aggiungi un passo", systemImage: "plus") }
                            .frame(minHeight: 44)
                    }
                    Spacer()
                    if settings.warmupSteps != Warmup.defaultSteps {
                        Button("Ripristina") { settings.warmupSteps = Warmup.defaultSteps }.frame(minHeight: 44)
                    }
                }
            }
        }
    }

    /// Le sbarre su misura per il calcolatore dischi (HEVY 1.11): nome e peso (nei dati in kg).
    private var barsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeader(title: "Sbarre")
                caption("Oltre alla sbarra olimpica: EZ, corta, trap bar. Si scelgono dal tasto «Dischi» sopra la tastiera.")
                ForEach(settings.bars) { bar in
                    HStack {
                        Text(bar.name).font(Theme.Text.subhead)
                        Spacer()
                        Text(Fmt.weight(bar.weight, unit: settings.unit)).font(Theme.Text.body.monospacedDigit()).foregroundStyle(Theme.textSecondary)
                        Button { settings.bars.removeAll { $0.id == bar.id } } label: { Image(systemName: "minus.circle").frame(width: 44, height: 44).contentShape(.rect) }
                            .accessibilityLabel("Togli \(bar.name)")
                    }
                }
                if settings.bars.count < AppSettings.maxBars {
                    HStack(spacing: Theme.Space.s) {
                        TextField("Nome", text: $newBarName)
                            .textFieldStyle(.roundedBorder)
                        TextField(settings.unit.symbol, text: $newBarWeight)
                            .keyboardType(.decimalPad)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 88)
                        Button("Aggiungi") {
                            guard let value = SessionNumber.parse(newBarWeight), value > 0 else { return }
                            let name = newBarName.trimmingCharacters(in: .whitespaces)
                            settings.bars.append(AppSettings.CustomBar(id: UUID().uuidString, name: String((name.isEmpty ? String(localized: "Sbarra") : name).prefix(30)), weight: settings.unit.toKilograms(value)))
                            newBarName = ""; newBarWeight = ""
                        }
                        .frame(minHeight: 44)
                        .disabled(SessionNumber.parse(newBarWeight).map { $0 <= 0 } ?? true)
                    }
                }
            }
        }
    }

    /// La tabella delle serie nell'allenamento in corso: colonna RPE, da dove viene il «precedente», scorrimento nei superset.
    private var sessionTable: some View {
        @Bindable var settings = settings
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Toggle(isOn: $settings.rpeEnabled) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text("RPE").font(Theme.Text.subhead)
                    Text("Una colonna per dire quanto era dura la serie, da 6 a 10.")
                        .font(Theme.Text.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .tint(settings.accentColor)

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Precedente").font(Theme.Text.subhead)
                Picker("Precedente", selection: $settings.previousFrom) {
                    Text("Ultima volta").tag("any")
                    Text("Stessa scheda").tag("template")
                }
                .pickerStyle(.segmented)
                Text("Da dove viene il valore grigio della colonna «Precedente».")
                    .font(Theme.Text.caption)
                    .foregroundStyle(Theme.textTertiary)
            }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Come scrivi le serie").font(Theme.Text.subhead)
                Picker("Come scrivi le serie", selection: $settings.entryMode) {
                    Text("Foglio").tag("sheet")
                    Text("Tabella").tag("table")
                }
                .pickerStyle(.segmented)
                Text("Il foglio con peso e ripetizioni, o la tabella da spuntare. Vale per questo dispositivo.")
                    .font(Theme.Text.caption)
                    .foregroundStyle(Theme.textTertiary)
            }

            Toggle(isOn: $settings.supersetScroll) {
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text("Scorri nei superset").font(Theme.Text.subhead)
                    Text("Dopo la spunta la pagina va all'esercizio successivo del gruppo.")
                        .font(Theme.Text.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .tint(settings.accentColor)
        }
    }

    var trainingCard: some View {
        @Bindable var settings = settings
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Allenamento")

                Stepper(value: Binding(get: { max(1, settings.weeklyGoal) }, set: { settings.weeklyGoal = $0 }), in: 1...7) {
                    Text("Obiettivo della settimana: \(max(1, settings.weeklyGoal)) allenamenti")
                        .font(Theme.rounded(14, .medium))
                }

                Divider().overlay(Theme.stroke)

                Toggle(isOn: $settings.restTimerEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Timer di recupero")
                            .font(Theme.rounded(15, .semibold))
                        Text("Parte dopo ogni serie e avvisa quando è ora di ricominciare.")
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .tint(settings.accentColor)

                if settings.restTimerEnabled {
                    Stepper(value: $settings.restSeconds, in: 15...600, step: 15) {
                        Text("Recupero predefinito: \(Fmt.duration(seconds: settings.restSeconds))")
                            .font(Theme.rounded(14, .medium))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Recupero dopo il riscaldamento")
                            .font(Theme.rounded(14, .medium))
                        Picker("Recupero dopo il riscaldamento", selection: $settings.warmupRestPercent) {
                            ForEach([0, 25, 50, 75, 100], id: \.self) { Text("\($0)%").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Text("Percentuale del recupero normale")
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }

                Divider().overlay(Theme.stroke)

                sessionTable

                Divider().overlay(Theme.stroke)

                Toggle(isOn: $settings.progressionEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Suggerisci il prossimo carico")
                            .font(Theme.rounded(15, .semibold))
                        Text("Doppia progressione: quando tutte le serie arrivano in cima al range, +1 passo e si riparte dal fondo.")
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .tint(settings.accentColor)

                if settings.progressionEnabled {
                    Stepper(value: $settings.repRangeMin, in: 1...30) {
                        Text("Ripetizioni minime: \(settings.repRangeMin)")
                            .font(Theme.rounded(14, .medium))
                    }
                    Stepper(value: $settings.repRangeMax, in: settings.repRangeMin...30) {
                        Text("Ripetizioni massime: \(settings.repRangeMax)")
                            .font(Theme.rounded(14, .medium))
                    }
                }

                Divider().overlay(Theme.stroke)

                Toggle(isOn: $settings.plateCalculatorEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Calcolatore dischi")
                            .font(Theme.rounded(15, .semibold))
                        Text("Sui bilancieri e sulle plate loaded mostra quali dischi mettere per lato.")
                            .font(Theme.rounded(11, .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .tint(settings.accentColor)

                if settings.plateCalculatorEnabled {
                    Text("Dischi disponibili")
                        .font(Theme.rounded(12, .semibold))
                        .foregroundStyle(Theme.textTertiary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 8)], spacing: 8) {
                        ForEach(Plates.catalog(for: settings.unit), id: \.self) { plate in
                            let isOn = settings.availablePlates.contains { abs($0 - plate) < 0.001 }
                            Button {
                                if isOn {
                                    settings.availablePlates.removeAll { abs($0 - plate) < 0.001 }
                                } else {
                                    settings.availablePlates.append(plate)
                                }
                                Haptics.tap()
                            } label: {
                                Text(Fmt.weightValue(plate, unit: settings.unit))
                                    .font(Theme.rounded(13, .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        isOn ? PlateBarView.color(for: plate).opacity(0.3) : Theme.card,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                    .foregroundStyle(isOn ? Theme.textPrimary : Theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}
