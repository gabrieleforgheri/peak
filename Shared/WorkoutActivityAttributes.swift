import ActivityKit
import Foundation

/// Dati della Live Activity dell'allenamento, condivisi tra app ed estensione.
/// Tutto arriva già pronto da mostrare: l'estensione non conosce il modello.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Ultimo esercizio toccato, vuoto a inizio sessione.
        var exercise: String
        var sets: Int
        var volume: String
        /// Fine del recupero in corso, se c'è.
        var restEnd: Date? = nil
        /// Il prossimo esercizio della lista di oggi, ancora senza serie. `nil` se non c'è.
        var next: String? = nil
        /// La serie prevista che si può spuntare dalla schermata di blocco (8.1): «Serie 2 di 6» e «80 kg × 8». `nil` = niente da spuntare.
        /// Opzionali: uno stato senza questi campi (versione vecchia) si legge lo stesso.
        var setLabel: String? = nil
        var pending: String? = nil
    }

    var startDate: Date
    /// Lingua dell'app all'avvio dell'attività: l'estensione non ha le traduzioni.
    var english: Bool = false
    /// Spagnolo (con `english` vero, così una copia vecchia dell'estensione mostra l'inglese). Opzionale: un'attività avviata da una versione vecchia si legge lo stesso.
    var spanish: Bool? = nil
}
