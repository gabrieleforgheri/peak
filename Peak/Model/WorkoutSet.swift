import Foundation
import SwiftData

/// Una singola serie eseguita durante un allenamento.
@Model
final class WorkoutSet {
    var uuid: UUID = UUID()
    var weight: Double = 0
    var reps: Int = 0
    var rpe: Double?
    var isWarmup: Bool = false
    var order: Int = 0
    var createdAt: Date = Date()
    /// `true` se questa serie ha fatto scattare un nuovo massimale.
    var isPersonalRecord: Bool = false
    /// `true` se questa serie non deve contare per i massimali (era un record da allenamento
    /// che hai eliminato dallo storico). La serie resta nell'allenamento e nel volume.
    var excludedFromRecords: Bool = false
    /// Serie fatta con un braccio solo: il peso è quello sul singolo manico, le ripetizioni sono per lato.
    /// Conta solo sui macchinari che si fanno in tutti e due i modi (`Limbs.either`): lì ha una linea di massimali a parte.
    var singleArm: Bool = false
    /// Tipo della serie: "" = normale, "failure" o "drop" (vedi `SetType`). Il riscaldamento resta `isWarmup`.
    var typeRaw: String = ""
    /// Durata in secondi, per gli esercizi misurati a tempo. nil = non misurata.
    var seconds: Int?
    /// Distanza in metri, per gli esercizi misurati a distanza. nil = non misurata.
    var distance: Double?

    var exercise: Exercise?
    var workout: Workout?

    init(
        weight: Double,
        reps: Int,
        rpe: Double? = nil,
        isWarmup: Bool = false,
        singleArm: Bool = false,
        order: Int = 0,
        exercise: Exercise? = nil,
        workout: Workout? = nil
    ) {
        self.uuid = UUID()
        self.weight = weight
        self.reps = reps
        self.rpe = rpe
        self.isWarmup = isWarmup
        self.singleArm = singleArm
        self.order = order
        self.createdAt = Date()
        self.exercise = exercise
        self.workout = workout
    }

    /// Peso × ripetizioni, come l'attrezzo: un arto o due non cambia il conto.
    var volume: Double { weight * Double(reps) }

    var perf: MaxRanking.Perf { MaxRanking.Perf(weight: weight, reps: reps, seconds: seconds, distance: distance) }

    var type: SetType {
        get { SetType(raw: typeRaw) }
        set { typeRaw = newValue.stored }
    }

    /// 0 per gli esercizi che non hanno un 1RM (solo peso x ripetizioni e zavorra ce l'hanno).
    var estimatedOneRepMax: Double {
        (exercise?.measure.hasOneRm ?? true) ? OneRepMax.estimate(weight: weight, reps: reps) : 0
    }
}
