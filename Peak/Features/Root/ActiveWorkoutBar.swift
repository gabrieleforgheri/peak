import SwiftUI
import SwiftData

/// L'allenamento ridotto a icona (HEVY 1.18): con un allenamento in corso che non è a schermo, una barra sopra le schede riporta alla
/// sessione da ogni pagina. La sessione si lascia col tasto indietro e resta aperta.
struct ActiveWorkoutBar: View {
    @Environment(AppSettings.self) private var settings
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }, sort: \Workout.date, order: .reverse) private var active: [Workout]
    private let nav = AppNav.shared

    var body: some View {
        if let workout = active.first, nav.visibleSession != workout.uuid {
            Button {
                nav.tab = .workouts
                nav.resumeActive = true
            } label: {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: workout.isPaused ? "pause.circle.fill" : "figure.strengthtraining.traditional")
                        .foregroundStyle(settings.accentColor)
                        .accessibilityHidden(true)
                    Text(workout.name.isEmpty ? String(localized: "Allenamento in corso") : workout.name)
                        .font(Theme.Text.subhead)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if workout.isPaused {
                        Text("In pausa").font(Theme.Text.subhead).foregroundStyle(Theme.textSecondary)
                    } else {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text(Fmt.duration(TimeInterval(workout.seconds(now: ctx.date))))
                                .font(Theme.Text.subhead.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Image(systemName: "chevron.up").foregroundStyle(Theme.textTertiary).accessibilityHidden(true)
                }
                .padding(.horizontal, Theme.Space.l)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(.ultraThinMaterial)
                .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Torna all'allenamento in corso")
        }
    }
}
