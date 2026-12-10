import SwiftUI
import ImageIO

/// L'animazione di un esercizio (© Gym visual): la GIF che si muove, o la miniatura ferma per gli elenchi. Non mostra niente finché
/// non c'è (o se la voce non ne ha una): chi la usa decide cosa mettere al suo posto, di solito con `ExerciseAnimations.shared.has`.
struct ExerciseAnimationView: View {
    let catalogID: String
    /// `true` = la GIF che si muove; `false` = la miniatura ferma.
    var animated = false
    /// Lato del riquadro; senza, riempie la larghezza che gli danno (quadrato).
    var size: CGFloat?

    @State private var image: UIImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let image {
                if animated && !reduceMotion {
                    AnimatedImage(image: image)
                } else {
                    Image(uiImage: image.images?.first ?? image).resizable().scaledToFill()
                }
            }
        }
        .frame(width: size, height: size)
        .aspectRatio(size == nil ? 1 : nil, contentMode: .fit)
        .clipped()
        .accessibilityHidden(true)
        .task(id: catalogID) {
            guard let data = await ExerciseAnimations.shared.data(for: catalogID, still: !animated) else { return }
            image = animated ? Self.frames(of: data) : UIImage(data: data)
        }
    }

    /// Una GIF diventa un `UIImage` animato: le immagini dei fotogrammi con la loro durata.
    static func frames(of data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var frames: [UIImage] = []
        var total = 0.0
        for index in 0..<CGImageSourceGetCount(source) {
            guard let cg = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: cg))
            let gif = (CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any])?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            total += delay > 0 ? delay : 0.1
        }
        guard !frames.isEmpty else { return nil }
        return UIImage.animatedImage(with: frames, duration: total)
    }
}

/// `UIImageView` perché SwiftUI non anima le GIF da solo.
private struct AnimatedImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        if view.image !== image { view.image = image }
    }
}
