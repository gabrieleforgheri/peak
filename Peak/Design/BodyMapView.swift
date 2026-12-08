import SwiftUI

/// La figura di fronte e di schiena con i muscoli più scuri (più colorati) dove si è lavorato di più: `sets` sono le serie per
/// muscolo (`Statistics.muscleIntensity` le porta a 0...1). Come `BodyMap.svelte`. `label` è l'alternativa testuale per VoiceOver.
struct BodyMapView: View {
    let sets: [String: Double]
    var tint: Color = Theme.positive
    var label: String = ""

    private static let box = CGRect(origin: .zero, size: AnatomyShapes.size)

    var body: some View {
        HStack(spacing: Theme.Space.l) {
            ForEach(AnatomyView.allCases, id: \.self) { view in
                VStack(spacing: Theme.Space.xs) {
                    figure(view)
                    Text(view == .front ? "Fronte" : "Retro").font(Theme.Text.micro).foregroundStyle(Theme.textTertiary)
                }
                .frame(maxWidth: 150)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func figure(_ view: AnatomyView) -> some View {
        ZStack {
            ForEach(Array(AnatomyCache.pieces(view).enumerated()), id: \.offset) { _, piece in
                let shape = FigurePath(path: piece.path, box: Self.box)
                if let muscle = piece.muscle {
                    let n = sets[muscle.rawValue] ?? 0
                    shape.fill(n > 0 ? tint.opacity(Statistics.muscleIntensity(n)) : Theme.strokeStrong)
                        .overlay(shape.stroke(Theme.bg, lineWidth: 1.6))
                } else {
                    shape.fill(Theme.cardStrong)
                }
            }
        }
        .drawingGroup()
        .aspectRatio(Self.box.width / Self.box.height, contentMode: .fit)
    }
}

#if DEBUG
#Preview("BodyMapView") {
    BodyMapView(sets: ["chest": 8, "biceps": 3, "quadriceps": 12], label: "Esempio")
        .padding(Theme.Space.l)
        .background(Theme.background(accent: Theme.positive))
}
#endif
