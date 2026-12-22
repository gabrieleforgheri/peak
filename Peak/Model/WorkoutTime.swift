import Foundation

/// Durata e pausa di un allenamento (HEVY 1.14): gemello di `workoutSeconds`, `startPause`, `endPause` e `editTimes` in common/stats.ts.
/// Fixture condivisa: common/fixtures/duration.json (la legge `scripts/check_records.sh`). `seconds` è l'UNICA funzione di durata:
/// la usano la sessione, il riepilogo, lo storico, le statistiche e il Watch; nessuno fa più «fine meno inizio» per conto suo.
enum WorkoutTime {

    /// Il totale delle pause non supera due giorni (come `MAX_PAUSED`).
    static let maxPaused = 172_800

    /// Durata in secondi: (fine, o adesso) - inizio - pause chiuse - pausa ancora aperta (fino alla fine, o adesso); mai sotto zero.
    /// Una pausa rimasta aperta su un allenamento concluso (lo ha chiuso un client che non la conosce) conta fino alla sua fine.
    static func seconds(date: Date, endedAt: Date?, paused: Int, pausedAt: Date?, now: Date) -> Int {
        let end = endedAt ?? now
        let open = pausedAt.map { max(0, end.timeIntervalSince($0)) } ?? 0
        // come Math.round di JavaScript (la metà va verso l'alto), poi mai sotto zero
        let value = (end.timeIntervalSince(date) - open) - Double(paused)
        return max(0, Int((value + 0.5).rounded(.down)))
    }

    /// Ai secondi interi, come i documenti.
    private static func floorSec(_ date: Date) -> Date { Date(timeIntervalSince1970: (date.timeIntervalSince1970).rounded(.down)) }

    struct Pause: Equatable {
        var paused: Int
        var pausedAt: Date?
    }

    /// Mette in pausa (se già lo è non cambia nulla).
    static func startPause(_ s: Pause, now: Date) -> Pause {
        s.pausedAt != nil ? s : Pause(paused: s.paused, pausedAt: floorSec(now))
    }

    /// Riprende, o chiude la pausa aperta quando si termina: il tempo passato entra nel totale delle pause.
    static func endPause(_ s: Pause, now: Date) -> Pause {
        guard let at = s.pausedAt else { return s }
        let secs = max(0, Int(floorSec(now).timeIntervalSince(at).rounded(.down)))
        return Pause(paused: min(maxPaused, s.paused + secs), pausedAt: nil)
    }

    /// Cambia a mano l'inizio e/o la durata: prima l'inizio, poi la durata. In un allenamento concluso la durata sposta la fine, in uno in
    /// corso sposta l'inizio (la fine è adesso). Le pause restano com'erano. Un inizio dopo la fine sposta anche la fine (stessa durata),
    /// e la fine non va mai nel futuro.
    static func editTimes(date: Date, endedAt: Date?, paused: Int, pausedAt: Date?, newDate: Date?, newSeconds: Int?, now: Date) -> (date: Date, endedAt: Date?) {
        var start = newDate ?? date
        let ended = endedAt != nil
        let extra = Double(paused) + (!ended ? pausedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0 : 0)
        if let secs = newSeconds {
            if ended { return (start, max(start, min(now, start.addingTimeInterval(Double(secs) + Double(paused))))) }
            start = now.addingTimeInterval(-(Double(secs) + extra))
        }
        if let end = endedAt, start >= end { return (start, max(start, min(now, start.addingTimeInterval(end.timeIntervalSince(date))))) }
        return (start, endedAt)
    }
}
