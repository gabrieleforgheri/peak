import Foundation

/// Come si scrivono le metriche della pagina dell'esercizio e le serie secondo il tipo di misura (come `web/src/lib/exstats.ts`).
extension ExerciseStats.Metric {

    /// Il nome nella lingua dell'app: le stesse parole del web (`web/src/lib/en.json`).
    var title: String {
        switch self {
        case .maxWeight: return "Peso massimo".tr
        case .oneRm: return "1RM stimato".tr
        case .bestSetVolume: return "Miglior serie".tr
        case .sessionVolume: return "Volume della sessione".tr
        case .totalReps: return "Ripetizioni totali".tr
        case .maxReps: return "Ripetizioni massime".tr
        case .minAssist: return "Aiuto minimo".tr
        case .maxSeconds: return "Durata massima".tr
        case .totalSeconds: return "Tempo totale".tr
        case .maxDistance: return "Distanza massima".tr
        case .totalDistance: return "Distanza totale".tr
        case .bestSpeed: return "Velocità migliore".tr
        }
    }

    /// Il valore come si legge: kg nell'unità scelta, volume, ripetizioni, tempo, distanza, km/h.
    func text(_ value: Double, unit: WeightUnit) -> String {
        switch kind {
        case .weight: return Fmt.weight(value, unit: unit)
        case .volume: return Fmt.volume(value, unit: unit)
        case .reps: return value.formatted(.number.precision(.fractionLength(0)))
        case .seconds: return ExerciseText.seconds(value)
        case .meters: return ExerciseText.meters(value)
        case .kmh: return value.formatted(.number.precision(.fractionLength(0...1))) + " km/h"
        }
    }
}

enum ExerciseText {

    static func seconds(_ s: Double) -> String {
        s < 60 ? "\(Int(s.rounded())) s" : Fmt.duration(seconds: Int(s.rounded()))
    }

    static func meters(_ m: Double) -> String {
        m >= 1000 ? (m / 1000).formatted(.number.precision(.fractionLength(0...2))) + " km" : m.formatted(.number.precision(.fractionLength(0))) + " m"
    }

    /// Una serie in una riga, secondo il tipo di misura dell'esercizio. A peso x ripetizioni è la riga di sempre.
    static func set(_ exercise: Exercise, weight: Double, reps: Int, seconds sec: Int?, distance: Double?, singleArm: Bool, unit: WeightUnit) -> String {
        // il peso sul bilanciere si legge senza la sbarra se il macchinario è impostato così
        if exercise.measure == .weightReps, exercise.weightDisplay == "relative", !exercise.perSide, exercise.barWeight > 0 {
            let line = Fmt.setLine(weight: Swift.max(0, weight - exercise.barWeight), reps: reps, unit: unit, singleArm: singleArm, group: exercise.muscleGroup)
            return "\(line) (\("tot.".tr) \(Fmt.weight(weight, unit: unit)))"
        }
        return set(exercise.measure, group: exercise.muscleGroup, weight: weight, reps: reps, seconds: sec, distance: distance, singleArm: singleArm, unit: unit)
    }

    /// Un massimale in una riga, come una serie.
    static func max(_ exercise: Exercise, _ r: MaxRecord, unit: WeightUnit) -> String {
        set(exercise, weight: r.weight, reps: r.reps, seconds: r.seconds, distance: r.distance, singleArm: r.isOneLimbLine, unit: unit)
    }

    /// Un massimale si scrive a mano solo dove conta il peso: il documento `record` non ha secondi né metri. Come `manualMax` del web.
    static func manualMax(_ exercise: Exercise) -> Bool { [.weightReps, .weighted, .assisted].contains(exercise.measure) }

    /// Una serie senza l'esercizio (quella di un amico): bastano tipo di misura e gruppo.
    static func set(_ measure: Measure, group: MuscleGroup, weight: Double, reps: Int, seconds sec: Int?, distance: Double?, singleArm: Bool, unit: WeightUnit) -> String {
        let line = { (w: Double) in Fmt.setLine(weight: w, reps: reps, unit: unit, singleArm: singleArm, group: group) }
        let time = seconds(Double(sec ?? 0)), dist = meters(distance ?? 0)
        switch measure {
        case .reps: return "\(reps) rip".tr
        case .weighted: return "+" + line(weight)
        case .assisted: return "−" + line(weight)
        case .duration: return time
        case .durationWeight: return "\(Fmt.weight(weight, unit: unit)) · \(time)"
        case .distanceDuration: return (sec ?? 0) > 0 ? "\(dist) · \(time)" : dist
        case .weightDistance: return "\(Fmt.weight(weight, unit: unit)) · \(dist)"
        case .weightReps: return line(weight)
        }
    }
}
