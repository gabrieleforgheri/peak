import Foundation

/// «Stai ancora allenandoti?»: un allenamento in corso senza novità da 3 ore chiede conferma (notifica e avviso all'apertura).
/// «Novità» = l'ultima serie, o l'inizio se non ce n'è; dire «sì» sposta la domanda di altre 3 ore.
/// Gemello di common/still-working.ts, fixture common/fixtures/still-working.json.
enum StillWorking {

    static let interval: TimeInterval = 3 * 3600

    /// Quando chiedere: 3 ore dopo l'ultima novità, ma mai prima della fine del rinvio.
    static func at(lastActivity: Date, snoozedUntil: Date? = nil) -> Date {
        max(lastActivity.addingTimeInterval(interval), snoozedUntil ?? .distantPast)
    }

    static func isDue(now: Date, lastActivity: Date, snoozedUntil: Date? = nil) -> Bool {
        now >= at(lastActivity: lastActivity, snoozedUntil: snoozedUntil)
    }
}
