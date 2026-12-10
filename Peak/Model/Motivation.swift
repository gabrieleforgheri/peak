import Foundation

/// Le frasi dell'eroe in Allenamento: una diversa ogni giorno, poi a rotazione.
enum Motivation {
    private static let italian = [
        "Oggi è un buon giorno per battere il tuo record.",
        "Ogni vetta comincia con un primo passo.",
        "La costanza batte il talento.",
        "Il peso non si alza da solo.",
        "Niente scuse, solo serie.",
        "Sei più forte di ieri. Domani lo sarai di più.",
        "Fatica oggi, orgoglio domani.",
        "Un record nasce da una serie normale.",
        "Respira, spingi, ripeti.",
        "La vetta non si vede dal divano.",
        "Il tuo unico avversario è la scheda di ieri.",
        "Piccoli passi, grandi carichi.",
        "Ogni ripetizione conta.",
        "Chi si allena oggi ringrazia domani.",
        "Riposa se serve, ma non mollare.",
        "Un allenamento alla volta.",
        "Costruisci oggi, quello che sarai domani.",
        "La disciplina è la via, per ogni vetta.",
        "Non contare i giorni, fai contare i giorni.",
        "La forza cresce, quando pensi di non farcela.",
        "Focalizzati sull'obiettivo, dimentica il rumore.",
        "Ogni goccia di sudore, è un passo avanti.",
        "Vinci la mente, e il corpo seguirà.",
        "Il ferro non mente mai, ti dice sempre chi sei.",
        "Supera i tuoi limiti, un chilo alla volta.",
        "La determinazione, trasforma la fatica in forza.",
        "Non fermarti quando sei stanco, fermati quando hai finito.",
        "Non cercare scorciatoie, la salita fa parte del viaggio.",
        "La motivazione ti fa partire, l'abitudine ti fa andare avanti.",
        "Una serie in più oggi, un record in più domani.",
        "Fidati del processo, i risultati arriveranno.",
        "Non serve essere perfetti, basta essere costanti."
    ]

    /// Già tradotte e spezzate dopo la virgola. Si traduce PRIMA di andare a capo: la chiave di `.tr`
    /// è l'italiano, con "\n" dentro non si trova più. La vista poi non trova chiave e lascia com'è.
    static var phrases: [String] {
        italian.map { $0.tr.replacingOccurrences(of: ", ", with: ",\n") }
    }

    static func startIndex(now: Date = Date(), calendar: Calendar = .current) -> Int {
        let day = calendar.ordinality(of: .day, in: .era, for: now) ?? 0
        return day % italian.count
    }
}
