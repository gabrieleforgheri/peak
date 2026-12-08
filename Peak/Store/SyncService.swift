import Foundation
import Observation
import SwiftData

/// Sincronizzazione con il server di Peak (peak.yrb4g.com), per chi ha collegato l'account yG.
///
/// COME FUNZIONA. Niente `modifiedAt` nei modelli e niente "tabella delle cancellazioni": ogni
/// documento (macchinario, serie, pesata…) si codifica in JSON, se ne calcola l'hash e lo si
/// confronta con quello della volta prima (`SyncStore.entries`). Un hash cambiato = modificato;
/// un documento che non c'è più = cancellato (anche quando a sparire è una serie per via di un
/// allenamento eliminato). Si spinge ciò che è cambiato, poi si legge ciò che è cambiato altrove.
/// Su un conflitto vince l'ultima modifica (`m`, in millisecondi, sempre crescente).
///
/// I massimali "da allenamento" non viaggiano: si ricalcolano dalle serie (RecordService).
///
/// FUORI DAL MAIN. La codifica di tutto il database (e gli hash) si fa in un'istantanea (`SyncSnapshot`)
/// su un contesto a parte, in background: il main resta libero. Si spinge ciò che l'istantanea contiene,
/// e l'hash salvato è sempre quello dei byte spinti. Solo `commit` (documenti arrivati dal server)
/// codifica sul main, per registrare esattamente ciò che ha applicato.
///
/// SICUREZZA DEI DATI. Prima di cancellare o sostituire qualcosa in locale si scrive
/// `Documents/Peak-prima-del-collegamento.json`, e la rete si usa PRIMA delle modifiche locali:
/// se manca la connessione a metà, i dati dell'iPhone non sono toccati. Se lo store non si apre
/// (contenitore in memoria di emergenza) la sincronizzazione resta spenta, per non spingere
/// al server un "tutto cancellato".
@MainActor
@Observable
final class SyncService {

    static let shared = SyncService()

    enum State: Equatable {
        /// Nessun account collegato: l'app funziona in locale, come sempre.
        case disconnected
        /// Login fatto ma scelta non ancora completata (server vuoto o in conflitto): il token non è
        /// salvato e non si sincronizza, così un'interruzione a metà non unisce i dati a caso.
        case onboarding
        case connected
        /// Il server non riconosce più questo iPhone: i dati restano qui, serve collegare di nuovo.
        case expired
    }

    private(set) var state: State = .disconnected
    private(set) var credentials: PeakCredentials?
    private(set) var isSyncing = false
    private(set) var lastSync: Date?
    private(set) var lastError: String?
    private(set) var pendingCount = 0

    // MARK: - Stato su disco

    struct Entry: Codable {
        var h: String
        var m: Int64
        var dirty: Bool
        var deleted: Bool
        /// Documento arrivato ma non applicabile (manca il genitore): non va mai trattato come cancellato.
        var skipped = false
    }

    struct SyncStore: Codable {
        var sub = ""
        var cursor = 0
        var entries: [String: Entry] = [:]
        var uploadedPhotos: Set<String> = []
        /// Il formato dei documenti con cui questo stato è stato allineato al server (`PeakAPI.format`). Assente = scritto da
        /// una versione di prima della fase 0. DEVE restare opzionale: un file vecchio senza la chiave deve ancora decodificarsi,
        /// altrimenti lo stato ripartirebbe da zero e ogni documento risulterebbe da rimandare.
        var format: Int?
        /// Le chiavi delle impostazioni che questo stato conosce. Una chiave che l'app ha e qui manca è nata con un aggiornamento:
        /// il suo valore locale è quello di base e NON deve partire sopra quello che il server ha già (vedi `detect`).
        /// Opzionale per lo stesso motivo di `format`; assente = quelle che hanno già un documento in `entries`.
        var settingKeys: [String]?
        /// Chiavi nuove (`setting:...`) in attesa che il server dica il suo valore: si scarica prima di spingere qualsiasi cosa.
        var pendingSettings: [String]?
    }

    private var store = SyncStore()
    private var container: ModelContainer?
    private var settings: AppSettings?
    private var debounce: Task<Void, Never>?
    private var allowMassDeletion = false
    private let photoCache = PhotoShaCache()
    /// Un salvataggio è arrivato durante un giro: ne serve un altro (l'istantanea potrebbe non averlo visto).
    private var needsAnotherRound = false
    /// Giri falliti di fila per mancanza di rete.
    private var offlineTries = 0
    /// Cresce quando lo stato cambia sotto un giro (sostituzione, collegamento): l'istantanea di prima non vale più.
    private var generation = 0
    /// Sha delle foto locali dell'ultima istantanea, solo durante un giro: evita di rileggerle tutte sul main.
    private var knownPhotos: Set<String>?

    private static var stateURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("peak-sync.json")
    }

    private var context: ModelContext { container!.mainContext }
    private var api: PeakAPI? { credentials.map { PeakAPI(token: $0.token) } }
    /// Per le chiamate agli amici, che stanno fuori dalla sincronizzazione.
    var peakAPI: PeakAPI? { api }

    var isConnected: Bool { state == .connected || state == .expired }

    // MARK: - Avvio

    func configure(container: ModelContainer, settings: AppSettings) {
        guard self.container == nil else { return }
        self.container = container
        self.settings = settings
        credentials = PeakKeychain.load()
        if let credentials {
            store = (try? JSONDecoder().decode(SyncStore.self, from: Data(contentsOf: Self.stateURL))) ?? SyncStore()
            // Un altro account sullo stesso telefono: lo stato dell'altro non vale.
            if store.sub != credentials.sub { store = SyncStore(sub: credentials.sub) }
            state = .connected
            updatePending()
        }
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            Task { @MainActor in
                SyncService.shared.requestSync()
            }
        }
        watchSettings()
    }

    /// Le impostazioni non passano dal database: se ne cambia una di quelle condivise, da qualunque schermata, si sincronizza.
    private func watchSettings() {
        guard let settings else { return }
        withObservationTracking { _ = SyncDocs.settingDocs(settings) } onChange: {
            Task { @MainActor in
                SyncService.shared.requestSync()
                SyncService.shared.watchSettings()
            }
        }
    }

    // MARK: - Quando sincronizzare

    /// Dopo una modifica si aspetta un attimo: una raffica di salvataggi fa un solo giro.
    func requestSync() {
        guard isConnected, !AppStore.isFallback else { return }
        if isSyncing { needsAnotherRound = true } else { sync(in: 2) }
    }

    private func sync(in seconds: Int) {
        debounce?.cancel()
        debounce = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { await syncNow() }
        }
    }

    func syncNow() async {
        guard state == .connected, !AppStore.isFallback, !isSyncing, let api, container != nil else { return }
        isSyncing = true
        let epoch = generation
        // Il permesso vale per un solo confronto, ma solo se c'era già prima dell'istantanea: uno dato
        // mentre lei lavora serve al giro dopo (che `needsAnotherRound` garantisce).
        let permitted = allowMassDeletion
        defer {
            isSyncing = false; knownPhotos = nil; updatePending(); persist()
            // Un salvataggio durante il giro: l'istantanea può non averlo visto. Il giro dopo, se non c'è
            // nulla da spingere né da applicare, non salva niente e quindi non ne chiama un altro.
            if needsAnotherRound { needsAnotherRound = false; requestSync() }
        }
        do {
            var snapshot = try await takeSnapshot()
            // Nel frattempo è cambiato lo stato (sostituzione dei dati, scollegamento): l'istantanea è vecchia.
            guard state == .connected, epoch == generation else { needsAnotherRound = state == .connected; return }
            knownPhotos = snapshot.photoShas
            try detect(snapshot)
            // Prima di spingere qualsiasi cosa: ciò che il server ha e qui manca (campi nuovi dei documenti, impostazioni nuove) si recupera.
            guard let refreshed = try await refreshBeforePush(api, epoch: epoch) else { return } // lo stato è cambiato: niente push
            if refreshed {
                // il push spedisce i byte dell'istantanea: dopo aver cambiato i documenti va rifatta
                snapshot = try await takeSnapshot()
                guard state == .connected, epoch == generation else { needsAnotherRound = state == .connected; return }
                knownPhotos = snapshot.photoShas
                try detect(snapshot)
            }
            if permitted { allowMassDeletion = false }
            try await uploadPhotos(api, snapshot)
            try await push(api, snapshot)
            try await pull(api)
            lastSync = Date()
            offlineTries = 0
            lastError = rejected.isEmpty ? nil : String(format: "Rifiutati dal server: %d".tr, rejected.count)
        } catch PeakAPIError.unauthorized {
            state = .expired
        } catch {
            lastError = error.localizedDescription
            // Niente rete per un attimo (in palestra capita): si riprova da soli, sempre più di rado. Poi basta riaprire l'app.
            if case PeakAPIError.offline = error, offlineTries < 5 {
                offlineTries += 1
                sync(in: 10 << offlineTries)
            }
        }
    }

    // MARK: - Cosa è cambiato

    private func sha(of exercise: Exercise) -> String {
        guard let photo = exercise.photo, !photo.isEmpty else { return "" }
        return photoCache.sha(exercise.uuid, photo)
    }

    /// La foto dei progressi è sull'account (salita da qui o scaricata dal server): solo allora il suo sha entra nei documenti.
    private func onAccount(_ sha: String) -> Bool { store.uploadedPhotos.contains(sha) }

    /// Tutto, sul contesto principale: solo per `commit`, che deve registrare ciò che ha appena applicato.
    private func encode() throws -> SyncDocs.Encoded {
        try SyncDocs.encodeAll(context: context, settings: settings!, photoSha: { sha(of: $0) }, onAccount: { onAccount($0) })
    }

    /// L'istantanea dei documenti locali. La parte pesante (leggere ogni macchinario, serie, pesata, codificare,
    /// calcolare gli hash) gira in background su un contesto nuovo; sul main restano solo le impostazioni.
    /// Un salvataggio fatto mentre l'istantanea si prepara può mancarle, ma non si perde: `needsAnotherRound` lo recupera.
    private func takeSnapshot() async throws -> SyncSnapshot {
        let container = container!
        let cache = photoCache
        let uploaded = store.uploadedPhotos
        // le foto dei progressi salgono solo con l'opzione accesa: spenta, nessun byte né sha lascia il telefono
        let sendProgress = settings!.photosOnAccount
        var snapshot = try await Task.detached(priority: .utility) { () throws -> SyncSnapshot in
            let context = ModelContext(container)
            var snapshot = SyncSnapshot()
            let encoded = try SyncDocs.encodeModels(context: context, photoSha: { exercise in
                guard let photo = exercise.photo, !photo.isEmpty else { return "" }
                let sha = cache.sha(exercise.uuid, photo)
                snapshot.photoShas.insert(sha)
                if !uploaded.contains(sha) { snapshot.newPhotos[sha] = photo }
                return sha
            }, onAccount: { uploaded.contains($0) }, localPhoto: { sha in
                if sendProgress, snapshot.newProgressPhotos[sha] == nil, let bytes = ProgressPhotos.data(sha) { snapshot.newProgressPhotos[sha] = bytes }
            }, workoutPhoto: { sha in
                if !uploaded.contains(sha), snapshot.newPhotos[sha] == nil, let bytes = ProgressPhotos.data(sha) { snapshot.newPhotos[sha] = bytes }
            })
            snapshot.add(encoded)
            return snapshot
        }.value
        snapshot.add(SyncDocs.settingDocs(settings!))
        return snapshot
    }

    private static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    /// Confronta i documenti dell'istantanea con quelli dell'ultima volta e segna cosa va spinto.
    private func detect(_ snapshot: SyncSnapshot) throws {
        let now = Self.nowMs()

        // Un'impostazione nata con un aggiornamento (chiave che questo stato non conosce) che vale ancora quella di base: spingerla
        // sovrascriverebbe il valore già scelto sul sito. Si registra pulita e si chiede prima al server (`refreshBeforePush`).
        // Se è già diversa dal valore di base è una scelta dell'utente: va come ogni modifica (`SyncRules.settingIsPending`).
        let knownSettings = Set(store.settingKeys ?? store.entries.keys.compactMap { $0.hasPrefix("setting:") ? String($0.dropFirst(8)) : nil })
        for (key, h) in snapshot.hashes {
            if let entry = store.entries[key], entry.h == h, !entry.deleted { continue }
            let name = String(key.dropFirst(8))
            if key.hasPrefix("setting:"), SyncRules.settingIsPending(
                known: knownSettings.contains(name), hasEntry: store.entries[key] != nil, isDefault: SyncDocs.defaultSettingHash(name) == h
            ) {
                store.entries[key] = Entry(h: h, m: 0, dirty: false, deleted: false)
                store.pendingSettings = (store.pendingSettings ?? []) + [key]
                continue
            }
            let previous = store.entries[key]?.m ?? 0
            store.entries[key] = Entry(h: h, m: max(now, previous + 1), dirty: true, deleted: false)
        }

        let gone = store.entries.filter { snapshot.hashes[$0.key] == nil && !$0.value.deleted && !$0.value.skipped }
        // Un'ondata di cancellazioni non voluta (un contenitore svuotato per un guasto) non deve
        // arrivare al server: si ferma finché non la si conferma (erase all).
        let live = store.entries.values.filter { !$0.deleted }.count
        if gone.count > 20, gone.count * 2 > live, !allowMassDeletion {
            lastError = "Sincronizzazione sospesa: molte voci risultano cancellate. Se è voluto, usa «Cancella tutti i dati»."
            throw SyncGuardError.massDeletion
        }
        for (key, entry) in gone {
            store.entries[key] = Entry(h: "", m: max(now, entry.m + 1), dirty: true, deleted: true)
        }
        store.settingKeys = SyncDocs.settingKeys
    }

    private enum SyncGuardError: Error { case massDeletion }

    /// PRIMA DEL PUSH: ciò che il server ha e qui manca. Due casi, con UN solo scaricamento completo (cursore 0; il cursore
    /// salvato non si tocca: il pull di sempre riprende da dov'era).
    ///
    /// 1. LA PRIMA SINCRONIZZAZIONE DOPO L'AGGIORNAMENTO (`format` assente o minore di `PeakAPI.format`). L'app di prima non
    ///    conosce i campi della fase 0 e, applicando un documento, li butta: spingere un documento modificato con `formato: 2` li
    ///    azzererebbe anche sul server. Per ogni documento del server con campi nuovi che qui esiste, `SyncRules.choice` decide:
    ///    - non modificato (hash uguale a quello registrato): si applica intero anche a parità di `m`, e resta pulito;
    ///    - modificato dopo l'istantanea (non sporco, hash cambiato): MAI sovrascritto, qualunque sia la `m`; si prendono i soli
    ///      campi nuovi e il giro dopo lo spinge;
    ///    - sporco: con `m` più nuova di quella del server si prendono i soli campi nuovi (le modifiche restano, poi parte);
    ///      altrimenti vince il server, come sempre.
    /// 2. LE IMPOSTAZIONI NUOVE (`store.pendingSettings`, messe da `detect`: chiavi che l'app ha e lo stato non conosce, di questo
    ///    aggiornamento o di uno futuro): si applica il valore del server se c'è; se il server non ha nulla resta quello locale,
    ///    di base, che non viene spinto finché l'utente non lo cambia.
    /// Rete e foto finiscono PRIMA: `encode()` e il controllo degli hash si fanno dopo l'ultimo `await`, subito prima di applicare,
    /// così una modifica fatta durante lo scaricamento non si perde. Se la rete manca a metà l'errore esce prima del push e né
    /// `format` né `pendingSettings` cambiano: si riprova al giro dopo, e nel frattempo non parte nulla.
    /// Ritorna `true` se ha cambiato qualcosa in locale (l'istantanea va rifatta), `false` se no.
    /// Ritorna nil se durante l'attesa lo stato è cambiato (scollegamento, altro account, sostituzione dei dati): non si tocca
    /// nulla e il chiamante esce SENZA spingere, con la stessa regola di `needsAnotherRound` di sempre.
    private func refreshBeforePush(_ api: PeakAPI, epoch: Int) async throws -> Bool? {
        let formatDue = (store.format ?? 0) < PeakAPI.format
        let pending = Set(store.pendingSettings ?? [])
        guard formatDue || !pending.isEmpty else { return false }
        let answer = try await api.pull(since: 0)
        let candidates = formatDue ? answer.docs.filter(SyncDocs.hasNewFields) : []
        // Le misure (fase 5): fino a questo aggiornamento il server non le mandava a chi non dichiarava `formato`, quindi il cursore
        // salvato è già oltre di loro e il pull di sempre non le vedrebbe mai. Questa lettura da 0 le porta, una volta sola.
        let measurementDocs = formatDue ? answer.docs.filter { $0.kind == "measurement" } : []
        let photos = try await downloadPhotos(for: candidates + measurementDocs, api)
        guard state == .connected, epoch == generation else { needsAnotherRound = state == .connected; return nil }

        // da qui nessun `await`: ciò che si decide vale quando si applica
        let current = try encode()
        func hashChanged(_ key: String) -> Bool? { current[key].map { SyncDocs.hash($0) != store.entries[key]?.h } }
        var refresh: [WireDoc] = []
        var keepLocal: [WireDoc] = []
        for doc in candidates {
            let local = store.entries[doc.key].map {
                SyncRules.Local(dirty: $0.dirty, m: $0.m, deleted: $0.deleted, skipped: $0.skipped, hashChanged: hashChanged(doc.key))
            }
            switch SyncRules.choice(local: local, docM: doc.m, docHasNewFields: true) {
            case .refresh: refresh.append(doc)
            case .keepLocal:
                keepLocal.append(doc)
                if local?.dirty == false { needsAnotherRound = true } // cambiato dopo l'istantanea: il giro dopo lo vede
            case .ignore: break
            }
        }
        // le misure seguono le regole del pull di sempre (modifica locale più nuova, o fatta dopo l'istantanea, vince)
        refresh += filterWanted(measurementDocs, current: current, force: false)
        for doc in answer.docs where !doc.deleted && doc.kind == "setting" && pending.contains(doc.key) {
            // cambiata qui mentre si scaricava: vince quella locale
            if hashChanged(doc.key) == false { refresh.append(doc) } else { needsAnotherRound = true }
        }
        if !refresh.isEmpty { try commit(refresh, photos: photos) }
        if !keepLocal.isEmpty {
            try SyncDocs.mergeNewFields(keepLocal, context: context)
            try context.save()
            RecordService.recomputeAll(context: context)
        }
        if formatDue { store.format = PeakAPI.format }
        store.pendingSettings = nil
        persist()
        return !refresh.isEmpty || !keepLocal.isEmpty
    }

    private func updatePending() {
        pendingCount = store.entries.values.filter(\.dirty).count
    }

    private func persist() {
        guard credentials != nil, let data = try? JSONEncoder().encode(store) else { return }
        try? data.write(to: Self.stateURL, options: .atomic)
    }

    // MARK: - Foto

    /// Le foto nuove salgono PRIMA del documento che le richiama.
    private func uploadPhotos(_ api: PeakAPI, _ snapshot: SyncSnapshot) async throws {
        for (digest, data) in snapshot.newPhotos {
            guard !store.uploadedPhotos.contains(digest) else { continue }
            do {
                try await api.putPhoto(sha: digest, data: data)
                store.uploadedPhotos.insert(digest)
            } catch PeakAPIError.accountNotEmpty {
                store.uploadedPhotos.insert(digest) // troppe foto sul server: il macchinario resta senza, non si blocca tutto
            }
        }
        // Foto dei progressi (solo con l'opzione accesa, `takeSnapshot`): se il server dice «troppe foto» restano sul telefono e si
        // riprova al giro dopo. Salite, il documento della voce le richiama: serve un altro giro, che le vede in `uploadedPhotos`.
        progressPhotosFull = false
        for (digest, data) in snapshot.newProgressPhotos where !store.uploadedPhotos.contains(digest) {
            do {
                try await api.putPhoto(sha: digest, data: data)
                store.uploadedPhotos.insert(digest)
                needsAnotherRound = true
            } catch PeakAPIError.accountNotEmpty {
                progressPhotosFull = true
            }
        }
    }

    /// Il server ha rifiutato una foto dei progressi perché ne ha già troppe: resta solo sul telefono (lo dice la pagina Misure).
    private(set) var progressPhotosFull = false

    /// Spegnendo `photosOnAccount`, dopo conferma: le foto già sull'account non vi stanno più. I documenti ripartono senza `photo`, le
    /// copie sul telefono restano e il server toglie i byte con la pulizia notturna (nessuna voce li richiama più).
    func removeProgressPhotosFromAccount() {
        guard let container else { return }
        let shas = Set(((try? container.mainContext.fetch(FetchDescriptor<BodyMeasurement>())) ?? []).map(\.photoSha).filter { !$0.isEmpty })
        store.uploadedPhotos.subtract(shas)
        persist()
        requestSync()
    }

    /// Quante foto dei progressi sono già sull'account e quante solo su questo iPhone.
    func progressPhotoCounts(_ measurements: [BodyMeasurement]) -> (onAccount: Int, deviceOnly: Int) {
        let shas = measurements.map(\.photoSha).filter { !$0.isEmpty }
        let on = shas.filter { store.uploadedPhotos.contains($0) }.count
        return (on, shas.count - on)
    }

    private func downloadPhotos(for docs: [WireDoc], _ api: PeakAPI) async throws -> [String: Data] {
        // Durante un giro bastano gli sha dell'istantanea; altrimenti (es. sostituzione dei dati) si leggono tutte.
        var local = knownPhotos ?? []
        if knownPhotos == nil {
            for exercise in try context.fetch(FetchDescriptor<Exercise>()) { local.insert(sha(of: exercise)) }
        }
        var out: [String: Data] = [:]
        for doc in docs where doc.kind == "exercise" && !doc.deleted {
            guard let digest = doc.data?["photo"] as? String, !digest.isEmpty, !local.contains(digest), out[digest] == nil else { continue }
            do {
                out[digest] = try await api.photo(sha: digest)
            } catch PeakAPIError.server(404) {
                continue // il server non ha la foto (rifiutata o mai caricata): il macchinario resta senza, come sul web
            }
            store.uploadedPhotos.insert(digest)
        }
        // Foto dei progressi che il server richiama: sull'account lo sono comunque (il documento le porta); i byte si scaricano
        // solo se questo iPhone non li ha già. Una foto che il server non ha resta senza file: la vista mostra un segnaposto.
        for doc in docs where doc.kind == "measurement" && !doc.deleted {
            guard let digest = doc.data?["photo"] as? String, !digest.isEmpty else { continue }
            store.uploadedPhotos.insert(digest)
            guard !ProgressPhotos.has(digest), out[digest] == nil else { continue }
            do {
                out[digest] = try await api.photo(sha: digest)
            } catch PeakAPIError.server(404) {
                continue
            }
        }
        // Foto di un allenamento (formato 3, ancora senza interfaccia): si tengono come quelle dei progressi, perché il backup le riscriva
        // intere. Un allenamento non le crea da qui, quindi sono sempre già sull'account.
        for doc in docs where doc.kind == "workout" && !doc.deleted {
            for digest in SyncDocs.validPhotos(doc.data?["photos"] as? [String] ?? []) {
                store.uploadedPhotos.insert(digest)
                guard !ProgressPhotos.has(digest), out[digest] == nil else { continue }
                do {
                    out[digest] = try await api.photo(sha: digest)
                } catch PeakAPIError.server(404) {
                    continue
                }
            }
        }
        return out
    }

    // MARK: - Push e pull

    private func push(_ api: PeakAPI, _ snapshot: SyncSnapshot) async throws {
        // i documenti che il server ha scartato non si rimandano finché non cambiano (stessa `m`)
        let dirty = store.entries.filter { $0.value.dirty && rejected[$0.key] != $0.value.m }.sorted { $0.key < $1.key }
        let batchSize = 500
        var index = 0
        while index < dirty.count {
            let chunk = Array(dirty[index..<min(index + batchSize, dirty.count)])
            index += batchSize
            let docs: [WireDoc] = chunk.compactMap { key, entry in
                let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return nil }
                if entry.deleted { return WireDoc(kind: parts[0], uuid: parts[1], data: nil, m: entry.m, deleted: true) }
                guard let bytes = snapshot.json[key], let data = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any] else { return nil }
                return WireDoc(kind: parts[0], uuid: parts[1], data: data, m: entry.m, deleted: false)
            }
            let answer = try await api.push(docs)
            let lost = Set(answer.rejected.map(\.key))
            let discarded = Set(answer.discarded)
            // pulito solo ciò che è davvero partito e il server ha accettato
            let sent = Set(docs.map(\.key))
            for (key, entry) in chunk where sent.contains(key) && !lost.contains(key) && !discarded.contains(key) {
                if var current = store.entries[key], current.m == entry.m { current.dirty = false; store.entries[key] = current; rejected[key] = nil }
            }
            // scartati dal server: restano sporchi (non si perdono), ma non si rimandano finché non cambiano
            for key in answer.discarded {
                guard let entry = store.entries[key], entry.dirty else { continue }
                rejected[key] = entry.m
                Log.sync.notice("Documento scartato dal server: \(key, privacy: .private)")
            }
            // perso contro una versione più nuova: vale quella del server
            if !answer.rejected.isEmpty { try await applyRemote(answer.rejected, api: api, force: true) }
        }
    }

    /// Documenti scartati dal server, con la `m` che ha rifiutato (solo in memoria, come sul web).
    private var rejected: [String: Int64] = [:]

    private func pull(_ api: PeakAPI) async throws {
        let answer = try await api.pull(since: store.cursor)
        try await applyRemote(answer.docs, api: api, force: false)
        store.cursor = answer.rev
    }

    /// Applica documenti arrivati dal server. Un documento locale modificato dopo vince (e partirà
    /// al prossimo giro), a meno di `force`; uno uguale a quello che abbiamo già si salta.
    private func applyRemote(_ docs: [WireDoc], api: PeakAPI, force: Bool) async throws {
        // Una modifica fatta dopo l'istantanea non è ancora "sporca" per lo stato: si vede dal documento
        // locale di adesso, che non ha più l'hash registrato. Quel documento non si sovrascrive: parte al prossimo giro.
        let current = force ? [:] : try encode()
        let wanted = filterWanted(docs, current: current, force: force)
        guard !wanted.isEmpty else { return }
        let photos = try await downloadPhotos(for: wanted, api)
        try commit(wanted, photos: photos)
    }

    /// Quali dei documenti arrivati si applicano: non quelli con una modifica locale più nuova, né già uguali, né toccati dopo l'istantanea.
    private func filterWanted(_ docs: [WireDoc], current: SyncDocs.Encoded, force: Bool) -> [WireDoc] {
        docs.filter { doc in
            guard !force, let entry = store.entries[doc.key] else { return true }
            if entry.dirty && entry.m > doc.m { return false }
            if !entry.dirty && entry.m == doc.m && entry.deleted == doc.deleted { return false }
            if !entry.dirty, !entry.deleted, !doc.deleted, let data = current[doc.key], SyncDocs.hash(data) != entry.h {
                needsAnotherRound = true
                return false
            }
            return true
        }
    }

    /// La parte che tocca i modelli: sincrona, dopo che la rete ha finito.
    private func commit(_ docs: [WireDoc], photos: [String: Data]) throws {
        knownPhotos = nil // le foto locali stanno per cambiare: l'elenco dell'istantanea non vale più
        let applied = try SyncDocs.apply(docs, context: context, settings: settings!, photos: photos, onAccount: { onAccount($0) })
        try context.save()
        RecordService.recomputeAll(context: context)

        let encoded = try encode()
        let times = Dictionary(docs.map { ($0.key, $0.m) }, uniquingKeysWith: { _, last in last })
        for key in applied.upserted {
            guard let data = encoded[key] else { continue }
            store.entries[key] = Entry(h: SyncDocs.hash(data), m: times[key] ?? Self.nowMs(), dirty: false, deleted: false)
        }
        for key in applied.deleted { store.entries[key] = Entry(h: "", m: times[key] ?? Self.nowMs(), dirty: false, deleted: true) }
        for key in applied.skipped { store.entries[key] = Entry(h: "", m: times[key] ?? Self.nowMs(), dirty: false, deleted: false, skipped: true) }
    }

    // MARK: - Collegare e scollegare

    /// Dopo il login: il token è dell'iPhone, e lo stato di sincronizzazione riparte da zero. Resta in
    /// memoria (stato `onboarding`) finché `completeConnection()` non lo salva nel portachiavi.
    func connect(_ credentials: PeakCredentials) {
        self.credentials = credentials
        generation += 1
        store = SyncStore(sub: credentials.sub)
        store.format = PeakAPI.format
        store.settingKeys = SyncDocs.settingKeys // un collegamento nuovo: le impostazioni di questo iPhone partono come sempre
        state = .onboarding
        lastError = nil
    }

    /// La scelta è andata a buon fine: da qui in poi l'iPhone sincronizza.
    func completeConnection() {
        guard state == .onboarding, let credentials else { return }
        PeakKeychain.save(credentials)
        state = .connected
        persist()
        updatePending()
    }

    /// Annullato (o fallito) a metà: l'iPhone torna com'era, senza account.
    func cancelConnection() {
        guard state == .onboarding else { return }
        credentials = nil
        store = SyncStore()
        state = .disconnected
    }

    /// Scollega questo iPhone: i dati restano com'erano, come prima del collegamento. Il token
    /// sul server resta finché non lo si revoca da yrb4g.com/account/peak.
    func disconnect() {
        debounce?.cancel()
        PeakKeychain.clear()
        credentials = nil
        generation += 1
        state = .disconnected
        store = SyncStore()
        lastSync = nil
        lastError = nil
        pendingCount = 0
        try? FileManager.default.removeItem(at: Self.stateURL)
    }

    /// Dopo la scadenza: un nuovo login dello stesso account riprende da dove si era, senza domande.
    func renew(_ credentials: PeakCredentials) -> Bool {
        guard state == .expired, credentials.sub == store.sub else { return false }
        PeakKeychain.save(credentials)
        self.credentials = credentials
        state = .connected
        return true
    }

    /// Alla cancellazione di tutto i dati spariscono davvero anche dal server: la guardia non deve fermarla.
    func permitMassDeletion() { allowMassDeletion = true }

    // MARK: - Il primo collegamento

    struct ServerInfo {
        /// Ha già macchinari, allenamenti, massimali o pesate (le sole impostazioni non contano).
        let hasData: Bool
    }

    func inspectServer() async throws -> ServerInfo {
        guard let api else { throw PeakAPIError.unauthorized }
        guard !hasActiveWorkout else { throw BackupError.workoutInProgress }
        let answer = try await api.pull(since: 0)
        return ServerInfo(hasData: answer.docs.contains { !$0.deleted && $0.kind != "setting" })
    }

    /// Ha l'iPhone qualcosa di suo (allenamenti, massimali o pesate), oltre al catalogo di serie?
    func localHasUserData() -> Bool {
        let workouts = (try? context.fetchCount(FetchDescriptor<Workout>())) ?? 0
        let records = (try? context.fetchCount(FetchDescriptor<MaxRecord>())) ?? 0
        let weights = (try? context.fetchCount(FetchDescriptor<BodyWeightEntry>())) ?? 0
        let measurements = (try? context.fetchCount(FetchDescriptor<BodyMeasurement>())) ?? 0
        return workouts + records + weights + measurements > 0
    }

    var localHasExercises: Bool {
        ((try? context.fetchCount(FetchDescriptor<Exercise>())) ?? 0) > 0
    }

    var hasActiveWorkout: Bool {
        ((try? context.fetch(FetchDescriptor<Workout>())) ?? []).contains { $0.endedAt == nil }
    }

    /// Prima di toccare qualcosa: una copia leggibile nell'app File, accanto al backup automatico.
    func writePreConnectionBackup() throws {
        let data = try BackupService.data(context: context)
        try data.write(to: BackupService.documentsURL.appendingPathComponent("Peak-prima-del-collegamento.json"), options: .atomic)
    }

    /// Carica i dati dell'iPhone sul server (`first`: la prima scelta su un account vuoto).
    func uploadLocalData(replace: Bool, first: Bool) async throws {
        guard let api else { throw PeakAPIError.unauthorized }
        // le foto dei progressi vanno col file solo se l'utente ha acceso l'opzione: altrimenti restano sul telefono
        try await api.importBackup(BackupService.data(context: context, includeProgressPhotos: settings?.photosOnAccount ?? false), replace: replace, first: first)
    }

    func uploadBackup(_ data: Data, replace: Bool, first: Bool) async throws {
        guard let api else { throw PeakAPIError.unauthorized }
        // le foto dei progressi di un file non partono per il server se l'opzione è spenta (`replaceLocalWithServer(attachingPhotosFrom:)` le rimette qui)
        let body = settings?.photosOnAccount == true ? data : BackupService.removingProgressPhotos(from: data)
        try await api.importBackup(body, replace: replace, first: first)
    }

    /// Sostituisce i dati dell'iPhone con quelli del server. La rete si usa per prima: se cade, i dati
    /// locali non sono stati toccati.
    /// Le foto dei progressi che il server non ha restano legate alle loro voci (stesso uuid): quelle già qui, e quelle di un file appena importato
    /// (`attachingPhotosFrom`).
    func replaceLocalWithServer(attachingPhotosFrom backup: Data? = nil) async throws {
        guard let api else { throw PeakAPIError.unauthorized }
        let answer = try await api.pull(since: 0)
        let devicePhotos = Dictionary(((try? context.fetch(FetchDescriptor<BodyMeasurement>())) ?? []).filter { !$0.photoSha.isEmpty && !onAccount($0.photoSha) }.map { ($0.uuid, $0.photoSha) },
                                      uniquingKeysWith: { first, _ in first })
        knownPhotos = nil // un giro in corso non deve prestare il suo elenco: qui le foto locali si leggono davvero
        let photos = try await downloadPhotos(for: answer.docs, api)

        try context.delete(model: WorkoutSet.self)
        try context.delete(model: Workout.self)
        try context.delete(model: MaxRecord.self)
        try context.delete(model: Exercise.self)
        try context.delete(model: BodyWeightEntry.self)
        try context.delete(model: BodyMeasurement.self)
        try context.delete(model: WorkoutTemplate.self)
        try context.delete(model: WorkoutProgram.self)
        try context.save()
        generation += 1
        photoCache.reset()
        store.entries = [:]

        try commit(answer.docs, photos: photos)
        for m in (try? context.fetch(FetchDescriptor<BodyMeasurement>())) ?? [] where m.photoSha.isEmpty {
            if let sha = devicePhotos[m.uuid], ProgressPhotos.has(sha) { m.photoSha = sha }
        }
        try context.save()
        if let backup { BackupService.attachProgressPhotos(from: backup, context: context) }
        store.cursor = answer.rev
        // tutto scaricato e applicato da questa versione: niente da recuperare
        store.format = PeakAPI.format
        store.settingKeys = SyncDocs.settingKeys
        store.pendingSettings = nil
        persist()
        updatePending()
        lastSync = Date()
    }
}

// MARK: - Istantanea e cache delle foto (usate fuori dal main)

/// I documenti locali a un certo istante: byte JSON (chiavi ordinate) e relativi hash.
private struct SyncSnapshot: Sendable {
    var hashes: [String: String] = [:]
    var json: [String: Data] = [:]
    /// Sha delle foto presenti in locale.
    var photoShas: Set<String> = []
    /// Foto non ancora salite, coi byte letti insieme allo sha: documento e file non possono divergere.
    var newPhotos: [String: Data] = [:]
    /// Foto dei progressi ancora solo sul telefono, da caricare solo con `photosOnAccount`.
    var newProgressPhotos: [String: Data] = [:]

    mutating func add(_ docs: SyncDocs.Encoded) {
        for (key, doc) in docs {
            let bytes = SyncDocs.bytes(doc)
            json[key] = bytes
            hashes[key] = PeakAPI.sha256(bytes)
        }
    }
}

/// Sha256 delle foto già calcolati (rileggerli costa): usata dal main e dal background.
private final class PhotoShaCache: @unchecked Sendable {
    private var items: [UUID: (count: Int, hash: Int, sha: String)] = [:]
    private let lock = NSLock()

    func sha(_ uuid: UUID, _ photo: Data) -> String {
        let hash = photo.hashValue
        lock.lock()
        let cached = items[uuid]
        lock.unlock()
        if let cached, cached.count == photo.count, cached.hash == hash { return cached.sha }
        let value = PeakAPI.sha256(photo)
        lock.lock()
        items[uuid] = (photo.count, hash, value)
        lock.unlock()
        return value
    }

    func reset() {
        lock.lock()
        items = [:]
        lock.unlock()
    }
}
