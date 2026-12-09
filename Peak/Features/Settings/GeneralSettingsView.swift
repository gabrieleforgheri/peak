import SwiftUI
import SwiftData

/// Impostazioni → Generale: lingua, unità, colore e suoni.
struct GeneralSettingsView: View {
    @Environment(AppSettings.self) private var settings
    @State private var showingProfile = false

    var body: some View {
        SettingsPage {
            languageCard
            unitCard
            calendarCard
            accentCard
            soundsCard
            GlassCard {
                Button { AppNav.shared.tab = .workouts; AppNav.shared.closeSettings += 1; settings.tutorialDone = false } label: {
                    Label("Rivedi il tutorial", systemImage: "questionmark.circle")
                        .font(Theme.rounded(15, .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(settings.accentColor)
            }
        }
    }

    var languageCard: some View {
        @Bindable var settings = settings
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Lingua")
                Picker("Lingua", selection: $settings.language) {
                    Text("Telefono").tag("")
                    Text("Italiano").tag("it")
                    Text("English").tag("en")
                    Text("Español").tag("es")
                }
                .pickerStyle(.segmented)
                Text(Lang.needsRestart(settings.language)
                     ? "Chiudi e riapri Peak per cambiare lingua."
                     : "Segue il tuo account: la stessa lingua sul web e sull'iPhone.")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Lang.needsRestart(settings.language) ? settings.accentColor : Theme.textTertiary)
                Text("Puoi cambiarla anche da Impostazioni dell'iPhone › Peak.")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Theme.textTertiary)
                Button("Apri Impostazioni") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(Theme.rounded(12, .semibold))
                .buttonStyle(.plain)
                .foregroundStyle(settings.accentColor)
            }
        }
    }

    var unitCard: some View {
        @Bindable var settings = settings
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Unità di misura")
                Picker("Unità", selection: $settings.unit) {
                    ForEach(WeightUnit.allCases) { Text($0.symbol.uppercased()).tag($0) }
                }
                .pickerStyle(.segmented)
                Text("I dati restano sempre salvati in chilogrammi: cambia solo come vengono mostrati.")
                    .font(Theme.rounded(11, .medium))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    /// Primo giorno della settimana (HEVY 4.5, solo per il calendario) e dati per il livello di forza (2.6, privati).
    var calendarCard: some View {
        @Bindable var settings = settings
        return GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeader(title: "Primo giorno della settimana")
                Picker("Primo giorno della settimana", selection: $settings.weekStart) {
                    Text("Lunedì").tag(Statistics.WeekStart.mon)
                    Text("Domenica").tag(Statistics.WeekStart.sun)
                    Text("Sabato").tag(Statistics.WeekStart.sat)
                }
                .pickerStyle(.segmented)
                Text("Vale solo per il calendario: serie di settimane, obiettivo e statistiche partono sempre da lunedì.")
                    .font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                Button { showingProfile = true } label: {
                    Label("Sesso e anno di nascita", systemImage: "person.text.rectangle")
                        .font(Theme.Text.subhead)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(settings.accentColor)
            }
        }
        .sheet(isPresented: $showingProfile) { BodyProfileSheet() }
    }

    var soundsCard: some View {
        GlassCard {
            Toggle(isOn: Binding(
                get: { settings.soundsEnabled },
                set: { settings.soundsEnabled = $0; if $0 { SoundFX.play(.set) } }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Suoni")
                        .font(Theme.rounded(15, .semibold))
                    Text("Effetti sonori per serie, record e fine allenamento.")
                        .font(Theme.rounded(11, .medium))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            .tint(settings.accentColor)
        }
    }

    var accentCard: some View {
        @Bindable var settings = settings
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Colore accento")
                HStack(spacing: 10) {
                    ForEach(AccentPalette.allCases) { palette in
                        Button {
                            settings.accent = palette
                            Haptics.tap()
                        } label: {
                            Circle()
                                .fill(palette.color)
                                .frame(width: 34, height: 34)
                                .overlay(
                                    Circle()
                                        .strokeBorder(.white.opacity(settings.accent == palette ? 0.9 : 0), lineWidth: 2)
                                        .padding(-4)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(palette.title)
                    }
                    Spacer()
                }
            }
        }
    }
}
