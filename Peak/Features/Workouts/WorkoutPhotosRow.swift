import SwiftUI
import PhotosUI

/// Le foto di un allenamento (fino a 3, HEVY 7.1): si scattano o si scelgono dalla libreria, si riducono e restano file sul telefono
/// (`ProgressPhotos`, per sha); la sincronizzazione le carica con l'allenamento. Senza `onChange` sono solo da guardare.
struct WorkoutPhotosRow: View {
    static let max = 3
    let photos: [String]
    var onChange: (([String]) -> Void)?

    @Environment(AppSettings.self) private var settings
    @State private var showingCamera = false
    @State private var pickerItem: PhotosPickerItem?

    private func add(_ image: UIImage) {
        guard let sha = ProgressPhotos.save(image), !photos.contains(sha) else { return }
        onChange?(Array((photos + [sha]).prefix(Self.max)))
        Haptics.commit()
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(Array(photos.enumerated()), id: \.element) { index, sha in
                    StoredPhoto(sha: sha)
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
                        .accessibilityLabel("Foto \(index + 1)")
                        .overlay(alignment: .topTrailing) {
                            if let onChange {
                                Button { onChange(photos.filter { $0 != sha }) } label: {
                                    Image(systemName: "xmark.circle.fill").font(Theme.Text.title).symbolRenderingMode(.palette)
                                        .foregroundStyle(Theme.textPrimary, Theme.bg.opacity(0.7)).frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("Togli la foto \(index + 1)")
                            }
                        }
                }
                if onChange != nil, photos.count < Self.max {
                    if CameraPicker.isAvailable {
                        Button { showingCamera = true } label: { tile("Scatta", "camera.fill") }.buttonStyle(.plain)
                    }
                    PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) { tile("Dalla libreria", "photo.on.rectangle") }.buttonStyle(.plain)
                }
            }
        }
        .fullScreenCover(isPresented: $showingCamera) { CameraPicker { add($0) }.ignoresSafeArea() }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { add(image) }
                pickerItem = nil
            }
        }
    }

    nonisolated private func tile(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: Theme.Space.xs) {
            Image(systemName: symbol).font(Theme.Text.title)
            Text(title).font(Theme.Text.micro).multilineTextAlignment(.center)
        }
        .foregroundStyle(Theme.textSecondary)
        .frame(width: 96, height: 96)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(Theme.stroke, style: StrokeStyle(lineWidth: 1, dash: [4])))
    }
}

/// Una foto del telefono, dal suo sha; il file si legge fuori dal main actor.
struct StoredPhoto: View {
    let sha: String
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Theme.cardStrong } }
            .clipped()
            .task(id: sha) { image = await ProgressPhotoImages.full(sha) }
    }
}
