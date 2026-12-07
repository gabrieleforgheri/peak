import Foundation

/// Come si misura una serie di un esercizio. `weightReps` (peso e ripetizioni) è il valore di base e non si scrive mai
/// nei documenti né nel backup: assente = `weightReps`. Gemello di `Measure` in common/domain.ts (`MEASURES`).
enum Measure: String, CaseIterable {
    case weightReps, reps, weighted, assisted, duration, durationWeight, distanceDuration, weightDistance

    /// Dal valore salvato: assente o sconosciuto (un client più nuovo) = di base, come `limbs`.
    init(raw: String?) { self = raw.flatMap(Measure.init(rawValue:)) ?? .weightReps }

    /// Ciò che si scrive nei documenti: nil per il valore di base.
    var stored: String? { self == .weightReps ? nil : rawValue }

    /// Solo peso x ripetizioni e zavorra x ripetizioni hanno un 1RM stimato: per gli altri tipi non si calcola mai.
    var hasOneRm: Bool { self == .weightReps || self == .weighted }
}

/// Il tipo di una serie. `normal` (assente) è il valore di base; il riscaldamento resta `isWarmup`.
enum SetType: String {
    case normal, failure, drop

    init(raw: String) { self = SetType(rawValue: raw) ?? .normal }

    /// Ciò che si scrive nei documenti: vuoto per il valore di base.
    var stored: String { self == .normal ? "" : rawValue }
}
