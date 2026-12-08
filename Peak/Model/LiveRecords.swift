import Foundation

/// Record in diretta (HEVY 1.15): alla spunta di una serie, quali tipi di record batte rispetto a tutto quello che c'era prima.
/// Gemello di common/live-records.ts, fixture common/fixtures/live-records.json. Si calcola e non si salva: non tocca i massimali,
/// le medaglie e la serie «Cacciatore di record».
enum LiveRecords {

    enum Kind: String, CaseIterable {
        case weight, oneRm, volume, reps, duration, distance
    }

    /// I tipi di record di un tipo di misura. Con l'aiuto (`assisted`) vale meno peso, non di più.
    static func kinds(of measure: Measure) -> [Kind] {
        switch measure {
        case .weightReps, .weighted: return [.weight, .oneRm, .volume]
        case .assisted: return [.weight, .reps]
        case .reps: return [.reps]
        case .duration: return [.duration]
        case .durationWeight: return [.weight, .duration]
        case .distanceDuration: return [.distance]
        case .weightDistance: return [.weight, .distance]
        }
    }

    private static func value(_ kind: Kind, _ p: MaxRanking.Perf) -> Double {
        switch kind {
        case .weight: return p.weight
        case .oneRm: return OneRepMax.estimate(weight: p.weight, reps: p.reps)
        case .volume: return p.weight * Double(p.reps)
        case .reps: return Double(p.reps)
        case .duration: return Double(p.seconds ?? 0)
        case .distance: return p.distance ?? 0
        }
    }

    /// I tipi di record che `p` batte (strettamente) fra quelli del suo tipo di misura, rispetto a `prior`: le serie e i massimali di
    /// prima, già filtrati da chi chiama (stesso esercizio e stessa linea a un braccio, niente riscaldamento né serie escluse).
    /// Senza nessuna serie valida prima (la prima volta che fai l'esercizio) non c'è nessun record da festeggiare: lista vuota.
    static func records(_ measure: Measure, _ p: MaxRanking.Perf, prior: [MaxRanking.Perf]) -> [Kind] {
        let before = prior.filter { MaxRanking.counts(measure, $0) }
        guard MaxRanking.counts(measure, p), !before.isEmpty else { return [] }
        return kinds(of: measure).filter { kind in
            let v = value(kind, p)
            if kind == .weight && measure == .assisted { return v < before.map(\.weight).min()! - MaxRanking.epsilon }
            return v > before.map { value(kind, $0) }.max()! + MaxRanking.epsilon
        }
    }
}
