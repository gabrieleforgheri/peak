import Foundation

/// Uno o due arti. Gemello di «uno o due arti» in common/domain.ts: stesse regole, stesso catalogo (fixture common/fixtures/limbs.json,
/// provata da scripts/check_records.sh: per questo qui niente modelli, le estensioni sono in LimbsModel.swift).
/// Il peso scritto è sempre quello sull'attrezzo (un manubrio, il perno della pila, il bilanciere intero).
/// Il macchinario dice come si fa: sempre insieme, sempre un arto alla volta, oppure tutti e due con il selettore
/// sulla serie. Solo nel terzo caso il flag `singleArm` della serie conta: apre la linea di massimali a parte.
enum Limbs: String, CaseIterable {
    case both, one, either

    /// Macchinari a leva o a pila che si fanno spesso in tutti e due i modi: lo stesso macchinario, a due o a uno.
    private static let eitherIDs: Set<String> = [
        "leg-extension", "seated-leg-curl", "lying-leg-curl", "standing-leg-curl",
        "leg-press-45", "leg-press-horizontal", "leg-press-vertical", "leg-press-plate-loaded",
        "leg-press-calf-raise", "standing-calf-machine", "seated-calf-machine", "hip-thrust-machine", "glute-machine", "hack-squat",
        "preacher-curl-machine", "curl-machine"
    ]
    /// Sempre un arto, anche se il nome non lo dice (manubri e cavi: il peso è già quello di un manico, nessun selettore).
    private static let oneIDs: Set<String> = ["dumbbell-row", "triceps-kickback-dumbbell", "cable-kickback", "glute-kickback-cable", "leg-curl-cable"]
    private static let oneName = try! NSRegularExpression(pattern: "single|one[- ]?(arm|leg)|unilateral|singol|un braccio|una gamba", options: .caseInsensitive)
    private static let handleGlyphs: Set<String> = [
        "dumbbell", "dumbbellBench", "inclineDumbbell", "cableStation", "cableCross", "cableRope", "cablePushdown", "kettlebell"
    ]
    private static let handleName = try! NSRegularExpression(pattern: "manubr|cav[io]\\b|dumbbell|cable|kettlebell", options: .caseInsensitive)

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// Come si fa di base: dal catalogo, per i personalizzati dal nome. Core sempre insieme.
    static func defaultLimbs(catalog: String, name: String, muscleGroup: String) -> Limbs {
        if muscleGroup == "core" { return .both }
        if !catalog.isEmpty {
            if catalog.contains("single") || catalog == "concentration-curl" || catalog == "meadows-row" || oneIDs.contains(catalog) { return .one }
            return eitherIDs.contains(catalog) ? .either : .both
        }
        return matches(oneName, name) ? .one : .both
    }

    /// La scelta salvata, altrimenti il vecchio segno «un braccio» (`isUnilateral`), altrimenti quella di base.
    static func limbsOf(saved: String?, isUnilateral: Bool, catalog: String, name: String, muscleGroup: String) -> Limbs {
        if let saved, let limbs = Limbs(rawValue: saved) { return limbs }
        return isUnilateral ? .one : defaultLimbs(catalog: catalog, name: name, muscleGroup: muscleGroup)
    }

    /// La serie va sulla linea «a un braccio/una gamba»: solo se il macchinario si fa in tutti e due i modi.
    static func lineArm(_ limbs: Limbs, _ singleArm: Bool) -> Bool { limbs == .either && singleArm }

    /// Manubri, cavi, kettlebell: il peso è già quello di un manico, passando a un arto non si dimezza (la pila unica sì).
    static func twoHandles(catalog: String, name: String, glyph: String) -> Bool {
        if catalog.contains("dumbbell") || catalog.contains("cable") || catalog.contains("kettlebell") || handleGlyphs.contains(glyph) { return true }
        return catalog.isEmpty && matches(handleName, name)
    }
}
