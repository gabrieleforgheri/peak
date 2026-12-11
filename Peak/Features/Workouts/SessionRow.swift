import SwiftUI

// Una riga della tabella delle serie: numero (tocca per il tipo), precedente (tocca per copiarlo), campi, RPE, spunta.

/// Le larghezze delle colonne, che seguono la dimensione del testo; la colonna del precedente prende il resto.
struct SessionColumns {
    var number: CGFloat
    var field: CGFloat
    var reps: CGFloat
    var time: CGFloat
    var rpe: CGFloat
    var tick: CGFloat

    func width(_ f: SessionTable.Field) -> CGFloat {
        switch f {
        case .weight, .distance: return field
        case .reps: return reps
        case .seconds: return time
        }
    }
}

struct SessionRowView: View {
    let exerciseID: UUID
    let rowID: UUID
    let label: String
    let type: PlanRowType
    let ticked: Bool
    /// Cambia a ogni festa di record su questa riga; 0 = nessuna.
    let pulse: Int
    /// Un record in diretta su questa serie (HEVY 1.15): al posto del numero il medaglione.
    var medal = false
    let cols: [SessionTable.Field]
    let columns: SessionColumns
    let value: (SessionTable.Field) -> String
    let placeholder: (SessionTable.Field) -> String
    let fieldLabel: (SessionTable.Field) -> String
    let kind: (SessionTable.Field) -> SessionField.Kind
    let prevText: String?
    let rpe: Double?
    let showsRpe: Bool
    /// Se il cronometro di questa riga sta andando: quando è partito.
    let stopwatchStart: Date?
    let timed: Bool
    let active: Bool
    let drafts: SessionDrafts
    var focus: FocusState<SessionDrafts.Key?>.Binding
    let onType: () -> Void
    let onPrevious: () -> Void
    let onTick: () -> Void
    let onRpe: () -> Void
    let onStopwatch: () -> Void
    let onRemove: () -> Void

    @State private var glow = 0

    var body: some View {
        HStack(spacing: Theme.Space.xs) {
            Button(action: onType) {
                Group {
                    if medal && ticked {
                        Image(systemName: "medal.fill").font(Theme.Text.subhead).foregroundStyle(Theme.gold)
                    } else {
                        Text(label)
                            .font(Theme.Text.subhead.monospacedDigit())
                            .foregroundStyle(SessionMarks.color(type))
                    }
                }
                .frame(width: columns.number, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Serie \(label), tipo")
            .accessibilityHint("Cambia il tipo della serie")

            Group {
                if let prevText {
                    Button(action: onPrevious) {
                        Text(verbatim: prevText)
                            .font(Theme.Text.caption.monospacedDigit())
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(!active && !ticked)
                    .accessibilityLabel("Volta scorsa \(prevText)")
                    .accessibilityHint("Copia nella riga")
                } else {
                    Text("–").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary).frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }

            ForEach(cols, id: \.self) { f in
                if f == .seconds, let start = stopwatchStart {
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(SessionNumber.clock(max(0, Int(ctx.date.timeIntervalSince(start)))))
                            .font(Theme.Text.subhead.monospacedDigit())
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: columns.width(f), height: 44)
                    }
                    .accessibilityLabel("Cronometro in corso")
                } else {
                    SessionField(
                        key: .init(exercise: exerciseID, row: rowID, field: f), kind: kind(f), value: value(f), placeholder: placeholder(f),
                        ticked: ticked, label: "\(fieldLabel(f)), serie \(label)", drafts: drafts, focus: focus
                    )
                    .frame(width: columns.width(f))
                }
                if f == .seconds, timed, active {
                    Button(action: onStopwatch) {
                        Image(systemName: stopwatchStart == nil ? "stopwatch" : "stop.fill")
                            .foregroundStyle(stopwatchStart == nil ? Theme.textSecondary : Theme.negative)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(stopwatchStart == nil ? "Avvia il cronometro" : "Ferma il cronometro")
                }
            }

            if showsRpe {
                Button(action: onRpe) {
                    Text(rpe.map(SessionNumber.format) ?? "–")
                        .font(Theme.Text.caption.monospacedDigit())
                        .foregroundStyle(rpe == nil ? Theme.textTertiary : Theme.textPrimary)
                        .frame(width: columns.rpe, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(rpe.map { "RPE \(SessionNumber.format($0))" } ?? "RPE, non indicato")
            }

            Button(action: onTick) {
                Image(systemName: "checkmark")
                    .font(Theme.Text.subhead)
                    .foregroundStyle(ticked ? Theme.bg : Theme.textTertiary)
                    .frame(width: columns.tick - 4, height: 36)
                    .background(ticked ? Theme.positive : Theme.cardStrong, in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
                    .frame(width: columns.tick, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!active)
            .accessibilityLabel(ticked ? "Togli la spunta, serie \(label)" : "Spunta la serie \(label)")
            .accessibilityRemoveTraits(ticked ? [] : .isSelected) // il simbolo «checkmark» da solo si dichiara selezionato
            .accessibilityAddTraits(ticked ? .isSelected : [])
        }
        .padding(.vertical, Theme.Space.xs / 2)
        .background(ticked ? (medal ? Theme.gold.opacity(0.18) : Theme.positive.opacity(0.14)) : .clear, in: RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous))
        .keyframeAnimator(initialValue: 0.0, trigger: glow) { view, g in
            view.overlay { RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous).fill((medal ? Theme.gold : Theme.positive).opacity(0.32 * g)).allowsHitTesting(false) }
        } keyframes: { _ in
            KeyframeTrack { CubicKeyframe(1, duration: 0.15); CubicKeyframe(0, duration: 0.45) }
        }
        .onChange(of: pulse) { if pulse > 0 { glow += 1 } }
        .modifier(SwipeToRemove(enabled: active, onRemove: onRemove))
        .accessibilityAction(named: "Rimuovi serie", onRemove)
    }
}

/// Scorrendo a sinistra la riga si toglie. Solo un gesto quasi orizzontale: lo scorrimento verticale della pagina resta libero.
/// Per VoiceOver e da tastiera c'è «Rimuovi serie» nel foglio del numero.
private struct SwipeToRemove: ViewModifier {
    let enabled: Bool
    let onRemove: () -> Void
    @State private var dx: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: dx)
            .background(alignment: .trailing) {
                Image(systemName: "trash").foregroundStyle(Theme.negative).padding(.trailing, Theme.Space.m).opacity(min(1, -dx / 90))
                    .accessibilityHidden(true)
            }
            .simultaneousGesture(DragGesture(minimumDistance: 24)
                .onChanged { g in
                    guard enabled, abs(g.translation.width) > abs(g.translation.height) * 1.5 else { return }
                    dx = min(0, max(-140, g.translation.width))
                }
                .onEnded { g in
                    let go = enabled && dx < -90 && abs(g.translation.width) > abs(g.translation.height) * 1.5
                    withAnimation(.snappy) { dx = 0 }
                    if go { onRemove() }
                })
    }
}
