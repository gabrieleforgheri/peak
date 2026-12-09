import Foundation
import Observation

/// Le animazioni degli esercizi (GIF di Gym visual): stanno solo sul server, non nell'app né nel repository. Il server dice
/// quali voci del catalogo ne hanno una (`GET /api/animations`); ogni file si scarica la prima volta che serve e resta nella
/// cache del telefono. Senza rete o senza file sul server nessuna voce ne ha una e le viste restano com'erano.
@MainActor @Observable
final class ExerciseAnimations {

    static let shared = ExerciseAnimations()

    /// Gli id del catalogo con un'animazione (l'ultimo elenco avuto dal server, anche offline).
    private(set) var ids: Set<String> = []

    @ObservationIgnored private var loading = false
    @ObservationIgnored private var lastTry = Date.distantPast
    @ObservationIgnored private let folder: URL

    private init() {
        folder = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("animations", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let saved = try? Data(contentsOf: listFile), let list = try? JSONDecoder().decode([String].self, from: saved) { ids = Set(list) }
    }

    private var listFile: URL { folder.appendingPathComponent("ids.json") }

    /// La prima domanda fa partire la richiesta dell'elenco (al massimo una al minuto): chi chiede non deve ricordarsi di caricarlo.
    func has(_ catalogID: String) -> Bool {
        refresh()
        return !catalogID.isEmpty && ids.contains(catalogID)
    }

    private func refresh() {
        guard !loading, Date().timeIntervalSince(lastTry) > 60, let credentials = PeakKeychain.load() else { return }
        loading = true
        lastTry = Date()
        let api = PeakAPI(token: credentials.token)
        let file = listFile
        Task {
            if let list = try? await api.animationIDs() {
                ids = Set(list)
                try? JSONEncoder().encode(list).write(to: file, options: .atomic)
            }
            loading = false
        }
    }

    /// I byte di una GIF (`still` = false) o della miniatura ferma: dalla cache, altrimenti dal server.
    func data(for catalogID: String, still: Bool) async -> Data? {
        guard ids.contains(catalogID) else { return nil }
        let file = folder.appendingPathComponent("\(catalogID).\(still ? "jpg" : "gif")")
        if let cached = try? Data(contentsOf: file) { return cached }
        guard let credentials = PeakKeychain.load(), let data = try? await PeakAPI(token: credentials.token).animation(id: catalogID, still: still) else { return nil }
        try? data.write(to: file, options: .atomic)
        return data
    }
}
