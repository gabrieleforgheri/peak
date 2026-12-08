import SwiftUI
import SwiftData

/// Le scritture sulle voci delle misure e sulle loro foto (HEVY 5.1 e 5.3), come `progress.ts` del web. Una voce per data; una voce
/// senza valori, nota e foto non esiste (si cancella). La foto è un file sul telefono (`ProgressPhotos`): il suo file si toglie solo
/// quando nessuna voce lo richiama più.
@MainActor
enum ProgressPhotoActions {

    /// La voce di quel giorno, se c'è (una per data).
    static func entry(on date: Date, in context: ModelContext) -> BodyMeasurement? {
        ((try? context.fetch(FetchDescriptor<BodyMeasurement>())) ?? []).first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    /// Toglie il file di una foto che nessuna voce e nessun allenamento richiama più.
    nonisolated static func dropIfUnused(_ sha: String, in context: ModelContext) {
        guard !sha.isEmpty else { return }
        let used = ((try? context.fetch(FetchDescriptor<BodyMeasurement>())) ?? []).contains { $0.photoSha == sha }
            || ((try? context.fetch(FetchDescriptor<Workout>())) ?? []).contains { $0.photoShas.contains(sha) }
        if !used { ProgressPhotos.remove(sha) }
    }

    /// Mette la foto sulla voce (sostituisce quella che c'era); senza voce usa quella di oggi o ne crea una. Nil se l'immagine non serve.
    @discardableResult
    static func setPhoto(_ image: UIImage, on entry: BodyMeasurement?, in context: ModelContext) -> BodyMeasurement? {
        guard let sha = ProgressPhotos.save(image) else { return nil }
        let target = entry ?? Self.entry(on: Date(), in: context) ?? { let new = BodyMeasurement(date: Date()); context.insert(new); return new }()
        let previous = target.photoSha
        target.photoSha = sha
        try? context.save()
        if previous != sha { dropIfUnused(previous, in: context) }
        return target
    }

    /// Toglie la foto dalla voce: i valori restano; se non c'era altro la voce sparisce.
    static func removePhoto(from entry: BodyMeasurement, in context: ModelContext) {
        let sha = entry.photoSha
        entry.photoSha = ""
        if entry.hasContent { try? context.save() } else { context.delete(entry); try? context.save() }
        dropIfUnused(sha, in: context)
    }

    /// Elimina la voce, con la sua foto.
    static func delete(_ entry: BodyMeasurement, in context: ModelContext) {
        let sha = entry.photoSha
        context.delete(entry)
        try? context.save()
        dropIfUnused(sha, in: context)
    }
}
