import Foundation

/// Misure e foto dei progressi: funzioni pure (HEVY 5.1-5.3). Gemello di `common/measurements.ts`, provato sugli stessi vettori
/// (`common/fixtures/measurements.json`). Le settimane partono da lunedì, nel fuso del calendario passato.
enum Measurements {

    enum LengthUnit: String, Codable, CaseIterable { case cm, `in` }
    private static let cmPerIn = 2.54
    private static func half(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    /// Una lunghezza in cm nell'unità mostrata, a un decimale (quello che si legge).
    static func lengthShown(_ cm: Double, _ unit: LengthUnit) -> Double { half((unit == .in ? cm / cmPerIn : cm) * 10) / 10 }
    /// Quello che si digita nell'unità scelta, in cm per i dati (due decimali: tornando a «in» si rilegge lo stesso valore).
    static func lengthToCm(_ value: Double, _ unit: LengthUnit) -> Double { half((unit == .in ? value * cmPerIn : value) * 100) / 100 }

    /// I campi con un valore, in ordine fisso: massa grassa, massa magra, poi le lunghezze. Stessi nomi dei documenti.
    static let lengthFields = ["neck", "shoulders", "chest", "waist", "abdomen", "hips", "bicepsL", "bicepsR", "forearmL", "forearmR", "thighL", "thighR", "calfL", "calfR"]
    static let valueFields = ["bodyFat", "leanMass"] + lengthFields

    // MARK: media settimanale del peso (5.2)

    struct WeighIn { var date: Date; var weight: Double }
    /// `weekStart`: il lunedì, 'AAAA-MM-GG'.
    struct WeekAverage: Codable, Equatable { var weekStart: String; var average: Double; var count: Int }

    private static func round2(_ x: Double) -> Double { half(x * 100) / 100 }

    /// La media delle pesate di ogni settimana (lunedì-domenica), solo le settimane con almeno una pesata, dalla più vecchia; due decimali.
    static func weeklyAverages(_ entries: [WeighIn], calendar: Calendar = .current) -> [WeekAverage] {
        var weeks: [String: (sum: Double, count: Int)] = [:]
        for e in entries {
            let ws = Statistics.startOfWeek(Statistics.dayKey(e.date, calendar: calendar))
            var w = weeks[ws] ?? (0, 0)
            w.sum += e.weight; w.count += 1
            weeks[ws] = w
        }
        return weeks.map { WeekAverage(weekStart: $0.key, average: round2($0.value.sum / Double($0.value.count)), count: $0.value.count) }.sorted { $0.weekStart < $1.weekStart }
    }

    /// La linea della media: per ogni pesata (in ordine di data) la media della sua settimana. Sta sullo stesso asse delle pesate.
    static func weeklyTrend(_ entries: [WeighIn], calendar: Calendar = .current) -> [Double] {
        let avg = Dictionary(uniqueKeysWithValues: weeklyAverages(entries, calendar: calendar).map { ($0.weekStart, $0.average) })
        return entries.sorted { $0.date < $1.date }.map { avg[Statistics.startOfWeek(Statistics.dayKey($0.date, calendar: calendar))] ?? 0 }
    }

    // MARK: voci delle misure

    /// Una voce: la data e i valori che ha (nome del campo -> valore).
    struct Entry { var date: Date; var values: [String: Double] }

    /// Per ogni campo l'ultimo valore inserito (la voce più recente che lo ha): i campi vuoti lo mostrano in grigio.
    static func lastValues(_ entries: [Entry]) -> [String: Double] {
        var out: [String: Double] = [:]
        for e in entries.sorted(by: { $0.date > $1.date }) { for f in valueFields where out[f] == nil { if let v = e.values[f] { out[f] = v } } }
        return out
    }

    /// La serie di un campo, dalla più vecchia: solo le voci che lo hanno.
    static func series(_ entries: [Entry], _ field: String) -> [(date: Date, value: Double)] {
        entries.sorted { $0.date < $1.date }.compactMap { e in e.values[field].map { (e.date, $0) } }
    }

    /// Ha almeno un valore, una foto o una nota (la regola di `parseDoc`, per il pulsante «Salva»).
    static func hasContent(values: [String: Double], photo: String?, note: String?) -> Bool {
        valueFields.contains { values[$0] != nil } || !(photo ?? "").isEmpty || !(note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: foto che restano sul dispositivo (5.3)

    /// La foto da scrivere nel documento che parte per il server: nil se non è sull'account (l'opzione è spenta o il caricamento non è
    /// riuscito), così né la foto né il suo hash lasciano il telefono. La copia locale tiene il suo.
    static func wirePhoto(_ photo: String?, onAccount: (String) -> Bool) -> String? {
        guard let photo, !photo.isEmpty else { return nil }
        return onAccount(photo) ? photo : nil
    }

    /// La foto di una voce arrivata dal server: una voce senza foto non cancella il legame locale se la foto non è sull'account.
    static func photoAfterPull(incoming: String?, local: String?, onAccount: (String) -> Bool) -> String? {
        if let incoming, !incoming.isEmpty { return incoming }
        guard let local, !local.isEmpty, !onAccount(local) else { return incoming }
        return local
    }
}
