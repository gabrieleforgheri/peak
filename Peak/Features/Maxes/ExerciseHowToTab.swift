import SwiftUI

/// Come si fa (HEVY 2.5): le figure di fronte e di retro con il muscolo principale e i secondari, i passaggi numerati del catalogo
/// (`common/howto.json`, stessi testi del web) e le note fissate a questo esercizio (modificabili). Come `ExHowTo.svelte`.
struct ExerciseHowToTab: View {
    @Bindable var exercise: Exercise
    let tint: Color

    @State private var editing = false
    @State private var draft = ""

    private var muscles: [MuscleId] { exercise.figureMuscles }
    private var steps: [String] { exercise.catalogID.isEmpty ? [] : HowTo.steps(for: exercise.catalogID) }

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            if ExerciseAnimations.shared.has(exercise.catalogID) { animationCard }
            if let primary = muscles.first { musclesCard(primary: primary) }
            if !steps.isEmpty { stepsCard }
            notesCard
        }
    }

    /// L'animazione riempie il riquadro; l'attribuzione (© Gym visual) è una riga piccola in un angolo, sempre presente.
    private var animationCard: some View {
        GlassCard(padding: 0) {
            ExerciseAnimationView(catalogID: exercise.catalogID, animated: true)
                .background(Color.white)
                .overlay(alignment: .bottomTrailing) {
                    Text(verbatim: "© Gym visual").font(Theme.Text.micro).foregroundStyle(Color.black.opacity(0.35))
                        .padding(.horizontal, Theme.Space.s).padding(.vertical, Theme.Space.xs)
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                .accessibilityLabel(exercise.displayName)
                .accessibilityHidden(false)
        }
    }

    private func musclesCard(primary: MuscleId) -> some View {
        let secondary = Array(muscles.dropFirst())
        let groups = secondary.reduce(into: [MuscleGroup]()) { if !$0.contains($1.group) { $0.append($1.group) } }
        let label = "\("Principale".tr): \(primary.title.tr)" + (secondary.isEmpty ? "" : ". \("Secondari".tr): \(secondary.map { $0.title.tr }.joined(separator: ", "))")
        return GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeader(title: "Muscoli")
                HStack(spacing: Theme.Space.l) {
                    ForEach([("Fronte", AnatomyView.front), ("Retro", AnatomyView.back)], id: \.0) { name, side in
                        VStack(spacing: Theme.Space.xs) {
                            MuscleFigureView(muscles: muscles, view: side, zoom: false, secondary: Set(secondary))
                                .frame(maxHeight: 220)
                                .accessibilityLabel("\(name.tr). \(label)")
                            Text(name).font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HStack(spacing: Theme.Space.s) {
                        Circle().fill(primary.group.tint).frame(width: Theme.Space.m, height: Theme.Space.m)
                        Text("\("Principale".tr) · \(primary.title.tr)").font(Theme.Text.footnote).foregroundStyle(Theme.textPrimary)
                    }
                    if !secondary.isEmpty {
                        HStack(alignment: .top, spacing: Theme.Space.s) {
                            HStack(spacing: Theme.Space.xs) { ForEach(groups) { Circle().fill($0.tint.opacity(0.5)).frame(width: Theme.Space.m, height: Theme.Space.m) } }
                            Text("\("Secondari".tr) · \(secondary.map { $0.title.tr }.joined(separator: ", "))").font(Theme.Text.footnote).foregroundStyle(Theme.textPrimary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var stepsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionHeader(title: "Come si fa")
                ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: Theme.Space.m) {
                        Text("\(i + 1)").font(Theme.Text.caption).foregroundStyle(tint)
                            .frame(width: Theme.Space.xl, height: Theme.Space.xl)
                            .background(Circle().fill(tint.opacity(0.2)))
                            .accessibilityHidden(true)
                        Text(verbatim: step).font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(i + 1). \(step)")
                }
            }
        }
    }

    private var notesCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                HStack {
                    SectionHeader(title: "Note")
                    if !editing, !exercise.notes.isEmpty { Button { edit() } label: { Text("Modifica").font(Theme.Text.footnote).foregroundStyle(tint) } }
                }
                if editing {
                    TextField("Regolazioni, impugnatura, sensazioni…", text: $draft, axis: .vertical)
                        .lineLimit(3...8)
                        .font(Theme.Text.subhead)
                        .padding(Theme.Space.m)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous).fill(Theme.card))
                        .onChange(of: draft) { _, new in if new.count > 2000 { draft = String(new.prefix(2000)) } }
                    HStack(spacing: Theme.Space.s) {
                        Button { editing = false } label: { Text("Annulla").frame(maxWidth: .infinity) }.buttonStyle(SecondaryButtonStyle())
                        Button { save() } label: { Text("Salva").frame(maxWidth: .infinity) }.buttonStyle(PrimaryButtonStyle(tint: tint))
                    }
                } else if !exercise.notes.isEmpty {
                    Text(verbatim: exercise.notes).font(Theme.Text.subhead).foregroundStyle(Theme.textSecondary)
                } else {
                    Button { edit() } label: { Text("Aggiungi una nota").frame(maxWidth: .infinity) }.buttonStyle(SecondaryButtonStyle())
                    Text("Resta fissata a questo esercizio e la rivedi qui.").font(Theme.Text.caption).foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private func edit() { draft = exercise.notes; editing = true }

    private func save() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if value != exercise.notes { exercise.notes = value }
        editing = false
    }
}
