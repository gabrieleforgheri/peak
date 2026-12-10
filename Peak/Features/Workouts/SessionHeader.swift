import SwiftUI

/// La testata fissa dell'allenamento (HEVY.md 1.1): durata, volume e serie in una riga, «Termina» a destra, la barra di avanzamento e la
/// figura dei muscoli già lavorati. Resta in alto scorrendo la pagina.
struct SessionHeader: View {
    @Environment(AppSettings.self) private var settings

    let workout: Workout
    /// Righe spuntate e righe in tutto.
    let done: Int
    let total: Int
    let muscles: [MuscleId]
    let onFinish: () -> Void
    let onSummary: () -> Void
    /// Tocco sulla durata: inizio, durata, pausa (HEVY 1.14).
    var onDuration: (() -> Void)?

    private var progress: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            HStack(alignment: .center, spacing: Theme.Space.l) {
                Button { onDuration?() } label: {
                    stat(workout.isPaused ? "In pausa" : "Durata") {
                        if workout.isActive && !workout.isPaused {
                            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                                Text(Fmt.duration(TimeInterval(workout.seconds(now: ctx.date))))
                            }
                        } else {
                            Text(Fmt.duration(TimeInterval(workout.seconds())))
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(onDuration == nil)
                .accessibilityHint("Cambia inizio e durata, o mette in pausa")
                stat("Volume") { Text(Fmt.volume(workout.totalVolume, unit: settings.unit)) }
                stat("Serie") { Text("\(workout.workingSetCount)") }
                Spacer(minLength: 0)
                if workout.isActive {
                    // grigio finché non c'è nessuna serie: un allenamento vuoto non si chiude (c'è già «Elimina»)
                    Button("Termina", action: onFinish)
                        .buttonStyle(PrimaryButtonStyle(tint: workout.setList.isEmpty ? Theme.textTertiary : settings.accentColor, fullWidth: false))
                        .disabled(workout.setList.isEmpty)
                        .frame(minHeight: 44)
                        .accessibilityHint("Chiude l'allenamento")
                } else {
                    Button("Riepilogo", action: onSummary)
                        .buttonStyle(SecondaryButtonStyle())
                        .frame(maxWidth: 140, minHeight: 44)
                }
            }
            HStack(spacing: Theme.Space.m) {
                ProgressView(value: progress)
                    .tint(settings.accentColor)
                    .accessibilityLabel("Avanzamento")
                    .accessibilityValue("\(done) serie su \(total)")
                if !muscles.isEmpty {
                    MuscleFigureView(muscles: muscles, zoom: false)
                        .frame(width: 40, height: 40)
                        .accessibilityLabel("Muscoli lavorati")
                }
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }

    private func stat<V: View>(_ title: String, @ViewBuilder value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
            value().font(Theme.Text.headline.monospacedDigit()).foregroundStyle(Theme.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Il recupero in corso, fisso in basso: −15, tempo, +15, Salta.
struct SessionRestBar: View {
    @Environment(AppSettings.self) private var settings
    let end: Date
    let onShift: (Int) -> Void
    let onSkip: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Image(systemName: "timer").foregroundStyle(settings.accentColor).accessibilityHidden(true)
            Button("−15") { onShift(-15) }
                .buttonStyle(SecondaryButtonStyle())
                .frame(maxWidth: 72, minHeight: 44)
                .accessibilityLabel("Meno quindici secondi")
            Text(timerInterval: Date.now...max(end, .now), countsDown: true)
                .font(Theme.Text.title.monospacedDigit())
                .foregroundStyle(settings.accentColor)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Recupero")
            Button("+15") { onShift(15) }
                .buttonStyle(SecondaryButtonStyle())
                .frame(maxWidth: 72, minHeight: 44)
                .accessibilityLabel("Più quindici secondi")
            Button("Salta", action: onSkip)
                .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor, fullWidth: false))
                .lineLimit(1)
                .fixedSize()   // «Omitir» in spagnolo è più lungo di «Salta»: non va a capo
                .frame(minHeight: 44)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.s)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
    }
}
