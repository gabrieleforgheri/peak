import SwiftUI

/// Il radar: un asse per voce, il periodo attuale (pieno) contro il precedente (tratteggiato), sulla stessa scala. `colors` tinge il
/// vertice di ogni asse. Come `Radar.svelte`. Nessun accesso ai dati: `summary` legge i valori uno per uno (VoiceOver).
struct RadarChart: View {
    let axes: [String]
    let current: [Double]
    var previous: [Double] = []
    var colors: [Color] = []
    var tint: Color = Theme.positive
    var summary: String = ""

    private var top: Double { max(1, (current + previous).max() ?? 1) }

    /// Uno zero non va al centro: con più assi a zero la forma collasserebbe in spigoli che passano dal centro.
    private func frac(_ values: [Double], _ i: Int) -> Double { max(0.08, min(1, (i < values.count ? values[i] : 0) / top)) }

    private func angle(_ i: Int) -> Double { -.pi / 2 + 2 * .pi * Double(i) / Double(max(axes.count, 1)) }

    private func at(_ i: Int, _ frac: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        CGPoint(x: center.x + CGFloat(cos(angle(i)) * frac) * radius, y: center.y + CGFloat(sin(angle(i)) * frac) * radius)
    }

    private func polygon(_ values: [Double], center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        for i in axes.indices {
            let p = at(i, frac(values, i), center: center, radius: radius)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }

    private func ring(_ frac: Double, center: CGPoint, radius: CGFloat) -> Path {
        polygon(Array(repeating: top * frac, count: axes.count), center: center, radius: radius)
    }

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = min(geo.size.width, geo.size.height) / 2 - 36
            ZStack {
                ForEach([1.0 / 3, 2.0 / 3, 1.0], id: \.self) { f in
                    ring(f, center: center, radius: radius).stroke(Theme.stroke, lineWidth: 1)
                }
                ForEach(axes.indices, id: \.self) { i in
                    Path { p in p.move(to: center); p.addLine(to: at(i, 1, center: center, radius: radius)) }.stroke(Theme.stroke, lineWidth: 1)
                }
                if !previous.isEmpty {
                    polygon(previous, center: center, radius: radius).fill(Theme.card)
                    polygon(previous, center: center, radius: radius)
                        .stroke(Theme.textTertiary, style: StrokeStyle(lineWidth: 2, lineJoin: .round, dash: [5, 4]))
                }
                polygon(current, center: center, radius: radius).fill(tint.opacity(0.22))
                polygon(current, center: center, radius: radius).stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                ForEach(axes.indices, id: \.self) { i in
                    if i < current.count, current[i] > 0 {
                        Circle().fill(i < colors.count ? colors[i] : tint).frame(width: 9, height: 9)
                            .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 1.5))
                            .position(at(i, frac(current, i), center: center, radius: radius))
                    }
                    let c = cos(angle(i))
                    let l = at(i, 1, center: center, radius: radius + 22)
                    Text(axes[i]).font(Theme.Text.caption).foregroundStyle(Theme.textSecondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: 64, alignment: c > 0.25 ? .leading : (c < -0.25 ? .trailing : .center))
                        .position(x: l.x + (c > 0.25 ? 32 - 6 : (c < -0.25 ? -32 + 6 : 0)), y: l.y)
                }
            }
        }
        .aspectRatio(320.0 / 280.0, contentMode: .fit)
        .frame(maxWidth: 360)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }
}

#if DEBUG
#Preview("RadarChart") {
    RadarChart(axes: ["Petto", "Schiena", "Gambe", "Spalle", "Braccia", "Core"], current: [12, 18, 9, 7, 10, 4], previous: [8, 14, 12, 9, 6, 5],
               colors: MuscleGroup.allCases.map(\.tint), summary: "Esempio")
        .padding(Theme.Space.l)
        .background(Theme.background(accent: Theme.positive))
}
#endif
