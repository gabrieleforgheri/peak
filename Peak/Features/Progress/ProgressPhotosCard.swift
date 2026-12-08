import SwiftUI
import SwiftData
import PhotosUI

/// Le foto dei progressi (HEVY 5.3), come `ProgressPhotos.svelte`: galleria con le date, vista singola, due a confronto affiancate,
/// sostituisci, elimina (le misure restano), condividi, scatta o scegli dalla libreria. Sono file sul telefono; sull'account salgono
/// solo con l'opzione «Foto anche sull'account» (pagina Misure). Gli amici non le vedono mai.
struct ProgressPhotosCard: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings

    @Query(sort: \BodyMeasurement.date, order: .reverse) private var all: [BodyMeasurement]

    @State private var opened: BodyMeasurement?
    @State private var comparing = false
    @State private var showingCamera = false
    @State private var pickerItem: PhotosPickerItem?

    private var shots: [BodyMeasurement] { all.filter { !$0.photoSha.isEmpty } }

    var body: some View {
        StatsSection(title: "Foto") {
            GlassCard {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    HStack(spacing: Theme.Space.s) {
                        if !shots.isEmpty { Text(shots.count == 1 ? "1 foto" : "\(shots.count) foto").font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary) }
                        Spacer(minLength: 0)
                        if shots.count >= 2 { Button("Confronta") { comparing = true }.font(Theme.Text.subhead).foregroundStyle(settings.accentColor).frame(minHeight: 44) }
                    }
                    if shots.isEmpty {
                        VStack(spacing: Theme.Space.s) {
                            Text("Nessuna foto").font(Theme.Text.headline).foregroundStyle(Theme.textPrimary)
                            Text("Scatta una foto ogni tanto: qui vedrai come cambi. Restano sul tuo dispositivo e non le vede nessuno.")
                                .font(Theme.Text.footnote).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 3), spacing: Theme.Space.s) {
                            ForEach(shots, id: \.uuid) { shot in
                                Button { opened = shot } label: { ProgressPhotoTile(sha: shot.photoSha, date: shot.date) }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Foto del \(Fmt.date(shot.date))".tr)
                            }
                        }
                    }
                    HStack(spacing: Theme.Space.l) {
                        if CameraPicker.isAvailable {
                            Button { showingCamera = true } label: { Label("Scatta", systemImage: "camera.fill").font(Theme.Text.subhead) }
                                .buttonStyle(.plain).foregroundStyle(settings.accentColor)
                        }
                        let tint = settings.accentColor
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            Label("Dalla libreria", systemImage: "photo.on.rectangle").font(Theme.Text.subhead).foregroundStyle(tint)
                        }
                    }
                    .frame(minHeight: 44)
                }
            }
        }
        .fullScreenCover(isPresented: $showingCamera) { CameraPicker { ProgressPhotoActions.setPhoto($0, on: nil, in: context); Haptics.commit() }.ignoresSafeArea() }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    ProgressPhotoActions.setPhoto(image, on: nil, in: context)
                    Haptics.commit()
                }
                pickerItem = nil
            }
        }
        .sheet(item: $opened) { PhotoDetailSheet(entry: $0) { comparing = true } }
        .sheet(isPresented: $comparing) { PhotoCompareSheet(shots: shots) }
    }
}

/// Una miniatura della galleria, con la data. Il file si legge e si riduce fuori dal main actor.
private struct ProgressPhotoTile: View {
    let sha: String
    let date: Date
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { Theme.card }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipped()
            Text(verbatim: Fmt.shortDate(date)).font(Theme.Text.micro).foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity).padding(Theme.Space.xs).background(Theme.bg.opacity(0.7))
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous).strokeBorder(Theme.stroke))
        .task(id: sha) { image = await ProgressPhotoImages.thumbnail(sha) }
    }
}

/// Le immagini delle foto dei progressi, lette fuori dal main actor.
enum ProgressPhotoImages {
    static func thumbnail(_ sha: String) async -> UIImage? {
        await Task.detached(priority: .utility) { ProgressPhotos.image(sha)?.preparingThumbnail(of: CGSize(width: 300, height: 400)) }.value
    }
    static func full(_ sha: String) async -> UIImage? {
        await Task.detached(priority: .userInitiated) { ProgressPhotos.image(sha) }.value
    }
}

/// La foto intera con le azioni: condividi, sostituisci, confronta, elimina.
private struct PhotoDetailSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    let entry: BodyMeasurement
    let onCompare: () -> Void

    @State private var image: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showingCamera = false
    @State private var confirmingDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.m) {
                    Group {
                        if let image { Image(uiImage: image).resizable().scaledToFit() } else { Theme.card.aspectRatio(3.0 / 4.0, contentMode: .fit) }
                    }
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
                    .accessibilityLabel("Foto del \(Fmt.date(entry.date))".tr)
                    HStack(spacing: Theme.Space.s) {
                        if let image {
                            ShareLink(item: Image(uiImage: image), preview: SharePreview("Peak \(Fmt.date(entry.date))", image: Image(uiImage: image))) {
                                action("Condividi", "square.and.arrow.up")
                            }
                        }
                        if CameraPicker.isAvailable {
                            Button { showingCamera = true } label: { action("Sostituisci", "camera") }
                        }
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            Label("Dalla libreria", systemImage: "photo.on.rectangle")
                                .font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
                        }
                    }
                    Button { dismiss(); onCompare() } label: { action("Confronta con un'altra", "rectangle.split.2x1") }
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        action("Elimina foto", "trash").foregroundStyle(Theme.negative)
                    }
                }
                .buttonStyle(.plain)
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle(Fmt.date(entry.date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fine") { dismiss() } } }
            .task(id: entry.photoSha) { image = await ProgressPhotoImages.full(entry.photoSha) }
            .confirmationDialog("Eliminare la foto? Le misure di questo giorno restano.", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Elimina foto", role: .destructive) { ProgressPhotoActions.removePhoto(from: entry, in: context); dismiss() }
            }
            .fullScreenCover(isPresented: $showingCamera) { CameraPicker { replace($0) }.ignoresSafeArea() }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let picked = UIImage(data: data) { replace(picked) }
                    pickerItem = nil
                }
            }
        }
    }

    private func replace(_ image: UIImage) {
        ProgressPhotoActions.setPhoto(image, on: entry, in: context)
        Haptics.commit()
    }

    private func action(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(Theme.Text.subhead).foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .glassSurface(radius: Theme.Radius.s)
    }
}

/// Due foto affiancate, da scegliere fra le date (di base la più vecchia e la più recente).
private struct PhotoCompareSheet: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let shots: [BodyMeasurement]

    @State private var left: UUID?
    @State private var right: UUID?

    var body: some View {
        NavigationStack {
            ScrollView {
                HStack(alignment: .top, spacing: Theme.Space.s) {
                    side($left, "Foto di sinistra")
                    side($right, "Foto di destra")
                }
                .padding(Theme.Space.l)
            }
            .screenBackground(settings.accentColor)
            .navigationTitle("Confronto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fine") { dismiss() } } }
            .onAppear {
                // dalla più vecchia alla più recente
                if left == nil { left = shots.last?.uuid }
                if right == nil { right = shots.first?.uuid }
            }
        }
    }

    private func side(_ selection: Binding<UUID?>, _ label: String) -> some View {
        VStack(spacing: Theme.Space.s) {
            Picker(label, selection: selection) {
                ForEach(shots, id: \.uuid) { Text(Fmt.date($0.date)).tag(Optional($0.uuid)) }
            }
            .pickerStyle(.menu)
            .tint(settings.accentColor)
            if let shot = shots.first(where: { $0.uuid == selection.wrappedValue }) { CompareImage(sha: shot.photoSha, date: shot.date) }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct CompareImage: View {
    let sha: String
    let date: Date
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() } else { Theme.card }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.s, style: .continuous))
        .accessibilityLabel("Foto del \(Fmt.date(date))".tr)
        .task(id: sha) { image = await ProgressPhotoImages.full(sha) }
    }
}
