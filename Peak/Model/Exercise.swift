import Foundation
import SwiftData

/// Un macchinario o esercizio di cui si tiene traccia il massimale.
@Model
final class Exercise {
    var uuid: UUID = UUID()
    var name: String = ""
    /// Salvato come stringa per restare compatibile con eventuali nuovi gruppi.
    var muscleGroupRaw: String = MuscleGroup.petto.rawValue
    var notes: String = ""
    /// Incremento minimo del carico su questo macchinario (kg).
    var incrementStep: Double = 2.5
    var sortIndex: Int = 0
    var isArchived: Bool = false
    /// Pittogramma scelto a mano. Vuoto = dedotto dal nome, così gli esercizi
    /// già esistenti e quelli creati da te ne hanno subito uno sensato.
    var glyphRaw: String = ""
    /// Foto del macchinario, già ridotta da `ImageStore`. Fuori dal database
    /// vero e proprio, altrimenti ogni query se la porterebbe dietro.
    @Attribute(.externalStorage) var photo: Data?
    /// Inquadratura della foto nel riquadro quadrato: −1…1 sull'asse che sborda,
    /// 0 al centro. Vedi `PhotoFraming`.
    var photoOffset: Double = 0
    /// `true` se si lavora un braccio o una gamba alla volta.
    var isUnilateral: Bool = false
    /// Recupero dopo ogni serie, in secondi. 0 = quello delle impostazioni.
    var restSeconds: Int = 0
    var createdAt: Date = Date()
    /// Id della voce del catalogo (`Catalog`); vuoto = esercizio personalizzato, fuori dalle classifiche.
    var catalogID: String = ""
    /// Nascosto agli amici.
    var isHidden: Bool = false
    /// I muscoli di un macchinario personalizzato (id di `MuscleId`, separati da virgola). Vuoto = quelli del catalogo.
    var musclesRaw: String = ""
    /// Vista forzata della figura: "" = automatica, "front" o "back".
    var viewRaw: String = ""
    /// Creato a mano di proposito: non è «fuori catalogo da sistemare». Segue l'account.
    var isCustom: Bool = false
    /// Peso della sbarra in kg (0 se nessuna sbarra).
    var barWeight: Double = 0
    /// Modalità di visualizzazione del carico: "absolute" (totale con sbarra) o "relative" (solo dischi).
    var weightDisplayRaw: String = "absolute"
    /// Macchinario a dischi senza sbarra: il calcolatore dischi compare anche con barWeight 0.
    var plateLoaded: Bool = false
    /// Il peso si inserisce per un lato (totale = 2 x + sbarra); le serie restano salvate come totale.
    var perSide: Bool = false
    /// Come si fa: "both", "one" o "either" (vedi `Limbs`). nil = di base (catalogo o nome): non si scrive nulla finché non lo scegli.
    var limbsRaw: String?
    /// Come si misura una serie (vedi `Measure`). nil = peso x ripetizioni, il valore di base: non si scrive nulla.
    var measureRaw: String?
    /// Timer spento per questo esercizio (HEVY 1.9). nil = acceso, il valore di base: non si scrive nulla. `restSeconds` 0 continua a voler dire «quello generale».
    var restOff: Bool?
    /// Unità solo per questo esercizio (HEVY 1.17): "kg" o "lb". nil = quella generale, il valore di base: non si scrive nulla. I pesi restano in kg.
    var unitRaw: String?
    /// L'attrezzo di un esercizio personalizzato (formato 3, vedi `Equipment`). nil = non detto. Si sceglie nell'editor (6.7).
    var equipmentRaw: String?

    @Relationship(deleteRule: .cascade, inverse: \MaxRecord.exercise)
    var records: [MaxRecord]? = []

    /// Le serie restano nello storico degli allenamenti anche se l'esercizio viene eliminato.
    @Relationship(deleteRule: .nullify, inverse: \WorkoutSet.exercise)
    var sets: [WorkoutSet]? = []

    init(
        name: String,
        muscleGroup: MuscleGroup,
        incrementStep: Double = 2.5,
        notes: String = "",
        sortIndex: Int = 0
    ) {
        self.uuid = UUID()
        self.name = name
        self.muscleGroupRaw = muscleGroup.rawValue
        self.incrementStep = incrementStep
        self.notes = notes
        self.sortIndex = sortIndex
        self.createdAt = Date()
    }

    var measure: Measure {
        get { Measure(raw: measureRaw) }
        set { measureRaw = newValue.stored }
    }

    /// L'unità con cui si mostrano i pesi di questo esercizio: la sua, altrimenti `general` (quella delle impostazioni).
    func unit(_ general: WeightUnit) -> WeightUnit { unitRaw.flatMap(WeightUnit.init(rawValue:)) ?? general }

    var muscleGroup: MuscleGroup {
        get { MuscleGroup(rawValue: muscleGroupRaw) ?? .petto }
        set { muscleGroupRaw = newValue.rawValue }
    }

    /// Il nome da mostrare: se è collegato al catalogo e il nome salvato è ancora quello italiano o inglese della voce, quello
    /// nella lingua dell'app; se l'hai rinominato resta il tuo. Per la logica (abbinamenti, salvataggio, sync) vale `name`.
    var displayName: String {
        guard !catalogID.isEmpty, let entry = Catalog.entry(id: catalogID) else { return name }
        let n = Catalog.norm(name)
        return n == Catalog.norm(entry.it) || n == Catalog.norm(entry.en) || n == entry.es.map(Catalog.norm) ? entry.name : name
    }

    /// Ricerca per più parole in qualsiasi ordine, senza accenti: nome salvato, nome mostrato e, se collegato,
    /// nome italiano, inglese e sinonimi del catalogo.
    func matches(search: String) -> Bool {
        let words = Catalog.norm(search).split(separator: " ")
        guard !words.isEmpty else { return true }
        var hay = [Catalog.norm(name), Catalog.norm(displayName)]
        if let entry = Catalog.entry(id: catalogID) { hay += Catalog.names(of: entry) }
        return words.allSatisfy { w in hay.contains { $0.contains(w) } }
    }

    /// L'icona da mostrare: quella dell'attrezzo del catalogo; per un macchinario personalizzato
    /// quella scelta a mano, altrimenti nessuna. Come `glyphOf` in common/glyph.ts.
    var glyph: MachineGlyph? {
        Catalog.entry(id: catalogID)?.machineGlyph ?? MachineGlyph(rawValue: glyphRaw)
    }

    /// I muscoli di questo macchinario: di quello del catalogo se è collegato, altrimenti quelli che hai toccato.
    var muscleIDs: [MuscleId] { musclesRaw.split(separator: ",").compactMap { MuscleId(rawValue: String($0)) } }

    var figureMuscles: [MuscleId] { Catalog.entry(id: catalogID)?.muscleIDs ?? muscleIDs }

    /// L'attrezzo: quello della voce del catalogo, o quello scelto per un esercizio personalizzato. Come `equipment` nel modello del web.
    var equipment: String? { catalogID.isEmpty ? equipmentRaw : Catalog.entry(id: catalogID)?.equipment }

    /// La vista forzata della figura, "" = automatica.
    var figureView: String { Catalog.entry(id: catalogID)?.view ?? viewRaw }

    /// Braccia o gambe, dedotto dal gruppo muscolare: serve al Watch per sapere
    /// se il polso si muove con l'esercizio.
    var worksLegs: Bool { muscleGroup == .gambe }

    /// `true` se il pittogramma è stato scelto a mano.
    var hasCustomGlyph: Bool { MachineGlyph(rawValue: glyphRaw) != nil }

    var weightDisplay: String {
        get { weightDisplayRaw.isEmpty ? "absolute" : weightDisplayRaw }
        set { weightDisplayRaw = newValue }
    }

    var recordList: [MaxRecord] { records ?? [] }
    var setList: [WorkoutSet] { sets ?? [] }

    /// I massimali a due braccia: la linea che mostra «il» massimale in tutta l'app.
    /// Quelli a un braccio (`singleArm`, solo se il macchinario si fa in tutti e due i modi: `Limbs.lineArm`)
    /// sono una linea a parte (`singleArmRecords`).
    var twoArmRecords: [MaxRecord] { let l = limbs; return recordList.filter { !Limbs.lineArm(l, $0.singleArm) } }
    var singleArmRecords: [MaxRecord] { let l = limbs; return recordList.filter { Limbs.lineArm(l, $0.singleArm) } }

    /// Storico dei massimali a due braccia dal più recente al più vecchio.
    var recordsByDateDesc: [MaxRecord] {
        twoArmRecords.sorted { $0.date > $1.date }
    }

    /// Storico dei massimali a un braccio dal più recente al più vecchio.
    var singleArmRecordsByDateDesc: [MaxRecord] {
        singleArmRecords.sorted { $0.date > $1.date }
    }

    /// Il massimo vero fatto sul macchinario (vedi `MaxRanking`), a due braccia:
    /// più carico, poi più ripetizioni, a parità il più recente.
    var bestRecord: MaxRecord? { Self.best(of: twoArmRecords, measure: measure) }

    /// Lo stesso, per la linea a un braccio.
    var singleArmBestRecord: MaxRecord? { Self.best(of: singleArmRecords, measure: measure) }

    /// Il migliore di una lista di massimali, secondo il tipo di misura (di base peso x ripetizioni: le regole di sempre).
    static func best(of records: [MaxRecord], measure: Measure = .weightReps) -> MaxRecord? {
        MaxRanking.best(of: records, measure: measure, perf: \.perf, date: \.date)
    }

    /// Massimale attuale in kg: il carico vero sollevato, non una stima.
    var currentMax: Double? { bestRecord?.weight }

    /// Rampa di riscaldamento suggerita, calcolata sul carico vero e arrotondata
    /// al passo di questo macchinario. Vuota finché non c'è un massimale.
    var warmupPlan: [Warmup.Step] {
        Warmup.plan(base: currentMax, step: incrementStep)
    }

    /// La rampa sulla griglia dell'unità scelta: in lb si calcola in lb (passo di 5 lb, non 2,5 kg) e si riporta in kg.
    /// `oneLimb`: sul massimale a un arto (la serie che stai per fare è a una gamba o un braccio).
    func warmupPlan(unit: WeightUnit, oneLimb: Bool = false) -> [Warmup.Step] {
        let base = (oneLimb ? singleArmBestRecord : bestRecord)?.weight
        guard unit == .lb, let base else { return Warmup.plan(base: base, step: incrementStep) }
        let rounded = (unit.fromKilograms(base) * 100).rounded() / 100
        return Warmup.plan(base: rounded, step: unit.displayStep(forKilograms: incrementStep)).map {
            Warmup.Step(percent: $0.percent, reps: $0.reps, weight: unit.toKilograms($0.weight))
        }
    }

    /// Prossimo carico consigliato secondo la doppia progressione, calcolato
    /// sull'ultima sessione **conclusa** in cui hai fatto serie allenanti qui.
    func progression(range: ClosedRange<Int>, unit: WeightUnit = .kg) -> Progression.Suggestion? {
        guard measure.hasOneRm else { return nil }
        let working = setList.filter { !$0.isWarmup && $0.workout?.endedAt != nil }
        guard let last = working.compactMap(\.workout).max(by: { $0.date < $1.date }) else { return nil }
        // una sessione con serie a due e a un arto: si ragiona sulla linea dell'ultima serie fatta (i pesi non si mescolano)
        let day = working.filter { $0.workout?.persistentModelID == last.persistentModelID }
        let oneLimb = day.max { $0.createdAt < $1.createdAt }?.isOneLimbLine ?? false
        let session = day.filter { $0.isOneLimbLine == oneLimb }
        let converted = session.map { (weight: (unit.fromKilograms($0.weight) * 100).rounded() / 100, reps: $0.reps) }
        guard let next = Progression.next(lastSession: converted, step: unit.displayStep(forKilograms: incrementStep), range: range) else {
            return nil
        }
        return Progression.Suggestion(weight: unit.toKilograms(next.weight), reps: next.reps, up: next.up)
    }

    /// Miglior carico registrato prima di una certa data, per i badge di variazione.
    func bestWeight(before date: Date) -> Double? {
        twoArmRecords.filter { $0.date < date }.map(\.weight).max()
    }
}

extension Exercise {
    /// Un macchinario nuovo dal catalogo, già inserito nel contesto: nome, gruppo, passo, note, arti, bilanciere e dischi come di base.
    /// Non salva: lo fa chi chiama.
    @MainActor
    static func fromCatalog(_ entry: CatalogEntry, sortIndex: Int, unit: WeightUnit, in context: ModelContext) -> Exercise {
        let ex = Exercise(name: entry.name, muscleGroup: entry.muscleGroup, incrementStep: entry.step, notes: entry.notes.tr, sortIndex: sortIndex)
        context.insert(ex)
        ex.catalogID = entry.id
        // il tipo di misura di partenza della voce (plank a tempo, corsa a distanza…): solo per l'esercizio nuovo
        if let measure = entry.measure { ex.measureRaw = measure }
        ex.setLimbs(ex.limbs) // come si fa di base, dal catalogo
        ex.barWeight = Plates.defaultBar(for: entry.machineGlyph, name: entry.name, unit: unit)
        ex.plateLoaded = Plates.guessPlateLoaded(glyph: entry.machineGlyph, name: entry.name)
        return ex
    }

    /// Una copia personalizzata senza storico (HEVY 6.7): stesse impostazioni, scollegata dal catalogo ma con i suoi muscoli,
    /// pittogramma e attrezzo; né serie né massimali. Come `duplicateExercise` in web/src/lib/actions.ts. Non salva.
    @MainActor
    func duplicate(sortIndex: Int, in context: ModelContext) -> Exercise {
        let entry = Catalog.entry(id: catalogID)
        let copy = Exercise(name: String(String(format: "%@ (copia)".tr, displayName).prefix(80)), muscleGroup: muscleGroup,
                            incrementStep: incrementStep, notes: notes, sortIndex: sortIndex)
        context.insert(copy)
        copy.glyphRaw = glyphRaw.isEmpty ? (entry?.glyph ?? "") : glyphRaw
        copy.photo = photo
        copy.photoOffset = photoOffset
        copy.restSeconds = restSeconds
        copy.isHidden = isHidden
        copy.isCustom = true
        copy.musclesRaw = entry.map { $0.muscles.joined(separator: ",") } ?? musclesRaw
        copy.viewRaw = entry?.view ?? viewRaw
        copy.barWeight = barWeight
        copy.weightDisplayRaw = weightDisplayRaw
        copy.plateLoaded = plateLoaded
        copy.perSide = perSide
        copy.measureRaw = measureRaw
        copy.restOff = restOff
        copy.unitRaw = unitRaw
        copy.equipmentRaw = equipment
        copy.setLimbs(limbs)
        return copy
    }
}
