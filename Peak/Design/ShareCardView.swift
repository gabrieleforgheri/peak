import SwiftUI

/// Una scheda da condividere come immagine (HEVY 7.3): titolo, fino a 4 numeri grandi, un elenco, se serve un disegno.
/// Gemella di `ShareCard` in web/src/lib/share-image.ts. I testi arrivano già nella lingua dell'app.
struct ShareCard: Identifiable {
    struct Stat { var value: String; var label: String; var note: String? }
    struct Row { var label: String; var value: String? }
    let id = UUID()
    var title: String
    var subtitle = ""
    var stats: [Stat] = []
    var listTitle = ""
    var list: [Row] = []
    /// Barre in fondo (i 12 mesi del report): 0...1 e se è quella in evidenza.
    var bars: [(value: Double, on: Bool)] = []
}

enum ShareBackground: String, CaseIterable, Identifiable {
    case light = "Chiaro", dark = "Scuro", transparent = "Trasparente"
    var id: String { rawValue }
    var fill: Color { self == .light ? .white : self == .dark ? Theme.bg : .clear }
    var text: Color { self == .light ? Theme.bg : .white }
}

/// Il disegno, 360 × 450 pt (4:5): `ImageRenderer` a 3 volte dà i 1080 × 1350 pixel del web. Corpi fissi: è un'immagine, non segue Dynamic Type.
struct ShareCardView: View {
    static let size = CGSize(width: 360, height: 450)
    let card: ShareCard
    let background: ShareBackground
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Rectangle().fill(accent).frame(width: 22, height: 3)
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                Text(verbatim: card.title).font(Theme.rounded(24, .heavy)).lineLimit(2).minimumScaleFactor(0.7)
                if !card.subtitle.isEmpty { Text(verbatim: card.subtitle).font(Theme.rounded(12)).opacity(0.65).lineLimit(1) }
            }
            if !card.stats.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: card.stats.count == 1 ? 1 : 2), alignment: .leading, spacing: Theme.Space.m) {
                    ForEach(Array(card.stats.prefix(4).enumerated()), id: \.offset) { _, s in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: s.value).font(Theme.rounded(card.stats.count == 1 ? 44 : 32, .heavy)).lineLimit(1).minimumScaleFactor(0.4)
                            Text(verbatim: s.label).font(Theme.rounded(11)).opacity(0.65).lineLimit(1)
                            if let note = s.note { Text(verbatim: note).font(Theme.rounded(10)).opacity(0.45).lineLimit(1) }
                        }
                    }
                }
            }
            if !card.list.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    if !card.listTitle.isEmpty { Text(verbatim: card.listTitle.uppercased()).font(Theme.rounded(9, .heavy)).opacity(0.45).padding(.bottom, Theme.Space.xs) }
                    ForEach(Array(card.list.prefix(card.stats.count > 2 ? 4 : 6).enumerated()), id: \.offset) { _, r in
                        Rectangle().fill(background.text.opacity(0.12)).frame(height: 1)
                        HStack {
                            Text(verbatim: r.label).lineLimit(1)
                            Spacer(minLength: Theme.Space.s)
                            if let v = r.value { Text(verbatim: v).fontWeight(.bold).lineLimit(1).layoutPriority(1) }
                        }
                        .font(Theme.rounded(13))
                        .padding(.vertical, 6)
                    }
                }
            }
            if !card.bars.isEmpty {
                HStack(alignment: .bottom, spacing: Theme.Space.xs) {
                    ForEach(Array(card.bars.enumerated()), id: \.offset) { _, b in
                        RoundedRectangle(cornerRadius: 3).fill(b.on ? accent : background.text.opacity(0.2))
                            .frame(maxWidth: .infinity).frame(height: max(3, 64 * b.value))
                    }
                }
                .frame(height: 64, alignment: .bottom)
            }
            Spacer(minLength: 0)
            Text(verbatim: "Peak").font(Theme.rounded(12, .heavy)).opacity(0.45).frame(maxWidth: .infinity)
        }
        .foregroundStyle(background.text)
        .padding(Theme.Space.xl)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(background.fill)
        .dynamicTypeSize(.large)
    }

    /// L'immagine in PNG (con la trasparenza, se scelta). Nulla viene caricato da nessuna parte.
    @MainActor
    static func png(_ card: ShareCard, _ background: ShareBackground, accent: Color) -> Data? {
        let renderer = ImageRenderer(content: ShareCardView(card: card, background: background, accent: accent))
        renderer.scale = 3
        renderer.isOpaque = background != .transparent
        return renderer.uiImage?.pngData()
    }
}

/// Anteprima, scelta dello sfondo e foglio di condivisione di sistema. Nel foglio va un file PNG: un `UIImage` perderebbe la trasparenza.
struct ShareImageSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let card: ShareCard
    @State private var background = ShareBackground.dark
    @State private var file: URL?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.l) {
                    Picker("Sfondo", selection: $background) { ForEach(ShareBackground.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    ShareCardView(card: card, background: background, accent: settings.accentColor)
                        .background(Theme.cardStrong)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous))
                        .scaleEffect(0.85)
                        .frame(width: ShareCardView.size.width * 0.85, height: ShareCardView.size.height * 0.85)
                        .accessibilityElement(children: .combine)
                    if let file {
                        ShareLink(item: file) { Label("Condividi", systemImage: "square.and.arrow.up") }
                            .buttonStyle(PrimaryButtonStyle(tint: settings.accentColor))
                    }
                }
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle("Condividi come immagine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Chiudi") { dismiss() } } }
        }
        .task(id: background) {
            guard let data = ShareCardView.png(card, background, accent: settings.accentColor) else { file = nil; return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("peak-\(background == .light ? "light" : background == .dark ? "dark" : "clear").png")
            file = (try? data.write(to: url, options: .atomic)) == nil ? nil : url
        }
    }
}

#if DEBUG
#Preview("ShareCard") {
    ShareCardView(card: ShareCard(title: "Push A", subtitle: "8 dic, 18:30", stats: [.init(value: "1 h 5 min", label: "Durata"), .init(value: "8,4 t", label: "Volume")],
                                  listTitle: "Esercizi", list: [.init(label: "Squat × 4", value: "80 kg × 6")]),
                  background: .dark, accent: Theme.positive)
}
#endif
