import Foundation

/// Le scelte della sincronizzazione che si possono prendere senza SwiftData: così `scripts/check_records` le prova con dei vettori.
enum SyncRules {

    /// Cosa fare di un documento arrivato dal server per recuperare i campi nuovi (`SyncService.refreshBeforePush`).
    enum Choice: Equatable {
        /// Si applica intero: il documento locale non ha modifiche da proteggere.
        case refresh
        /// Si prendono dal server solo i campi nuovi: le modifiche locali restano, e il documento partirà.
        case keepLocal
        /// Niente: non c'è nulla da recuperare, o qui il documento non c'è (lo vede il pull di sempre).
        case ignore
    }

    /// Cosa si sa del documento locale. `hashChanged`: il documento di adesso ha un hash diverso da quello registrato (modificato
    /// dopo l'ultima istantanea, quindi ancora non sporco per lo stato); nil = il documento locale non c'è più.
    struct Local {
        var dirty: Bool
        var m: Int64
        var deleted = false
        var skipped = false
        var hashChanged: Bool?
    }

    /// Un documento senza stato locale, cancellato o non applicabile non si tocca. Una modifica fatta dopo l'istantanea (non sporco ma
    /// con l'hash cambiato) non si sovrascrive MAI, qualunque sia la `m` (come `applyRemote`). Un documento sporco vince solo se la sua
    /// `m` è più nuova di quella del server; altrimenti vale il server, come sempre.
    static func choice(local: Local?, docM: Int64, docHasNewFields: Bool) -> Choice {
        guard docHasNewFields, let local, !local.deleted, !local.skipped, let hashChanged = local.hashChanged else { return .ignore }
        if !local.dirty { return hashChanged ? .keepLocal : .refresh }
        return local.m > docM ? .keepLocal : .refresh
    }
}
