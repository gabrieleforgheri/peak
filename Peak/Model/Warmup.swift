import Foundation

/// Serie di riscaldamento suggerite a partire dal carico vero dell'esercizio.
///
/// La rampa è quella classica in palestra: si sale in tre serie scaricando le
/// ripetizioni, così ci si scalda senza arrivare stanchi alla serie vera.
/// I pesi stanno **sulla griglia del macchinario**: si parte dal massimale, che è un
/// peso che hai davvero inserito, e si scende di N passi fino al più vicino a quello
/// calcolato. Così anche un pacco sfalsato (5 → 8,75 → 12,5…) dà pesi inseribili.
enum Warmup {

    struct Step: Identifiable {
        let id = UUID()
        /// Frazione del massimale, es. 0.4 per il 40%.
        let percent: Double
        let reps: Int
        /// Peso in kg, già portato sulla griglia del macchinario.
        let weight: Double

        var percentLabel: String { "\(Int((percent * 100).rounded()))%" }
    }

    /// Un passo come lo scrive l'utente (impostazione `warmupSteps`): percentuale 0...100 del carico di arrivo (0 = la sbarra vuota) e ripetizioni.
    /// Gemello di `WarmupSetting` in common/domain.ts.
    struct Setting: Equatable, Hashable {
        var percent: Int
        var reps: Int
    }

    static let maxSteps = 8

    /// 40% × 10 → 60% × 6 → 80% × 3: i passi di sempre.
    static let defaultSteps: [Setting] = [Setting(percent: 40, reps: 10), Setting(percent: 60, reps: 6), Setting(percent: 80, reps: 3)]

    /// Il peso della griglia `anchor − n·step` più vicino a `weight`, mai sotto zero:
    /// se il più vicino fosse ≤ 0 si prende il più piccolo positivo della griglia.
    static func nearest(_ weight: Double, anchor: Double, step: Double) -> Double {
        guard step > 0 else { return max(0, (weight * 2).rounded() / 2) }
        let n = ((anchor - weight) / step).rounded()
        var candidate = anchor - n * step
        if candidate <= 0.0001 {
            candidate = anchor - ((anchor - 0.0001) / step).rounded(.down) * step
        }
        // Via il rumore della virgola mobile: 47,4999… resta 47,5.
        return (candidate * 100).rounded() / 100
    }

    /// La rampa completa, in percentuale del carico di riferimento (il massimale vero del macchinario) o di arrivo. Vuota se non c'è ancora
    /// niente su cui calcolarla. Con una sbarra (`bar` > 0) non si scende sotto la sbarra e lo 0 % è la sbarra vuota. Gemello di
    /// `warmupPlan` in common/domain.ts (fixture warmup.json). `steps` assente = i passi di sempre.
    static func plan(base: Double?, step: Double, steps: [Setting] = defaultSteps, bar: Double = 0) -> [Step] {
        guard let base, base > 0 else { return [] }
        // Con basi piccole e passi grandi i pesi si ripetono o arrivano al carico vero: quelli non servono come riscaldamento.
        var out: [Step] = []
        for entry in steps {
            var weight = entry.percent > 0 ? nearest(base * Double(entry.percent) / 100, anchor: base, step: step) : bar
            if bar > 0 && weight < bar { weight = bar }
            if weight > 0 && weight < base && !out.contains(where: { $0.weight == weight }) {
                out.append(Step(percent: Double(entry.percent) / 100, reps: entry.reps, weight: weight))
            }
        }
        return out
    }

    /// Il riscaldamento ha senso dove il peso è il carico: peso x ripetizioni e zavorra. Per gli altri tipi di misura non si propone.
    static func has(_ measure: Measure) -> Bool { measure == .weightReps || measure == .weighted }

    /// Come `plan`, ma vuoto per i tipi di misura senza riscaldamento (`warmupPlanFor`).
    static func plan(for measure: Measure, base: Double?, step: Double, steps: [Setting] = defaultSteps, bar: Double = 0) -> [Step] {
        has(measure) ? plan(base: base, step: step, steps: steps, bar: bar) : []
    }
}

/// Il peso quando si passa da due bracci a uno e viceversa (gemello di `snapToGrid` / `switchArm` in common/domain.ts).
/// I pesi sono nell'unità mostrata: in lb il passo è quello nativo (5 lb), non i 2,5 kg convertiti.
enum ArmSwitch {

    /// Il peso prima e dopo il dimezzamento: se non lo si tocca, tornando a due bracci si rimette identico.
    struct Memo {
        var before: Double
        var after: Double
    }

    /// Il peso della griglia `bar + k·step` più vicino a `weight`; a pari distanza il più basso. Mai sotto `bar`
    /// (né sotto un passo se `bar` è 0 e `weight` > 0).
    static func snapToGrid(_ weight: Double, bar: Double, step: Double) -> Double {
        guard weight > 0 else { return weight }
        guard step > 0 else { return (max(weight, bar) * 100).rounded() / 100 }
        let k = (weight - bar) / step
        var n = (k + 1e-6).rounded(.down)
        if k - n > 0.5 + 1e-6 { n += 1 }
        return ((bar + max(n, bar > 0 ? 0 : 1) * step) * 100).rounded() / 100
    }

    /// Il peso dopo un tocco sul selettore «2 | 1»: a uno la metà sulla griglia; di nuovo a due il precedente
    /// se il peso è ancora quello dimezzato, altrimenti il doppio sulla griglia.
    static func weight(toSingle: Bool, from weight: Double, memo: Memo?, bar: Double, step: Double) -> (weight: Double, memo: Memo?) {
        if toSingle {
            let after = snapToGrid(weight / 2, bar: bar, step: step)
            return (after, weight > 0 ? Memo(before: weight, after: after) : nil)
        }
        if let memo, abs(weight - memo.after) < 0.005 { return (memo.before, nil) }
        return (snapToGrid(weight * 2, bar: bar, step: step), nil)
    }
}
