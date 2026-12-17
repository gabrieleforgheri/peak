import Foundation

/// `Limbs` sui modelli: la regola pura è in Limbs.swift.
extension Exercise {
    /// Come si fa questo macchinario (vedi `Limbs`).
    var limbs: Limbs {
        Limbs.limbsOf(saved: limbsRaw, isUnilateral: isUnilateral, catalog: catalogID, name: name, muscleGroup: muscleGroupRaw)
    }

    /// Il peso non si dimezza passando a un arto (manubri, cavi).
    var twoHandles: Bool { Limbs.twoHandles(catalog: catalogID, name: name, glyph: glyph?.rawValue ?? "") }

    /// Salva la scelta; `isUnilateral` la segue (è il segno che leggono i client vecchi).
    func setLimbs(_ value: Limbs) {
        if limbsRaw != value.rawValue { limbsRaw = value.rawValue }
        let one = value == .one
        if isUnilateral != one { isUnilateral = one }
    }

    /// La serie o il massimale con questo flag stanno sulla linea a un arto di questo macchinario?
    func isOneLimbLine(_ singleArm: Bool) -> Bool { Limbs.lineArm(limbs, singleArm) }
}

extension WorkoutSet {
    /// Sulla linea a un arto, secondo il macchinario. Senza macchinario (eliminato) mai.
    var isOneLimbLine: Bool { exercise?.isOneLimbLine(singleArm) ?? false }
}

extension MaxRecord {
    var isOneLimbLine: Bool { exercise?.isOneLimbLine(singleArm) ?? false }
}
