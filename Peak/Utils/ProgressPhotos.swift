import UIKit

/// Le foto dei progressi (HEVY 5.3): file JPEG su questo iPhone, indirizzati dal loro sha256, fuori dai documenti di sincronizzazione.
/// Una voce delle misure (`BodyMeasurement.photoSha`) ricorda solo lo sha. Sull'account la foto sale solo con `photosOnAccount`
/// (vedi `SyncService`): spento, né la foto né il suo sha lasciano il telefono.
enum ProgressPhotos {

    /// Lato lungo massimo (come sul web: 1080 px) e peso massimo (il server rifiuta oltre 1 MB).
    static let maxDimension: CGFloat = 1080
    static let maxBytes = 900_000

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("ProgressPhotos", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func url(_ sha: String) -> URL { folder.appendingPathComponent("\(sha).jpg") }

    static func has(_ sha: String) -> Bool { !sha.isEmpty && FileManager.default.fileExists(atPath: url(sha).path) }

    static func data(_ sha: String) -> Data? { sha.isEmpty ? nil : try? Data(contentsOf: url(sha)) }

    static func image(_ sha: String) -> UIImage? { data(sha).flatMap(UIImage.init(data:)) }

    /// Riduce a 1080 px e ricomprime in JPEG sotto il limite del server; poi la salva. Ritorna lo sha256, nil se l'immagine non serve.
    static func save(_ image: UIImage) -> String? {
        let resized = ImageStore.downscale(image, maxDimension: maxDimension)
        var jpeg = resized.jpegData(compressionQuality: 0.75)
        for quality in [0.6, 0.45, 0.3] where (jpeg?.count ?? 0) > maxBytes { jpeg = resized.jpegData(compressionQuality: quality) }
        guard let jpeg, jpeg.count <= maxBytes else { return nil }
        return write(jpeg)
    }

    /// Salva dei byte già pronti (dal server o da un backup) e ritorna il loro sha256.
    @discardableResult
    static func write(_ data: Data) -> String? {
        let sha = PeakAPI.sha256(data)
        if !has(sha) { guard (try? data.write(to: url(sha), options: .atomic)) != nil else { return nil } }
        return sha
    }

    static func remove(_ sha: String) { if !sha.isEmpty { try? FileManager.default.removeItem(at: url(sha)) } }

    /// Toglie i file che nessuna voce richiama più (dopo «Cancella tutti i dati» o un ripristino che sostituisce tutto).
    static func prune(keeping shas: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where !shas.contains(file.deletingPathExtension().lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }
}
