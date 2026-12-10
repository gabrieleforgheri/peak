import Foundation

/// Le medaglie: nove traguardi con tre livelli (bronzo, argento, oro). Si ricavano dai numeri che l'app ha già, niente da
/// salvare. Stessa logica di `common/medals.ts` (fixture `common/fixtures/medals.json`, letta da `scripts/check_records`).
enum MedalID: String, CaseIterable, Identifiable {
    case sessions, records, streak, volume, strength, variety, friends, sets, heaviest

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sessions: return "Costanza"
        case .records: return "Cacciatore di record"
        case .streak: return "In serie"
        case .volume: return "Tonnellate"
        case .strength: return "Forza"
        case .variety: return "Esploratore"
        case .friends: return "Squadra"
        case .sets: return "Serie"
        case .heaviest: return "Sessione pesante"
        }
    }

    var symbol: String {
        switch self {
        case .sessions: return "dumbbell.fill"
        case .records: return "trophy.fill"
        case .streak: return "flame.fill"
        case .volume: return "scalemass.fill"
        case .strength: return "bolt.fill"
        case .variety: return "safari.fill"
        case .friends: return "person.2.fill"
        case .sets: return "repeat"
        case .heaviest: return "mountain.2.fill"
        }
    }

    /// Soglie di bronzo, argento, oro.
    var tiers: [Double] {
        switch self {
        case .sessions: return [10, 100, 365]
        case .records: return [10, 100, 500]
        case .streak: return [4, 12, 52]
        case .volume: return [10_000, 100_000, 1_000_000]
        case .strength: return [80, 140, 200]
        case .variety: return [10, 30, 60]
        case .friends: return [3, 10, 25]
        case .sets: return [100, 1_000, 10_000]
        case .heaviest: return [5_000, 10_000, 20_000]
        }
    }
}

extension MedalID {
    /// Cosa misura, in una riga (la stessa del web).
    var info: String {
        switch self {
        case .sessions: return "Ogni allenamento concluso conta."
        case .records: return "Ogni massimale battuto conta."
        case .streak: return "Settimane di seguito con almeno un allenamento."
        case .volume: return "Tutto il peso sollevato, sommato."
        case .strength: return "Il tuo miglior 1RM stimato, su un macchinario."
        case .variety: return "Quanti macchinari diversi hai usato."
        case .friends: return "Quanti amici hai collegato."
        case .sets: return "Le serie di lavoro fatte: il riscaldamento non conta."
        case .heaviest: return "Il peso totale sollevato nel tuo allenamento più pesante."
        }
    }
}

struct MedalInput {
    var sessions = 0
    var records = 0
    var streak = 0
    var volumeKg = 0.0
    var bestOneRm = 0.0
    var machines = 0
    var friends = 0
    var sets = 0
    var heaviestKg = 0.0

    func value(_ id: MedalID) -> Double {
        switch id {
        case .sessions: return Double(sessions)
        case .records: return Double(records)
        case .streak: return Double(streak)
        case .volume: return volumeKg
        case .strength: return bestOneRm
        case .variety: return Double(machines)
        case .friends: return Double(friends)
        case .sets: return Double(sets)
        case .heaviest: return heaviestKg
        }
    }
}

struct Medal: Identifiable {
    let kind: MedalID
    let value: Double
    /// 0 = ancora niente, 1 bronzo, 2 argento, 3 oro.
    let tier: Int
    /// Verso il livello dopo, da 0 a 1 (1 = oro già preso).
    let progress: Double
    let next: Double?

    var id: String { kind.rawValue }

    /// Quanto del livello dopo hai fatto, da 0 a 1 (valore / soglia): è anche quello che si legge accanto, «12 / 25». Oro preso = 1.
    var frac: Double { next.map { min(1, value / $0) } ?? 1 }
}

enum Medals {
    /// Prima le più vicine al livello dopo, poi quelle d'oro; a parità resta l'ordine di sempre.
    static func ordered(_ list: [Medal]) -> [Medal] {
        let open = list.enumerated().filter { $0.element.next != nil }
            .sorted { $0.element.frac != $1.element.frac ? $0.element.frac > $1.element.frac : $0.offset < $1.offset }
        return open.map(\.element) + list.filter { $0.next == nil }
    }

    /// Quando ogni livello già preso è scattato la prima volta: scorre gli istanti `times` (in ordine qualsiasi) e li chiede a `at`
    /// (le medaglie com'erano allora), fermandosi quando ha trovato tutto. Per i livelli non presi (`current`) o non trovati: nil.
    /// Vale il primo istante in cui il livello c'era, anche se poi è stato perso (la serie settimanale può interrompersi).
    /// Come `tierDates` in common/medals.ts.
    static func tierDates(times: [Date], at: (Date) -> [Medal], current: [Medal]) -> [MedalID: [Date?]] {
        var out = Dictionary(uniqueKeysWithValues: current.map { ($0.kind, [Date?](repeating: nil, count: 3)) })
        let cap = Dictionary(uniqueKeysWithValues: current.map { ($0.kind, $0.tier) })
        var left = current.reduce(0) { $0 + $1.tier }
        for time in Set(times).sorted() {
            if left == 0 { break }
            for m in at(time) {
                guard let c = cap[m.kind] else { continue }
                for i in 0..<min(m.tier, c) where out[m.kind]?[i] == nil { out[m.kind]?[i] = time; left -= 1 }
            }
        }
        return out
    }

    static func list(_ input: MedalInput) -> [Medal] {
        MedalID.allCases.map { kind in
            let value = input.value(kind)
            let tiers = kind.tiers
            let tier = tiers.filter { value >= $0 }.count
            let next: Double? = tier < 3 ? tiers[tier] : nil
            let base = tier == 0 ? 0 : tiers[tier - 1]
            let progress = next.map { max(0, min(1, (value - base) / ($0 - base))) } ?? 1
            return Medal(kind: kind, value: value, tier: tier, progress: progress, next: next)
        }
    }

    static func totals(_ list: [Medal]) -> (earned: Int, total: Int) {
        (list.reduce(0) { $0 + $1.tier }, list.count * 3)
    }
}
