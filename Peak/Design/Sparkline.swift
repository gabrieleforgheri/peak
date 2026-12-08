import SwiftUI

/// Il mini grafico di una serie di valori, senza assi: solo l'andamento, col punto dell'ultimo valore. Come `Sparkline.svelte`.
struct Sparkline: View {
    let points: [Double]
    var tint: Color = Theme.positive
    var size = CGSize(width: 72, height: 28)

    private let pad: CGFloat = 3

    private func point(_ i: Int) -> CGPoint {
        let lo = points.min() ?? 0, hi = points.max() ?? 0
        let x = points.count < 2 ? size.width / 2 : pad + CGFloat(i) * (size.width - 2 * pad) / CGFloat(points.count - 1)
        // tutti uguali: una riga a metà altezza
        let y = hi == lo ? size.height / 2 : pad + CGFloat(1 - (points[i] - lo) / (hi - lo)) * (size.height - 2 * pad)
        return CGPoint(x: x, y: y)
    }

    var body: some View {
        ZStack {
            if points.count >= 2 {
                Path { p in
                    for i in points.indices { if i == 0 { p.move(to: point(i)) } else { p.addLine(to: point(i)) } }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if !points.isEmpty { Circle().fill(tint).frame(width: 5, height: 5).position(point(points.count - 1)) }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Sparkline") {
    Sparkline(points: [60, 62, 61, 65, 68, 70])
        .padding(Theme.Space.l)
        .background(Theme.background(accent: Theme.positive))
}
#endif
