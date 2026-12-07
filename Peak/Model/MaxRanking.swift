import Foundation

/// Come si confrontano due prestazioni sullo stesso macchinario.
///
/// Conta quello che hai davvero caricato, non una stima: **prima il peso, poi le
/// ripetizioni**. Quindi 85 × 3 batte 80 × 8 (più carico), e a parità di carico
/// 80 × 8 batte 80 × 5. Il 1RM stimato resta solo una nota a margine e non
/// partecipa mai a questa decisione.
enum MaxRanking {

    /// Tolleranza per evitare che un arrotondamento faccia scattare un falso record.
    static let epsilon = 0.01

    /// `true` se `weight × reps` è una prestazione migliore di `other`.
    /// Senza un termine di paragone vince qualsiasi serie valida.
    static func beats(weight: Double, reps: Int, than other: (weight: Double, reps: Int)?) -> Bool {
        guard weight > 0, reps >= 1 else { return false }
        guard let other else { return true }
        if weight > other.weight + epsilon { return true }
        if weight < other.weight - epsilon { return false }
        return reps > other.reps
    }

    /// Una prestazione: `seconds` e `distance` (metri) assenti = non misurati.
    struct Perf: Equatable {
        var weight: Double
        var reps: Int
        var seconds: Int?
        var distance: Double?

        init(weight: Double, reps: Int, seconds: Int? = nil, distance: Double? = nil) {
            self.weight = weight; self.reps = reps; self.seconds = seconds; self.distance = distance
        }
    }

    /// Una serie vale per i massimali? Peso 0 è valido dove il peso è un'aggiunta o un aiuto (weighted, assisted).
    /// Gemello di `counts` in common/domain.ts.
    static func counts(_ measure: Measure, _ p: Perf) -> Bool {
        switch measure {
        case .weightReps: return p.weight > 0 && p.reps >= 1
        case .weighted, .assisted: return p.weight >= 0 && p.reps > 0
        case .reps: return p.reps > 0
        case .duration, .durationWeight: return (p.seconds ?? 0) > 0
        case .distanceDuration, .weightDistance: return (p.distance ?? 0) > 0
        }
    }

    /// Come `beats(weight:reps:than:)`, secondo il tipo di misura (`beatsFor` in common/domain.ts): `p` deve già valere
    /// per i massimali, senza termine di paragone vince. Per `weightReps` è esattamente la regola di sempre.
    static func beats(_ measure: Measure, _ p: Perf, than other: Perf?) -> Bool {
        guard counts(measure, p) else { return false }
        guard let other else { return true }
        if measure == .weightReps { return beats(weight: p.weight, reps: p.reps, than: (other.weight, other.reps)) }
        let w = p.weight - other.weight
        let heavier = w > epsilon ? 1 : (w < -epsilon ? -1 : 0)
        let seconds = p.seconds ?? 0, otherSeconds = other.seconds ?? 0
        switch measure {
        case .weightReps: return false
        case .weighted: return heavier != 0 ? heavier > 0 : p.reps > other.reps
        case .assisted: return heavier != 0 ? heavier < 0 : p.reps > other.reps
        case .reps: return p.reps > other.reps
        case .duration: return seconds > otherSeconds
        case .durationWeight: return heavier != 0 ? heavier > 0 : seconds > otherSeconds
        case .weightDistance: return heavier != 0 ? heavier > 0 : (p.distance ?? 0) > (other.distance ?? 0)
        case .distanceDuration:
            let d = (p.distance ?? 0) - (other.distance ?? 0)
            if d != 0 { return d > 0 }
            // stessa distanza: meno tempo; chi non ha il tempo perde contro chiunque ce l'abbia
            return seconds > 0 && (otherSeconds == 0 || seconds < otherSeconds)
        }
    }

    /// Parità vera: peso x ripetizioni come sempre; per gli altri tipi nessuna delle due batte l'altra.
    static func same(_ measure: Measure, _ a: Perf, _ b: Perf) -> Bool {
        if measure == .weightReps { return abs(a.weight - b.weight) < epsilon && a.reps == b.reps }
        return counts(measure, a) && counts(measure, b) && !beats(measure, a, than: b) && !beats(measure, b, than: a)
    }

    /// Il massimo vero fra più prestazioni: chi batte il migliore, e a parità vera il più recente (`bestOf` in common/domain.ts).
    static func best<T>(of items: [T], measure: Measure, perf: (T) -> Perf, date: (T) -> Date) -> T? {
        items.reduce(nil) { (best: T?, item) in
            guard let best else { return item }
            if beats(measure, perf(item), than: perf(best)) { return item }
            return same(measure, perf(item), perf(best)) && date(item) > date(best) ? item : best
        }
    }
}
