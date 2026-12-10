import Foundation
import Observation
import SwiftUI

/// Unità di misura mostrata a schermo. Sul disco i pesi sono **sempre** in kg.
enum WeightUnit: String, CaseIterable, Identifiable, Codable {
    case kg
    case lb

    var id: String { rawValue }
    var symbol: String { rawValue }
    var title: String { self == .kg ? "Chilogrammi (kg)" : "Libbre (lb)" }

    private static let poundsPerKilogram = 2.204622621848776

    /// Da kg (storage) al valore mostrato.
    func fromKilograms(_ kg: Double) -> Double {
        self == .kg ? kg : kg * Self.poundsPerKilogram
    }

    /// Dal valore inserito dall'utente ai kg da salvare.
    func toKilograms(_ value: Double) -> Double {
        self == .kg ? value : value / Self.poundsPerKilogram
    }

    /// Passo di default degli stepper quando l'esercizio non ne ha uno suo.
    var defaultStep: Double { self == .kg ? 2.5 : 5 }

    private static let poundStepForKilogramStep: [Double: Double] = [1.25: 2.5, 2: 5, 2.5: 5, 5: 10, 10: 20]

    /// Il passo del macchinario (salvato in kg) nel passo nativo dell'unità: in lb 2,5 kg diventa 5 lb,
    /// non 5,51. Stessa tabella del web (`displayStep` in common/domain.ts).
    func displayStep(forKilograms step: Double) -> Double {
        guard self == .lb else { return step }
        return Self.poundStepForKilogramStep[step] ?? max(2.5, (step * Self.poundsPerKilogram / 2.5).rounded() * 2.5)
    }

    /// Passo della pesata corporea.
    var bodyWeightStep: Double { self == .kg ? 0.1 : 0.2 }
}

/// Tinte selezionabili per l'accento dell'app.
enum AccentPalette: String, CaseIterable, Identifiable, Codable {
    case lime
    case ember
    case ice
    case violet
    case coral

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lime: return "Lime"
        case .ember: return "Brace"
        case .ice: return "Ghiaccio"
        case .violet: return "Viola"
        case .coral: return "Corallo"
        }
    }

    var color: Color {
        switch self {
        case .lime: return Color(red: 0.72, green: 0.94, blue: 0.30)
        case .ember: return Color(red: 1.00, green: 0.58, blue: 0.24)
        case .ice: return Color(red: 0.45, green: 0.80, blue: 1.00)
        case .violet: return Color(red: 0.68, green: 0.55, blue: 1.00)
        case .coral: return Color(red: 1.00, green: 0.45, blue: 0.45)
        }
    }
}

/// Preferenze dell'utente, persistite su `UserDefaults`.
@Observable
final class AppSettings {

    /// I valori di base delle impostazioni che seguono l'account: l'unica fonte, per `init` e per la sincronizzazione
    /// (`SyncDocs.settingDefault`), che con loro riconosce una chiave nuova ancora intatta. Stesso elenco di `SETTING_DEFAULTS` in common/docs.ts.
    enum Defaults {
        static let unit = WeightUnit.kg
        static let accent = AccentPalette.lime
        static let restTimerEnabled = true
        static let restSeconds = 120
        static let warmupRestPercent = 50
        static let progressionEnabled = true
        static let repRangeMin = 8
        static let repRangeMax = 12
        static let plateCalculatorEnabled = true
        static let availablePlates: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]
        static let tutorialDone = false
        static let tourSeen = 1
        static let machineTipsSeen = false
        static let weeklyGoal = 0
        static let language = ""
        static let activeProgram = ""
        // fase 1 (HEVY 1.6, 1.4, 1.7)
        static let rpeEnabled = false
        static let previousFrom = "any"
        static let supersetScroll = true
        static let entryMode = "sheet"
        // fase 2, 4 e 5 di HEVY.md
        static let weekStart = Statistics.WeekStart.mon
        static let sex = ""
        static let birthYear = 0
        static let height = 0
        static let heardFrom = ""
        static let welcomeLetterClosed = false
        static let photosOnAccount = false
        static let lengthUnit = Measurements.LengthUnit.cm
        // HEVY 1.10, 1.11, 1.17
        static let warmupSteps = Warmup.defaultSteps
        static let bars: [CustomBar] = []
        static let keepAwake = false
        static let warmupInStats = false
        static let timerVolume = 100
        static let checkVolume = 80
        static let recordVolume = 80
        // HEVY 7.1, 9.2 e 10
        static let defaultVisibility = ""
        static let mutedFriends: [String] = []
        static let coach: Coach.Setting? = nil
        static let excludedExercises: [String] = []
    }

    /// Una sbarra su misura (EZ, corta, trap bar…) per il calcolatore dischi: peso in kg. Come `bars` in common/docs.ts (al massimo 12, nome fino a 30).
    struct CustomBar: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var weight: Double
    }

    static let maxBars = 12

    /// La chiave di `warmupInStats` in UserDefaults: la legge anche `StatisticsStore`, che lavora fuori dal main actor.
    nonisolated static let warmupInStatsKey = "settings.warmupInStats"

    private enum Key {
        static let unit = "settings.unit"
        static let accent = "settings.accent"
        static let lastBackup = "settings.lastBackupDate"
        static let health = "settings.healthSyncEnabled"
        static let restEnabled = "settings.restTimerEnabled"
        static let restSeconds = "settings.restSeconds"
        static let warmupRestPercent = "settings.warmupRestPercent"
        static let progression = "settings.progressionEnabled"
        static let repMin = "settings.repRangeMin"
        static let repMax = "settings.repRangeMax"
        static let plates = "settings.plateCalculatorEnabled"
        static let barWeight = "settings.barWeight"
        static let availablePlates = "settings.availablePlates"
        static let didSeeWelcome = "settings.didSeeWelcome"
        static let didLinkCatalog = "settings.didLinkCatalog"
        static let didFreezeGlyphs = "settings.didFreezeGlyphs"
        static let tutorialDone = "settings.tutorialDone"
        static let tourSeen = "settings.tourSeen"
        static let machineTipsSeen = "settings.machineTipsSeen"
        static let weeklyGoal = "settings.weeklyGoal"
        static let language = "settings.language"
        static let watchEnabled = "settings.watchEnabled"
        static let soundsEnabled = SoundFX.enabledKey
        static let activeProgram = "settings.activeProgram"
        static let rpeEnabled = "settings.rpeEnabled"
        static let previousFrom = "settings.previousFrom"
        static let supersetScroll = "settings.supersetScroll"
        static let weekStart = "settings.weekStart"
        static let sex = "settings.sex"
        static let birthYear = "settings.birthYear"
        static let height = "settings.height"
        static let heardFrom = "settings.heardFrom"
        static let welcomeLetterClosed = "settings.welcomeLetterClosed"
        static let photosOnAccount = "settings.photosOnAccount"
        static let lengthUnit = "settings.lengthUnit"
        static let warmupSteps = "settings.warmupSteps"
        static let bars = "settings.bars"
        static let keepAwake = "settings.keepAwake"
        static let timerVolume = "settings.timerVolume"
        static let checkVolume = "settings.checkVolume"
        static let recordVolume = "settings.recordVolume"
        static let defaultVisibility = "settings.defaultVisibility"
        static let mutedFriends = "settings.mutedFriends"
        static let coach = "settings.coach"
        static let excludedExercises = "settings.excludedExercises"
        static let seenReports = "settings.seenReports"
        static let entryMode = "settings.entryMode"
    }

    private let defaults: UserDefaults

    var unit: WeightUnit {
        didSet {
            defaults.set(unit.rawValue, forKey: Key.unit)
            guard oldValue != unit else { return }
            // Dischi e bilanciere ancora «di serie» passano a quelli di serie della nuova unità (45 lb, dischi americani).
            let old = Plates.defaults(for: oldValue)
            if availablePlates.count == old.count, zip(availablePlates.sorted(), old.sorted()).allSatisfy({ abs($0 - $1) < 0.001 }) {
                availablePlates = Plates.defaults(for: unit)
            }
            if abs(barWeight - Plates.defaultBar(for: oldValue)) < 0.001 { barWeight = Plates.defaultBar(for: unit) }
        }
    }

    var accent: AccentPalette {
        didSet { defaults.set(accent.rawValue, forKey: Key.accent) }
    }

    /// Sincronizzazione con l'app Salute: peso in entrata, allenamenti in uscita.
    var healthSyncEnabled: Bool {
        didSet { defaults.set(healthSyncEnabled, forKey: Key.health) }
    }

    /// Timer di recupero dopo ogni serie.
    var restTimerEnabled: Bool {
        didSet { defaults.set(restTimerEnabled, forKey: Key.restEnabled) }
    }

    /// Recupero predefinito in secondi; ogni macchinario può avere il suo.
    var restSeconds: Int {
        didSet { defaults.set(restSeconds, forKey: Key.restSeconds) }
    }

    /// Recupero dopo una serie di riscaldamento, in percentuale di quello normale (0 = nessun timer).
    var warmupRestPercent: Int {
        didSet { defaults.set(warmupRestPercent, forKey: Key.warmupRestPercent) }
    }

    /// Secondi di recupero dopo una serie di `exercise`; 0 = nessun timer.
    /// Dopo il riscaldamento è la percentuale scelta (almeno 5 s). Stessa regola di `restAfter` in common/domain.ts.
    func restDuration(for exercise: Exercise, warmup: Bool) -> Int {
        if exercise.restOff == true { return 0 }
        let base = exercise.restSeconds > 0 ? exercise.restSeconds : restSeconds
        guard warmup else { return base }
        return warmupRestPercent > 0 ? max(5, Int((Double(base) * Double(warmupRestPercent) / 100).rounded())) : 0
    }

    /// Suggerimento del prossimo carico (doppia progressione).
    var progressionEnabled: Bool {
        didSet { defaults.set(progressionEnabled, forKey: Key.progression) }
    }

    var repRangeMin: Int {
        didSet { defaults.set(repRangeMin, forKey: Key.repMin) }
    }

    var repRangeMax: Int {
        didSet { defaults.set(repRangeMax, forKey: Key.repMax) }
    }

    /// Mai vuoto: se gli estremi si incrociano vale il minimo.
    var repRange: ClosedRange<Int> { repRangeMin...max(repRangeMin, repRangeMax) }

    /// Calcolatore dischi per bilanciere e plate loaded.
    var plateCalculatorEnabled: Bool {
        didSet { defaults.set(plateCalculatorEnabled, forKey: Key.plates) }
    }

    /// Peso del bilanciere scarico, in kg.
    var barWeight: Double {
        didSet { defaults.set(barWeight, forKey: Key.barWeight) }
    }

    /// Dischi che la tua palestra ha davvero, in kg.
    var availablePlates: [Double] {
        didSet { defaults.set(availablePlates, forKey: Key.availablePlates) }
    }

    /// La pagina «Collega a yG» si mostra una volta sola, anche a chi aggiorna dalla 1.x. Resta di questo iPhone.
    var didSeeWelcome: Bool {
        didSet { defaults.set(didSeeWelcome, forKey: Key.didSeeWelcome) }
    }

    /// Gli esercizi già presenti sono stati collegati al catalogo (per nome), una volta sola.
    var didLinkCatalog: Bool {
        didSet { defaults.set(didLinkCatalog, forKey: Key.didLinkCatalog) }
    }

    /// I macchinari personalizzati con l'icona automatica di prima hanno fissato la loro, una volta sola.
    var didFreezeGlyphs: Bool {
        didSet { defaults.set(didFreezeGlyphs, forKey: Key.didFreezeGlyphs) }
    }

    /// Il tutorial l'hai già fatto (su un dispositivo qualsiasi). Segue l'account.
    var tutorialDone: Bool {
        didSet { defaults.set(tutorialDone, forKey: Key.tutorialDone) }
    }

    /// L'ultimo giro del tutorial visto: 1 = quello di prima, 2 = con figure e medaglie. Segue l'account.
    var tourSeen: Int {
        didSet { defaults.set(tourSeen, forKey: Key.tourSeen) }
    }

    /// I suggerimenti del primo macchinario (gruppo, lista, incremento) li hai già visti o saltati. Segue l'account.
    var machineTipsSeen: Bool {
        didSet { defaults.set(machineTipsSeen, forKey: Key.machineTipsSeen) }
    }

    /// Allenamenti a settimana che ti sei dato come obiettivo; 0 = non l'hai ancora scelto. Segue l'account.
    var weeklyGoal: Int {
        didSet { defaults.set(weeklyGoal, forKey: Key.weeklyGoal) }
    }

    /// Usa l'Apple Watch per le serie. Resta di questo iPhone (non segue l'account).
    var watchEnabled: Bool {
        didSet { defaults.set(watchEnabled, forKey: Key.watchEnabled) }
    }

    /// Effetti sonori (serie, record, fine allenamento…). Resta di questo iPhone (non segue l'account); `SoundFX` legge la stessa chiave.
    var soundsEnabled: Bool {
        didSet { defaults.set(soundsEnabled, forKey: Key.soundsEnabled) }
    }

    /// Lingua dell'interfaccia: "" = quella del dispositivo, "it", "en" o "es". Segue l'account.
    var language: String {
        didSet { defaults.set(language, forKey: Key.language); Lang.apply(language) }
    }

    /// uuid della scheda in uso; vuoto = la prima. Segue l'account.
    var activeProgram: String {
        didSet { defaults.set(activeProgram, forKey: Key.activeProgram) }
    }

    /// Nell'allenamento in corso: la colonna RPE e il foglio per sceglierlo. Segue l'account.
    var rpeEnabled: Bool {
        didSet { defaults.set(rpeEnabled, forKey: Key.rpeEnabled) }
    }

    /// Da dove viene «precedente»: "any" = l'ultima volta in assoluto, "template" = l'ultima nella stessa scheda. Segue l'account.
    var previousFrom: String {
        didSet { defaults.set(previousFrom, forKey: Key.previousFrom) }
    }

    /// In un superset la pagina scorre da sola all'esercizio dopo. Segue l'account.
    var supersetScroll: Bool {
        didSet { defaults.set(supersetScroll, forKey: Key.supersetScroll) }
    }

    /// Da che giorno parte la settimana nel Calendario (solo lì: serie di settimane, obiettivo e statistiche restano da lunedì). Segue l'account.
    var weekStart: Statistics.WeekStart {
        didSet { defaults.set(weekStart.rawValue, forKey: Key.weekStart) }
    }

    /// Per il livello di forza: "" = non detto, "m" o "f". Privato: non esce mai verso gli amici. Segue l'account.
    var sex: String {
        didSet { defaults.set(sex, forKey: Key.sex) }
    }

    /// Anno di nascita per il livello di forza; 0 = non detto. Privato come `sex`. Segue l'account.
    var birthYear: Int {
        didSet { defaults.set(birthYear, forKey: Key.birthYear) }
    }

    /// Altezza in cm interi (`ProfileFacts.heightRange`); 0 = non detta. Privata come `sex`. Segue l'account.
    var height: Int {
        didSet { defaults.set(height, forKey: Key.height) }
    }

    /// La risposta a «Come ci hai conosciuto?» (un id di `ProfileFacts.heardFrom`); "" = non risposto. Segue l'account.
    var heardFrom: String {
        didSet { defaults.set(heardFrom, forKey: Key.heardFrom) }
    }

    /// La lettera di benvenuto in Amici è stata chiusa. Segue l'account.
    var welcomeLetterClosed: Bool {
        didSet { defaults.set(welcomeLetterClosed, forKey: Key.welcomeLetterClosed) }
    }

    /// Le foto dei progressi vanno anche sull'account (di base restano su questo iPhone). Segue l'account.
    var photosOnAccount: Bool {
        didSet { defaults.set(photosOnAccount, forKey: Key.photosOnAccount) }
    }

    /// Unità delle lunghezze mostrate (nei dati restano cm). Segue l'account.
    var lengthUnit: Measurements.LengthUnit {
        didSet { defaults.set(lengthUnit.rawValue, forKey: Key.lengthUnit) }
    }

    /// I passi del riscaldamento inserito in un colpo (HEVY 1.10), al massimo 8. Segue l'account.
    var warmupSteps: [Warmup.Setting] {
        didSet { defaults.set(warmupSteps.map { ["percent": $0.percent, "reps": $0.reps] }, forKey: Key.warmupSteps) }
    }

    /// Le sbarre su misura per il calcolatore dischi (HEVY 1.11), al massimo 12. Segue l'account.
    var bars: [CustomBar] {
        didSet { defaults.set(try? JSONEncoder().encode(bars), forKey: Key.bars) }
    }

    /// Lo schermo resta acceso mentre la sessione è a schermo (HEVY 1.17). Segue l'account.
    var keepAwake: Bool {
        didSet { defaults.set(keepAwake, forKey: Key.keepAwake) }
    }

    /// Il riscaldamento conta nel volume e nelle serie dei grafici, mai nei record (HEVY 1.17). Segue l'account.
    var warmupInStats: Bool {
        didSet {
            defaults.set(warmupInStats, forKey: Self.warmupInStatsKey)
            if oldValue != warmupInStats { Task { @MainActor in StatisticsStore.shared.refresh() } }
        }
    }

    /// Volumi 0...100 del bip del recupero, del suono di spunta e di quello del record (`SoundGain`). Seguono l'account.
    var timerVolume: Int {
        didSet { defaults.set(timerVolume, forKey: Key.timerVolume) }
    }
    var checkVolume: Int {
        didSet { defaults.set(checkVolume, forKey: Key.checkVolume) }
    }
    var recordVolume: Int {
        didSet { defaults.set(recordVolume, forKey: Key.recordVolume) }
    }

    /// Chi vede gli allenamenti nuovi: "" = non l'hai ancora deciso (si chiede una volta; fino ad allora come "me"), "me" o "friends". Segue l'account.
    var defaultVisibility: String {
        didSet { defaults.set(defaultVisibility, forKey: Key.defaultVisibility) }
    }

    /// Gli username degli amici di cui non vuoi notifiche di mi piace o commenti. Segue l'account.
    var mutedFriends: [String] {
        didSet { defaults.set(mutedFriends, forKey: Key.mutedFriends) }
    }

    /// L'allenatore automatico (HEVY fase 10); nil = mai usato. Segue l'account.
    var coach: Coach.Setting? {
        didSet { defaults.set(coach.flatMap { try? JSONEncoder().encode($0) }, forKey: Key.coach) }
    }

    /// «Non proporre più»: id del catalogo che l'allenatore non suggerisce (al massimo 300). Segue l'account.
    var excludedExercises: [String] {
        didSet { defaults.set(excludedExercises, forKey: Key.excludedExercises) }
    }

    /// Come si scrivono le serie nell'allenamento: «sheet» (foglio con peso e ripetizioni) o «table» (tabella da spuntare).
    /// Resta di questo iPhone: non è nel formato di sync.
    var entryMode: String {
        didSet { defaults.set(entryMode, forKey: Key.entryMode) }
    }

    /// Gli avvisi di report del mese e dell'anno già visti (`Reports.noticeKey`). Resta di questo iPhone.
    var seenReports: [String] {
        didSet { defaults.set(seenReports, forKey: Key.seenReports) }
    }

    /// Segna un avviso come visto; se ne tengono gli ultimi 12, come `celebrated.markReport` del web.
    func markReport(_ key: String) {
        if !seenReports.contains(key) { seenReports = Array((seenReports + [key]).suffix(12)) }
    }

    /// L'unità con cui si mostrano i pesi di un esercizio: la sua, altrimenti quella generale.
    func unit(for exercise: Exercise?) -> WeightUnit { exercise?.unit(unit) ?? unit }

    var lastBackupDate: Date? {
        didSet { defaults.set(lastBackupDate, forKey: Key.lastBackup) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.unit = WeightUnit(rawValue: defaults.string(forKey: Key.unit) ?? "") ?? Defaults.unit
        self.accent = AccentPalette(rawValue: defaults.string(forKey: Key.accent) ?? "") ?? Defaults.accent
        self.healthSyncEnabled = defaults.bool(forKey: Key.health)
        self.lastBackupDate = defaults.object(forKey: Key.lastBackup) as? Date
        self.restTimerEnabled = defaults.object(forKey: Key.restEnabled) as? Bool ?? Defaults.restTimerEnabled
        self.restSeconds = defaults.object(forKey: Key.restSeconds) as? Int ?? Defaults.restSeconds
        self.warmupRestPercent = defaults.object(forKey: Key.warmupRestPercent) as? Int ?? Defaults.warmupRestPercent
        self.progressionEnabled = defaults.object(forKey: Key.progression) as? Bool ?? Defaults.progressionEnabled
        self.repRangeMin = defaults.object(forKey: Key.repMin) as? Int ?? Defaults.repRangeMin
        self.repRangeMax = defaults.object(forKey: Key.repMax) as? Int ?? Defaults.repRangeMax
        self.plateCalculatorEnabled = defaults.object(forKey: Key.plates) as? Bool ?? Defaults.plateCalculatorEnabled
        self.barWeight = defaults.object(forKey: Key.barWeight) as? Double ?? 20
        self.availablePlates = defaults.array(forKey: Key.availablePlates) as? [Double]
            ?? Defaults.availablePlates
        self.didSeeWelcome = defaults.bool(forKey: Key.didSeeWelcome)
        self.didLinkCatalog = defaults.bool(forKey: Key.didLinkCatalog)
        self.didFreezeGlyphs = defaults.bool(forKey: Key.didFreezeGlyphs)
        self.tutorialDone = defaults.bool(forKey: Key.tutorialDone)
        self.tourSeen = defaults.object(forKey: Key.tourSeen) == nil ? Defaults.tourSeen : defaults.integer(forKey: Key.tourSeen)
        self.machineTipsSeen = defaults.bool(forKey: Key.machineTipsSeen)
        self.weeklyGoal = defaults.integer(forKey: Key.weeklyGoal)
        _ = Lang.launched // prima di leggerla: allinea la lingua scelta da Impostazioni di iOS
        self.language = defaults.string(forKey: Key.language) ?? Defaults.language
        self.activeProgram = defaults.string(forKey: Key.activeProgram) ?? Defaults.activeProgram
        self.rpeEnabled = defaults.object(forKey: Key.rpeEnabled) as? Bool ?? Defaults.rpeEnabled
        self.previousFrom = defaults.string(forKey: Key.previousFrom) ?? Defaults.previousFrom
        self.supersetScroll = defaults.object(forKey: Key.supersetScroll) as? Bool ?? Defaults.supersetScroll
        self.weekStart = Statistics.WeekStart(rawValue: defaults.string(forKey: Key.weekStart) ?? "") ?? Defaults.weekStart
        self.sex = ["m", "f"].contains(defaults.string(forKey: Key.sex) ?? "") ? defaults.string(forKey: Key.sex)! : Defaults.sex
        self.birthYear = defaults.object(forKey: Key.birthYear) as? Int ?? Defaults.birthYear
        self.height = defaults.object(forKey: Key.height) as? Int ?? Defaults.height
        self.heardFrom = defaults.string(forKey: Key.heardFrom) ?? Defaults.heardFrom
        self.welcomeLetterClosed = defaults.object(forKey: Key.welcomeLetterClosed) as? Bool ?? Defaults.welcomeLetterClosed
        self.photosOnAccount = defaults.object(forKey: Key.photosOnAccount) as? Bool ?? Defaults.photosOnAccount
        self.lengthUnit = Measurements.LengthUnit(rawValue: defaults.string(forKey: Key.lengthUnit) ?? "") ?? Defaults.lengthUnit
        self.warmupSteps = (defaults.array(forKey: Key.warmupSteps) as? [[String: Int]])
            .map { $0.compactMap { d in d["percent"].flatMap { p in d["reps"].map { Warmup.Setting(percent: p, reps: $0) } } } } ?? Defaults.warmupSteps
        self.bars = (defaults.data(forKey: Key.bars).flatMap { try? JSONDecoder().decode([CustomBar].self, from: $0) }) ?? Defaults.bars
        self.keepAwake = defaults.object(forKey: Key.keepAwake) as? Bool ?? Defaults.keepAwake
        self.warmupInStats = defaults.object(forKey: Self.warmupInStatsKey) as? Bool ?? Defaults.warmupInStats
        self.timerVolume = defaults.object(forKey: Key.timerVolume) as? Int ?? Defaults.timerVolume
        self.checkVolume = defaults.object(forKey: Key.checkVolume) as? Int ?? Defaults.checkVolume
        self.recordVolume = defaults.object(forKey: Key.recordVolume) as? Int ?? Defaults.recordVolume
        self.defaultVisibility = defaults.string(forKey: Key.defaultVisibility) ?? Defaults.defaultVisibility
        self.mutedFriends = defaults.stringArray(forKey: Key.mutedFriends) ?? Defaults.mutedFriends
        self.coach = defaults.data(forKey: Key.coach).flatMap { try? JSONDecoder().decode(Coach.Setting.self, from: $0) } ?? Defaults.coach
        self.excludedExercises = defaults.stringArray(forKey: Key.excludedExercises) ?? Defaults.excludedExercises
        self.seenReports = defaults.stringArray(forKey: Key.seenReports) ?? []
        self.entryMode = defaults.string(forKey: Key.entryMode) == "table" ? "table" : Defaults.entryMode
        self.watchEnabled = defaults.object(forKey: Key.watchEnabled) as? Bool ?? true
        self.soundsEnabled = defaults.object(forKey: Key.soundsEnabled) as? Bool ?? true
        Lang.apply(language)
    }

    var accentColor: Color { accent.color }
}
