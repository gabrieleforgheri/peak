import ActivityKit
import SwiftUI
import WidgetKit

// ponytail: tinta fissa (il lime di default), non l'accento scelto nelle
// impostazioni. Per seguirlo basta passarlo negli attributi.
private let liftTint = Color(red: 0.72, green: 0.94, blue: 0.30)

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.6))
                .activitySystemActionForegroundColor(liftTint)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        timer(context)
                    } icon: {
                        Image(systemName: "figure.strengthtraining.traditional")
                            .foregroundStyle(liftTint)
                    }
                    .font(.system(.title3, design: .rounded).weight(.bold))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(context.state.sets)")
                            .font(.system(.title3, design: .rounded).weight(.bold))
                        Text(w(context, "serie", context.state.sets == 1 ? "set" : "sets", context.state.sets == 1 ? "serie" : "series"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(context.state.exercise.isEmpty ? w(context, "Allenamento in corso", "Workout in progress", "Entrenamiento en curso") : context.state.exercise)
                                .lineLimit(1)
                            Spacer()
                            Text(context.state.volume)
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        if let next = context.state.next {
                            Text("\(w(context, "Poi", "Next", "Siguiente")): \(next)")
                                .font(.system(.caption, design: .rounded).weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Actions(context: context)
                    }
                    // gli angoli in basso dell'isola aperta sono molto tondi: senza margine tagliano la prima e l'ultima lettera
                    .padding([.horizontal, .bottom])
                }
            } compactLeading: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(liftTint)
            } compactTrailing: {
                timer(context)
                    .frame(width: 44)
                    .foregroundStyle(liftTint)
            } minimal: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(liftTint)
            }
            .keylineTint(liftTint)
        }
    }
}

/// Il testo nella lingua dell'app (l'estensione non ha le traduzioni).
private func w(_ context: ActivityViewContext<WorkoutActivityAttributes>, _ it: String, _ en: String, _ es: String) -> String {
    context.attributes.spanish == true ? es : context.attributes.english ? en : it
}

/// La fine del recupero in corso; a recupero finito lo stato è «vecchio» (`staleDate`) e non c'è più.
private func restEnd(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> Date? {
    context.isStale ? nil : context.state.restEnd
}

/// Durante il recupero conta alla rovescia, altrimenti mostra la durata della sessione.
@ViewBuilder
private func timer(_ context: ActivityViewContext<WorkoutActivityAttributes>) -> some View {
    if let restEnd = restEnd(context) {
        Text(timerInterval: Date.now...max(restEnd, .now), countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
    } else {
        Text(timerInterval: context.attributes.startDate...Date.distantFuture, countsDown: false)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(liftTint)
                    .frame(width: 44, height: 44)
                    .background(liftTint.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.exercise.isEmpty ? w(context, "Allenamento in corso", "Workout in progress", "Entrenamiento en curso") : context.state.exercise)
                        .font(.system(.headline, design: .rounded))
                        .lineLimit(1)
                    Text(restEnd(context) == nil
                         ? "\(context.state.sets) \(w(context, "serie", context.state.sets == 1 ? "set" : "sets", context.state.sets == 1 ? "serie" : "series")) · \(context.state.volume)"
                         : "\(w(context, "Recupero", "Rest", "Descanso")) · \(context.state.sets) \(w(context, "serie", context.state.sets == 1 ? "set" : "sets", context.state.sets == 1 ? "serie" : "series"))")
                        .font(.system(.caption, design: .rounded).weight(.medium))
                        .foregroundStyle(.secondary)
                    if let next = context.state.next {
                        Text("\(w(context, "Poi", "Next", "Siguiente")): \(next)")
                            .font(.system(.caption, design: .rounded).weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                timer(context)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(liftTint)
                    .frame(maxWidth: 90, alignment: .trailing)
            }
            Actions(context: context)
        }
        .padding(16)
    }
}

/// I pulsanti (8.1): in recupero −15, +15 e Salta; altrimenti la serie prevista con la spunta. Li esegue l'app (`LiveActivityIntent`).
private struct Actions: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        if restEnd(context) != nil {
            HStack {
                Button(intent: RestIntent(seconds: -15)) { Text(verbatim: "−15 s").frame(maxWidth: .infinity) }
                Button(intent: RestIntent(seconds: 15)) { Text(verbatim: "+15 s").frame(maxWidth: .infinity) }
                Button(intent: RestIntent(seconds: 0)) { Text(w(context, "Salta", "Skip", "Saltar")).frame(maxWidth: .infinity) }
            }
            .buttonStyle(.bordered)
            .tint(liftTint)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
        } else if let label = context.state.setLabel, let pending = context.state.pending {
            HStack {
                VStack(alignment: .leading) {
                    Text(label).font(.system(.caption, design: .rounded).weight(.medium)).foregroundStyle(.secondary)
                    Text(pending).font(.system(.headline, design: .rounded))
                }
                Spacer()
                Button(intent: CompleteSetIntent()) {
                    Label(w(context, "Fatta", "Done", "Hecha"), systemImage: "checkmark")
                }
                .buttonStyle(.borderedProminent)
                .tint(liftTint)
                .foregroundStyle(.black)
            }
        }
    }
}
