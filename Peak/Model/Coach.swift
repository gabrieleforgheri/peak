import Foundation

/// L'allenatore automatico (HEVY fase 10): regole scritte, niente caso. Gemello di `common/coach.ts`, provato su
/// `common/fixtures/coach.json`: stesso ingresso, stessa uscita. Qui solo Foundation; catalogo e modelli li passa chi chiama.
///
/// - `generate` 10.1: la scheda dalle risposte. `loadStatus` 10.2: l'etichetta del carico. `alternatives` 10.3: i sostituti.
///   `report` 10.4. `week`, `deloadWeek`, `deloadPlan`, `rotate` 10.5: scarico ogni 6 settimane e rotazione a blocchi.
enum Coach {
    enum Level: String, Codable, CaseIterable { case beginner, intermediate, advanced }
    enum Goal: String, Codable, CaseIterable { case strength, muscle, fitness }

    /// Quello che serve di una voce del catalogo. Famiglia e tipo di movimento si calcolano una volta.
    struct Entry {
        let id: String
        let equipment: String
        let measure: Measure
        let muscles: [String]
        let family: String
        let isCompound: Bool
        let isNiche: Bool
        /// Voce con `niche: true` nel catalogo: mai nelle schede generate.
        let isExtra: Bool

        init(id: String, equipment: String?, measure: String?, muscles: [String], niche: Bool? = nil) {
            self.id = id
            self.equipment = equipment ?? "other"
            self.measure = Measure(raw: measure)
            self.muscles = muscles
            family = Coach.movement(of: id)
            isCompound = Coach.compoundFamilies.contains(family)
            isExtra = niche == true
            isNiche = isExtra || Coach.matches(Coach.niche, id)
        }

        /// Voci che stanno in una scheda di forza: a ripetizioni (con o senza peso), non cardio.
        var isRepBased: Bool { equipment != "cardio" && [.weightReps, .weighted, .assisted, .reps].contains(measure) }
    }

    struct Answers: Equatable {
        var level: Level = .beginner
        var goal: Goal = .muscle
        /// Gli attrezzi che hai; il corpo libero c'è sempre.
        var equipment: [String] = Equipment.all
        var days = 3
        var minutes = 60
        /// Muscoli da curare di più (al massimo 4).
        var focus: [String] = []
        /// Id del catalogo da non proporre mai.
        var excluded: [String] = []
        /// Il blocco di 6 settimane (0 = il primo): cambia gli accessori, mai gli esercizi principali.
        var block = 0
        /// Il cardio in ogni giorno. Senza risposta vale la regola di prima (in fondo, solo per `fitness` da 45 minuti).
        var cardio: Cardio?
    }
    enum Cardio: String, Codable, CaseIterable { case none, start, end }

    /// Le risposte con cui è nata la scheda generata e le due opzioni che la riguardano (`CoachSetting` in common/docs.ts): serve a rigenerarla
    /// e a contare le settimane. `program` = uuid della scheda creata.
    struct Setting: Codable, Equatable {
        var program: String
        var level: Level
        var goal: Goal
        var equipment: [String]
        var days: Int
        var minutes: Int
        var focus: [String]
        var deload = false
        var startedAt: Date
        var cardio: Cardio?

        func answers(excluded: [String], block: Int = 0) -> Answers {
            Answers(level: level, goal: goal, equipment: equipment, days: days, minutes: minutes, focus: focus, excluded: excluded, block: block, cardio: cardio)
        }
    }

    static let dayRange = 1...7
    static let minuteRange = 20...120
    static let maxFocus = 4
    /// Quante settimane dura un blocco: ogni sesta è di scarico (se acceso) e dopo l'ultima si cambiano gli accessori.
    static let blockWeeks = 6
    /// Le serie settimanali per muscolo che non si superano mai.
    static var maxWeeklySets: Double { Statistics.recommendedWeeklySets.high }
    static let focusBonus = 4.0
    private static func targetSets(_ level: Level) -> Double { level == .beginner ? 10 : level == .intermediate ? 12 : 14 }

    // MARK: - Le scelte delle domande (come il Trainer di Hevy; gemelle di `COACH_PLACES`... in common/coach.ts, provate dalla fixture)

    enum Place: String, CaseIterable { case large, commercial, garage, home }
    /// Dove ti alleni: ogni posto è un profilo di attrezzi (poi si può ritoccare); il corpo libero c'è sempre.
    static let places: [(id: Place, equipment: [String])] = [
        (.large, Equipment.all.filter { $0 != "bodyweight" }),
        (.commercial, ["barbell", "dumbbell", "machine", "cable", "smith", "cardio"]),
        (.garage, ["barbell", "dumbbell", "kettlebell", "plates", "band"]),
        (.home, ["dumbbell", "kettlebell", "band"])
    ]
    /// Il profilo che combacia con questi attrezzi (a parte l'ordine), o nil se sono stati ritoccati.
    static func place(of equipment: [String]) -> Place? {
        places.first { Set($0.equipment) == Set(equipment) && $0.equipment.count == equipment.count }?.id
    }

    enum FocusGroup: String, CaseIterable { case balanced, core, chest, arms, legs, shoulders, back }
    /// Il gruppo da curare di più (uno solo): i muscoli che diventano `focus`. Equilibrato = nessuno.
    static let focusGroups: [(id: FocusGroup, muscles: [String])] = [
        (.balanced, []), (.core, ["abs", "obliques"]), (.chest, ["chest"]), (.arms, ["biceps", "triceps", "forearm"]),
        (.legs, ["quadriceps", "hamstring", "gluteal", "calves"]), (.shoulders, ["deltoids", "trapezius"]), (.back, ["upperBack", "lowerBack", "trapezius"])
    ]
    /// Il gruppo che combacia con questi muscoli, o nil se vengono da un'altra scelta (una scheda salvata prima).
    static func focusGroup(of focus: [String]) -> FocusGroup? {
        focusGroups.first { Set($0.muscles) == Set(focus) && $0.muscles.count == focus.count }?.id
    }

    /// I giorni a settimana fra cui scegliere (il 7 resta valido nelle schede già salvate), la durata in minuti, e quelle consigliate.
    static let dayOptions = [1, 2, 3, 4, 5, 6]
    static let minuteOptions = [40, 60, 80]
    static let recommendedDays = 3, recommendedMinutes = 60

    // MARK: - Famiglie di movimento (dall'id; vale la prima regola che combacia, senza regola la famiglia è l'id)

    private static func regex(_ pattern: String) -> NSRegularExpression? { try? NSRegularExpression(pattern: pattern) }
    fileprivate static func matches(_ re: NSRegularExpression?, _ id: String) -> Bool {
        re?.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)) != nil
    }

    private static let movements: [(re: NSRegularExpression?, family: String)] = [
        (#"^(rowing-machine|ski-erg|treadmill|exercise-bike|spin-bike|elliptical|stair-climber|assault-bike|jump-rope|outdoor-run|walk|cycling)$"#, "cardio"),
        (#"^upright-row"#, "upright-row"),
        (#"^(rear-delt|reverse-pec-deck|reverse-fly|face-pull|band-face-pull|band-pull-apart|y-raise)"#, "rear-delt"),
        (#"^external-rotation"#, "external-rotation"),
        (#"lateral-raise"#, "lateral-raise"),
        (#"front-raise"#, "front-raise"),
        (#"^(overhead-press|shoulder-press|arnold-press|push-press|dumbbell-push-press|landmine-press|landmine-shoulder|handstand|pike-push|bradford|cuban|cable-shoulder-press|band-shoulder-press)"#, "overhead-press"),
        (#"^(close-grip-bench|bench-press-close|jm-press|tate-press|floor-press|diamond)"#, "close-press"),
        (#"^(triceps-pushdown|band-triceps-pushdown)"#, "pushdown"),
        (#"overhead-triceps|french-press"#, "triceps-overhead"),
        (#"skull-crusher"#, "skull-crusher"),
        (#"glute-kickback"#, "glute-kickback"),
        (#"kickback"#, "kickback"),
        (#"^triceps-(machine|extension-machine)"#, "triceps-machine"),
        (#"^triceps-dip|^dip-|^parallel-bar-dip"#, "dip"),
        (#"^incline-(bench-press|chest|dumbbell-fly)"#, "incline-press"),
        (#"fly|^pec-deck"#, "fly"),
        (#"pullover"#, "pullover"),
        (#"(bench-press|chest-press|squeeze-press|neutral-grip-dumbbell-press|push-up)"#, "chest-press"),
        (#"(lat-pulldown|pull-up|chin-up|straight-arm-pulldown|band-lat-pulldown)"#, "pulldown"),
        (#"(^|-)row(-|$)"#, "row"),
        (#"shrug"#, "shrug"),
        (#"(deadlift|good-morning|rack-pull|romanian|stiff-leg)"#, "hinge"),
        (#"(back-extension|reverse-hyper|back-raise|bird-dog)"#, "back-extension"),
        (#"(leg-curl|nordic|glute-ham)"#, "leg-curl"),
        (#"(hip-thrust|glute-bridge|glute-machine)"#, "hip-thrust"),
        (#"(abductor|hip-abduction|lateral-walk)"#, "abduction"),
        (#"(adductor|hip-adduction|lateral-lunge)"#, "adduction"),
        (#"calf-raise|calf-machine|donkey|^standing-calf|^seated-calf"#, "calf"),
        (#"leg-extension|sissy"#, "leg-extension"),
        (#"(leg-press|belt-squat)"#, "leg-press"),
        (#"(lunge|split-squat|step-up)"#, "lunge"),
        (#"squat"#, "squat"),
        (#"^(wrist-curl|reverse-wrist|forearm-curl|wrist-roller)"#, "wrist"),
        (#"reverse-curl"#, "reverse-curl"),
        (#"(hammer-curl|cross-body)"#, "hammer-curl"),
        (#"curl"#, "curl"),
        (#"(crunch|sit-up|ab-wheel|v-up|ab-coaster)"#, "crunch"),
        (#"(leg-raise|knee-raise|toes-to-bar|dragon|l-sit)"#, "leg-raise"),
        (#"(plank|hollow|dead-bug|mountain)"#, "plank"),
        (#"(woodchop|pallof|rotary|twist|landmine-rotation)"#, "rotation"),
        (#"side-bend|side-plank|suitcase"#, "side-bend")
    ].map { (regex($0.0), $0.1) }

    static func movement(of id: String) -> String { movements.first { matches($0.re, id) }?.family ?? id }

    fileprivate static let compoundFamilies: Set<String> = ["chest-press", "incline-press", "dip", "overhead-press", "close-press", "pulldown", "row", "hinge", "leg-press", "lunge", "squat", "hip-thrust"]

    /// Varianti meno comuni: si scelgono solo quando non c'è di meglio nella stessa famiglia.
    fileprivate static let niche = regex(#"landmine|behind-neck|zercher|safety-bar|squat-pause|squat-box|squat-overhead|single|one-arm|reverse-grip|converging|cuban|bradford|handstand|deficit|squeeze|dragon|21s|spider|bayesian|drag-curl|zottman|jm-press|tate|pendlay|yates|meadows|hack-squat-reverse|hack-squat-barbell|leverage|pendulum|plate-loaded|-high|-low|wide|rack-pull|good-morning|decline|donkey|sissy|toes-to-bar|l-sit|push-press|seated-barbell|upright|neutral-grip|trap-bar|-weighted|concentration|incline-dumbbell-fly|belt-squat|assisted"#)
    private static let lowerBody: Set<String> = ["quadriceps", "hamstring", "gluteal", "calves", "adductors", "tibialis"]

    /// Una voce è alla portata di chi ha questi attrezzi? Il corpo libero sì sempre; il cardio da palestra solo con `cardio`, quello all'aperto sempre.
    static func allows(_ equipment: [String], _ e: Entry) -> Bool {
        if e.equipment == "bodyweight" { return true }
        if e.equipment == "cardio" { return equipment.contains("cardio") || ReadyPrograms.outdoorCardio.contains(e.id) }
        return equipment.contains(e.equipment)
    }

    /// Quale attrezzo preferire fra voci equivalenti.
    private static func tiers(_ goal: Goal, _ level: Level, compound: Bool, lower: Bool) -> [String] {
        let rest = ["kettlebell", "band", "plates", "other", "cardio"]
        if !compound {
            return goal == .fitness || lower ? ["machine", "cable", "dumbbell", "band", "bodyweight", "barbell", "smith"] + rest
                : ["cable", "machine", "dumbbell", "barbell", "smith", "band", "bodyweight"] + rest
        }
        if goal == .strength { return ["barbell", "smith", "dumbbell", "machine", "cable", "bodyweight"] + rest }
        if level == .beginner || goal == .fitness { return ["machine", "dumbbell", "smith", "cable", "barbell", "bodyweight"] + rest }
        return ["barbell", "dumbbell", "machine", "smith", "cable", "bodyweight"] + rest
    }

    // MARK: - I giorni: schemi e posti

    enum DayKind: String, Codable {
        case fullA = "full-a", fullB = "full-b", fullC = "full-c", push, pull, legs, upper, lower
        var isFull: Bool { self == .fullA || self == .fullB || self == .fullC }
        var name: (it: String, en: String, es: String, icon: String) {
            switch self {
            case .push: return ("Push", "Push", "Push", "muscle:petto")
            case .pull: return ("Pull", "Pull", "Pull", "muscle:schiena")
            case .legs: return ("Gambe", "Legs", "Piernas", "muscle:gambe")
            case .upper: return ("Parte alta", "Upper", "Tren superior", "muscle:petto")
            case .lower: return ("Parte bassa", "Lower", "Tren inferior", "muscle:gambe")
            case .fullA: return ("Full Body A", "Full Body A", "Full Body A", "muscle:gambe")
            case .fullB: return ("Full Body B", "Full Body B", "Full Body B", "muscle:schiena")
            case .fullC: return ("Full Body C", "Full Body C", "Full Body C", "muscle:petto")
            }
        }
    }
    enum Split: String, Codable {
        case fullBody = "full-body", upperLower = "upper-lower", pushPullLegs = "push-pull-legs", mixed
        var name: (it: String, en: String, es: String) {
            switch self {
            case .fullBody: return ("Full Body", "Full Body", "Full Body")
            case .upperLower: return ("Upper / Lower", "Upper / Lower", "Superior / Inferior")
            case .pushPullLegs: return ("Push / Pull / Legs", "Push / Pull / Legs", "Push / Pull / Piernas")
            case .mixed: return ("Misto", "Mixed", "Mixto")
            }
        }
    }
    private enum Role { case main, compound, iso }
    private struct Slot {
        let muscle: String, families: [String], role: Role
        init(_ muscle: String, _ families: [String], _ role: Role) { self.muscle = muscle; self.families = families; self.role = role }
    }

    static func kinds(days: Int, level: Level) -> [DayKind] {
        switch min(dayRange.upperBound, max(dayRange.lowerBound, days)) {
        case 1: return [.fullA]
        case 2: return [.fullA, .fullB]
        case 3: return level == .beginner ? [.fullA, .fullB, .fullC] : [.push, .pull, .legs]
        case 4: return [.upper, .lower, .upper, .lower]
        case 5: return level == .beginner ? [.upper, .lower, .upper, .lower, .fullC] : [.push, .pull, .legs, .upper, .lower]
        case 6: return [.push, .pull, .legs, .push, .pull, .legs]
        default: return [.push, .pull, .legs, .push, .pull, .legs, .fullC]
        }
    }

    static func split(_ kinds: [DayKind]) -> Split {
        if kinds.allSatisfy(\.isFull) { return .fullBody }
        if kinds.allSatisfy({ $0 == .upper || $0 == .lower }) { return .upperLower }
        return kinds.allSatisfy { [.push, .pull, .legs].contains($0) } ? .pushPullLegs : .mixed
    }

    private static let slots: [DayKind: [Slot]] = [
        .push: [
            Slot("chest", ["chest-press"], .main),
            Slot("deltoids", ["overhead-press"], .compound),
            Slot("chest", ["incline-press"], .compound),
            Slot("deltoids", ["lateral-raise"], .iso),
            Slot("triceps", ["pushdown", "triceps-overhead", "triceps-machine"], .iso),
            Slot("chest", ["fly"], .iso),
            Slot("triceps", ["triceps-overhead", "skull-crusher", "kickback"], .iso)
        ],
        .pull: [
            Slot("upperBack", ["pulldown"], .main),
            Slot("upperBack", ["row"], .compound),
            Slot("deltoids", ["rear-delt"], .iso),
            Slot("biceps", ["curl"], .iso),
            Slot("upperBack", ["pullover", "row"], .compound),
            Slot("biceps", ["hammer-curl", "curl"], .iso),
            Slot("trapezius", ["shrug"], .iso),
            Slot("abs", ["leg-raise", "crunch"], .iso)
        ],
        .legs: [
            Slot("quadriceps", ["squat"], .main),
            Slot("hamstring", ["hinge"], .compound),
            Slot("quadriceps", ["leg-press", "lunge"], .compound),
            Slot("hamstring", ["leg-curl"], .iso),
            Slot("gluteal", ["hip-thrust"], .compound),
            Slot("quadriceps", ["leg-extension"], .iso),
            Slot("calves", ["calf"], .iso),
            Slot("abs", ["crunch", "leg-raise"], .iso)
        ],
        .upper: [
            Slot("chest", ["chest-press"], .main),
            Slot("upperBack", ["row", "pulldown"], .compound),
            Slot("deltoids", ["overhead-press"], .compound),
            Slot("upperBack", ["pulldown", "row"], .compound),
            Slot("biceps", ["curl"], .iso),
            Slot("triceps", ["pushdown", "triceps-overhead"], .iso),
            Slot("deltoids", ["lateral-raise"], .iso),
            Slot("chest", ["incline-press", "fly"], .compound),
            Slot("deltoids", ["rear-delt"], .iso),
            Slot("biceps", ["hammer-curl", "curl"], .iso),
            Slot("triceps", ["triceps-overhead", "skull-crusher", "pushdown"], .iso)
        ],
        .lower: [
            Slot("quadriceps", ["squat"], .main),
            Slot("hamstring", ["hinge"], .compound),
            Slot("quadriceps", ["leg-press", "lunge"], .compound),
            Slot("hamstring", ["leg-curl"], .iso),
            Slot("gluteal", ["hip-thrust"], .compound),
            Slot("calves", ["calf"], .iso),
            Slot("quadriceps", ["leg-extension"], .iso),
            Slot("abs", ["crunch", "leg-raise"], .iso)
        ],
        .fullA: [
            Slot("quadriceps", ["squat", "leg-press"], .main),
            Slot("chest", ["chest-press"], .compound),
            Slot("upperBack", ["row"], .compound),
            Slot("hamstring", ["leg-curl", "hinge"], .iso),
            Slot("deltoids", ["lateral-raise"], .iso),
            Slot("biceps", ["curl"], .iso),
            Slot("triceps", ["pushdown", "triceps-overhead"], .iso),
            Slot("abs", ["crunch", "leg-raise"], .iso)
        ],
        .fullB: [
            Slot("hamstring", ["hinge"], .main),
            Slot("deltoids", ["overhead-press"], .compound),
            Slot("upperBack", ["pulldown"], .compound),
            Slot("quadriceps", ["leg-press", "lunge"], .compound),
            Slot("chest", ["incline-press", "chest-press"], .compound),
            Slot("triceps", ["triceps-overhead", "pushdown"], .iso),
            Slot("biceps", ["hammer-curl", "curl"], .iso),
            Slot("calves", ["calf"], .iso)
        ],
        .fullC: [
            Slot("gluteal", ["hip-thrust"], .main),
            Slot("chest", ["chest-press", "incline-press"], .compound),
            Slot("upperBack", ["row", "pulldown"], .compound),
            Slot("quadriceps", ["squat", "lunge", "leg-press"], .compound),
            Slot("deltoids", ["rear-delt", "lateral-raise"], .iso),
            Slot("biceps", ["curl"], .iso),
            Slot("triceps", ["pushdown"], .iso),
            Slot("abs", ["leg-raise", "crunch"], .iso)
        ]
    ]

    /// Per i muscoli da curare: le famiglie dell'esercizio in più.
    private static let focusFamilies: [String: [String]] = [
        "chest": ["fly", "incline-press"],
        "deltoids": ["lateral-raise", "rear-delt"],
        "upperBack": ["pulldown", "row", "pullover"],
        "trapezius": ["shrug"],
        "lowerBack": ["back-extension"],
        "abs": ["crunch", "leg-raise", "plank"],
        "obliques": ["rotation", "side-bend"],
        "biceps": ["curl", "hammer-curl"],
        "triceps": ["pushdown", "triceps-overhead", "skull-crusher", "kickback"],
        "forearm": ["wrist", "reverse-curl"],
        "quadriceps": ["leg-extension", "lunge", "leg-press"],
        "adductors": ["adduction"],
        "tibialis": [],
        "gluteal": ["hip-thrust", "abduction", "glute-kickback"],
        "hamstring": ["leg-curl", "hinge"],
        "calves": ["calf"]
    ]

    // MARK: - Cosa si prescrive

    private static func reps(_ goal: Goal, _ level: Level, _ role: Role, _ e: Entry) -> (Int, Int) {
        var r: (Int, Int)
        switch (goal, role) {
        case (.strength, .main): r = (4, 6)
        case (.strength, .compound): r = (6, 8)
        case (.strength, .iso): r = (8, 12)
        case (.muscle, .main): r = (6, 10)
        case (.muscle, .compound): r = (8, 12)
        case (.muscle, .iso): r = (10, 15)
        case (.fitness, .main): r = (8, 12)
        case (.fitness, .compound): r = (10, 15)
        case (.fitness, .iso): r = (12, 15)
        }
        if role == .main, level == .beginner, goal != .fitness { r.0 += 2; r.1 += 2 }
        if e.equipment == "bodyweight" || e.equipment == "band" { r = (max(r.0, 10), max(r.1, 15)) }
        return r
    }

    private static func rest(_ goal: Goal, _ role: Role) -> Int {
        switch goal {
        case .strength: return role == .main ? 180 : role == .compound ? 120 : 90
        case .muscle: return role == .main ? 150 : role == .compound ? 90 : 60
        case .fitness: return role == .main ? 90 : role == .compound ? 75 : 45
        }
    }

    private static func sets(_ level: Level, _ role: Role) -> Int {
        switch level {
        case .beginner: return role == .iso ? 2 : 3
        case .intermediate: return role == .main ? 4 : 3
        case .advanced: return role == .iso ? 3 : 4
        }
    }
    private static let maxItemSets = 5

    /// Quanti riscaldamenti per il primo e il secondo esercizio con peso del giorno.
    private static func warmups(_ goal: Goal, _ level: Level, _ nth: Int) -> Int {
        switch goal {
        case .strength: return nth == 0 ? 2 : nth == 1 ? 1 : 0
        case .muscle: return nth == 0 ? (level == .advanced ? 2 : 1) : 0
        case .fitness: return 0
        }
    }

    /// Con poco tempo si accorciano i recuperi: così in 20 minuti entrano tre o quattro esercizi e non solo il primo.
    private static func restCap(_ minutes: Int) -> Int { minutes <= 30 ? 75 : minutes < 45 ? 105 : .max }

    private static func item(_ e: Entry, _ role: Role, sets: Int, warm: Int, _ goal: Goal, _ level: Level, _ minutes: Int) -> ProgramItem {
        let r = reps(goal, level, role, e)
        return ProgramItem(
            catalog: e.id,
            rows: Array(repeating: ProgramRow(type: .warmup, repsMin: 8, repsMax: 8), count: warm)
                + Array(repeating: ProgramRow(type: .normal, repsMin: r.0, repsMax: r.1), count: sets),
            rest: min(rest(goal, role), restCap(minutes))
        )
    }

    private static func muscleSets(_ e: Entry, _ n: Int) -> [String: Double] { MuscleSets.count([(e.muscles, false)]).mapValues { $0 * Double(n) } }

    private static let cardioOrder = ["rowing-machine", "exercise-bike", "elliptical", "treadmill", "stair-climber", "assault-bike", "spin-bike", "ski-erg", "jump-rope", "walk", "outdoor-run", "cycling"]

    // MARK: - 10.1 La scheda

    struct Generated {
        var split: Split
        var kinds: [DayKind]
        var it: ReadyProgram.Text
        var en: ReadyProgram.Text
        var es: ReadyProgram.Text
        var level: Level
        var goal: Goal
        var days: [ProgramDay]
        /// Minuti stimati di ogni giorno.
        var minutes: [Int]
        /// Serie a settimana per muscolo, riscaldamento escluso.
        var weeklySets: [String: Double]
    }

    /// `suggested`: i macchinari proposti al primo avvio (`Onboarding.suggested`), preferiti per chi comincia.
    static func generate(_ answers: Answers, catalog: [Entry], suggested: Set<String>, owned: Set<String> = []) -> Generated {
        let level = answers.level, goal = answers.goal
        let minutes = min(minuteRange.upperBound, max(minuteRange.lowerBound, answers.minutes))
        let block = max(0, answers.block)
        var seenFocus = Set<String>()
        let focus = Array(answers.focus.filter { seenFocus.insert($0).inserted }.prefix(maxFocus))
        let excluded = Set(answers.excluded)
        let order = Dictionary(catalog.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { $1 })
        let byId = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let pool = catalog.filter { !$0.isExtra && $0.isRepBased && allows(answers.equipment, $0) && !excluded.contains($0.id) }
        let kinds = kinds(days: answers.days, level: level)

        // i posti di ogni giorno, con i muscoli da curare in alto e un esercizio in più per loro
        let everywhere = focus.filter { m in !kinds.contains { slots[$0]!.contains { $0.muscle == m } } }
        let daySlots: [[Slot]] = kinds.enumerated().map { d, kind in
            var list = slots[kind]!
            for m in focus {
                var first = list.firstIndex { $0.muscle == m } ?? -1
                if first < 0, !(everywhere.contains(m) && (d == 0 || d == kinds.count / 2)) { continue }
                if first > 1 { let s = list.remove(at: first); list.insert(s, at: 1); first = 1 }
                guard let families = focusFamilies[m], let lead = families.first else { continue }
                list.insert(Slot(m, families, compoundFamilies.contains(lead) ? .compound : .iso), at: min(max(first, 1) + 1, list.count))
            }
            return list
        }

        // quanto per giorno: l'obiettivo settimanale del muscolo diviso fra i giorni che lo allenano
        func allowance(_ m: String) -> Double? {
            let n = daySlots.filter { $0.contains { $0.muscle == m } }.count
            guard n > 0 else { return nil }
            return (min(maxWeeklySets, targetSets(level) + (focus.contains(m) ? focusBonus : 0)) / Double(n)).rounded(.up)
        }

        var week: [String: Double] = [:]
        var usedWeek = Set<String>()
        var out: [ProgramDay] = []
        var outKinds: [DayKind] = []
        let wantCardio = answers.cardio ?? (goal == .fitness && minutes >= 45 ? .end : Cardio.none)
        let finisherSeconds = wantCardio == .none ? 0 : minutes >= 60 ? 600 : minutes >= 45 ? 480 : 300
        let cardio = finisherSeconds == 0 ? [] : cardioOrder.compactMap { byId[$0] }.filter {
            $0.equipment == "cardio" && ReadyPrograms.isTimed($0.measure) && allows(answers.equipment, $0) && !excluded.contains($0.id)
        }

        for (d, kind) in kinds.enumerated() {
            var items: [ProgramItem] = []
            var families = Set<String>()
            var day: [String: Double] = [:], direct: [String: Double] = [:] // `direct`: solo le serie in cui il muscolo è il principale
            var loaded = 0
            // il suo tempo conta subito; se serve all'inizio, passa davanti alla fine
            let fin = cardio.isEmpty ? nil : ProgramItem(catalog: cardio[(d + block) % cardio.count].id,
                                                         rows: [ProgramRow(type: .normal, repsMin: 0, repsMax: 0, seconds: finisherSeconds)], rest: 0)
            func fits(_ list: [ProgramItem]) -> Bool { ReadyPrograms.estimateMinutes(list + (fin.map { [$0] } ?? [])) <= minutes }
            func over(_ add: [String: Double]) -> Bool { add.contains { week[$0.key, default: 0] + day[$0.key, default: 0] + $0.value > maxWeeklySets } }

            for (si, s) in daySlots[d].enumerated() where items.count < 9 {
                func free(_ e: Entry) -> Bool { e.muscles.first == s.muscle && !families.contains(e.family) }
                var cands = pool.filter { free($0) && s.families.contains($0.family) }
                if cands.isEmpty { cands = pool.filter { free($0) && $0.isCompound == (s.role != .iso) } }
                if cands.isEmpty { continue }
                let tier = tiers(goal, level, compound: s.role != .iso, lower: lowerBody.contains(s.muscle))
                func key(_ e: Entry) -> [Int] {
                    [si > 0 && usedWeek.contains(e.id) ? 1 : 0, s.families.firstIndex(of: e.family) ?? 0,
                     e.isNiche && !(level == .beginner && e.measure == .assisted) ? 1 : 0, tier.firstIndex(of: e.equipment) ?? -1,
                     level == .beginner && suggested.contains(e.id) ? 0 : 1, owned.contains(e.id) ? 0 : 1, order[e.id] ?? 0]
                }
                let sorted = cands.map { ($0, key($0)) }.sorted { $0.1.lexicographicallyPrecedes($1.1) }.map(\.0)
                // varietà a blocchi: gli accessori scorrono fra i primi quattro, il principale mai
                let e = s.role == .main ? sorted[0] : sorted[block % min(4, sorted.count)]
                let base = min(maxItemSets, sets(level, s.role) + (focus.contains(s.muscle) ? 1 : 0))
                let heavy = s.role != .iso && e.equipment != "bodyweight" && e.equipment != "band" && e.measure != .reps && e.measure != .assisted
                let warm = heavy && minutes > 30 ? warmups(goal, level, loaded) : 0
                let room = allowance(s.muscle)
                var attempts = stride(from: min(base, goal == .fitness || minutes <= 30 ? 3 : maxItemSets), through: 2, by: -1).map { ($0, warm) }
                attempts.append((2, 0))
                if items.isEmpty { attempts.append((1, 0)) } // un giorno non resta mai vuoto per il tempo
                for (n, w) in attempts {
                    let add = muscleSets(e, n)
                    if over(add) { continue }
                    if let room, direct[s.muscle, default: 0] + Double(n) > room { continue }
                    let new = item(e, s.role, sets: n, warm: w, goal, level, minutes)
                    if !fits(items + [new]) { continue }
                    items.append(new); families.insert(e.family); usedWeek.insert(e.id)
                    if heavy { loaded += 1 }
                    for (m, v) in add { day[m, default: 0] += v }
                    direct[s.muscle, default: 0] += Double(n)
                    break
                }
            }

            if let fin, let e = byId[fin.catalog] {
                let add = muscleSets(e, 1)
                if !over(add), fits(items) {
                    items.append(fin)
                    for (m, v) in add { day[m, default: 0] += v }
                }
            }
            for (m, v) in day { week[m, default: 0] += v }
            // il primo esercizio è sempre un composto
            if let lead = items.firstIndex(where: { byId[$0.catalog]?.isCompound == true }), lead > 0 { items.insert(items.remove(at: lead), at: 0) }
            if wantCardio == .start, let fin, items.count > 1, items.last == fin { items.insert(items.removeLast(), at: 0) }
            if items.isEmpty { continue }
            out.append(ProgramDay(it: kind.name.it, en: kind.name.en, es: kind.name.es, icon: kind.name.icon, items: items))
            outKinds.append(kind)
        }

        // un giorno che compare più volte si chiama A, B...
        for kind in Set(outKinds) where !kind.isFull {
            let at = outKinds.indices.filter { outKinds[$0] == kind }
            guard at.count > 1 else { continue }
            for (n, i) in at.enumerated() {
                let letter = String(UnicodeScalar(UInt8(65 + n)))
                out[i].it += " " + letter
                out[i].en += " " + letter
                out[i].es = (out[i].es ?? "") + " " + letter
            }
        }

        let split = split(outKinds), n = out.count
        let weekly = MuscleSets.count(out.flatMap { $0.items.flatMap { item in item.rows.map { (byId[item.catalog]?.muscles ?? [], $0.type == .warmup) } } })
        let aim: (it: String, en: String, es: String) = goal == .strength ? ("la forza", "strength", "la fuerza") : goal == .muscle ? ("la massa muscolare", "muscle", "la masa muscular") : ("la forma fisica", "general fitness", "la forma física")
        return Generated(
            split: split, kinds: outKinds,
            it: .init(name: "\(split.name.it) \(n) \(n == 1 ? "Giorno" : "Giorni")",
                      description: "Scheda su misura: \(n) allenamenti a settimana da circa \(minutes) minuti, per \(aim.it). Si parte dai movimenti composti; i pesi li scegli tu."),
            en: .init(name: "\(split.name.en) \(n) \(n == 1 ? "Day" : "Days")",
                      description: "Custom program: \(n) workouts a week of about \(minutes) minutes, for \(aim.en). It starts from compound lifts; you pick the weights."),
            es: .init(name: "\(split.name.es) \(n) \(n == 1 ? "Día" : "Días")",
                      description: "Rutina a medida: \(n) entrenamientos por semana de unos \(minutes) minutos, para \(aim.es). Se parte de los movimientos compuestos; los pesos los eliges tú."),
            level: level, goal: goal, days: out, minutes: out.map { ReadyPrograms.estimateMinutes($0.items) }, weeklySets: weekly
        )
    }

    // MARK: - 10.2 L'etichetta del carico

    enum LoadStatus: String, Codable { case up, learning, hold }

    /// `history`: le serie di lavoro delle sessioni concluse dello stesso esercizio, dalla più vecchia. Meno di due: «In apprendimento».
    static func loadStatus(_ history: [[(weight: Double, reps: Int)]], range: ClosedRange<Int>) -> LoadStatus {
        guard history.count >= 2, let last = history.last else { return .learning }
        return Progression.next(lastSession: last, step: 1, range: range)?.up == true ? .up : .hold
    }

    // MARK: - 10.3 Sostituzioni

    /// Fino a quattro sostituti dello stesso muscolo principale e di movimento simile. `equipment` nil = nessun filtro; `inDay`: gli id già
    /// nel giorno; `owned`: quelli che hai già, prima a parità. `id` vuoto = un esercizio personalizzato.
    static func alternatives(id: String, muscles: [String], equipment own: String? = nil, catalog: [Entry], equipment: [String]? = nil,
                             excluded: [String] = [], inDay: [String] = [], owned: [String] = []) -> [String] {
        guard let primary = muscles.first else { return [] }
        let me = catalog.first { $0.id == id }
        let family = id.isEmpty ? "" : movement(of: id)
        let compound = id.isEmpty ? muscles.count > 1 : compoundFamilies.contains(family)
        let eq = me?.equipment ?? own
        let skip = Set(excluded + inDay + [id]), have = Set(owned)
        let timed = me.map { ReadyPrograms.isTimed($0.measure) } ?? false, distance = me?.measure == .weightDistance
        let scored: [(String, [Int])] = catalog.enumerated().compactMap { i, e in
            guard e.muscles.first == primary, !skip.contains(e.id), (e.equipment == "cardio") == (me?.equipment == "cardio") else { return nil }
            if let equipment, !allows(equipment, e) { return nil }
            guard ReadyPrograms.isTimed(e.measure) == timed, (e.measure == .weightDistance) == distance else { return nil }
            let same = !family.isEmpty && e.family == family
            guard same || e.isCompound == compound else { return nil }
            return (e.id, [same ? 0 : 1, have.contains(e.id) ? 0 : 1, e.isNiche ? 1 : 0, eq != nil && e.equipment == eq ? 0 : 1, i])
        }
        return scored.sorted { $0.1.lexicographicallyPrecedes($1.1) }.prefix(4).map(\.0)
    }

    // MARK: - 10.5 Scarico e varietà

    /// La settimana dell'allenatore, da 0 (la prima dopo `startedAt`): giorni di calendario, non multipli di 24 ore.
    static func week(startedAt: Date?, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let startedAt else { return nil }
        let days = Statistics.daysBetween(Statistics.dayKey(startedAt, calendar: calendar), Statistics.dayKey(now, calendar: calendar))
        return Int((Double(days) / 7).rounded(.down))
    }

    /// Il blocco di 6 settimane in corso (0 = il primo, o niente allenatore).
    static func block(startedAt: Date?, now: Date = Date(), calendar: Calendar = .current) -> Int {
        max(0, week(startedAt: startedAt, now: now, calendar: calendar) ?? 0) / blockWeeks
    }

    /// È la settimana di scarico? Ogni sesta da `startedAt`, solo se `deload` è acceso.
    static func deloadWeek(startedAt: Date?, deload: Bool, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard deload, let w = week(startedAt: startedAt, now: now, calendar: calendar), w >= 0 else { return false }
        return (w + 1) % blockWeeks == 0
    }

    private static func round2(_ x: Double) -> Double { (x * 100 + 0.5).rounded(.down) / 100 }

    /// Un peso (kg) della settimana di scarico: -40 % arrotondato al passo dell'esercizio, mai sopra il peso di partenza né a zero.
    static func deloadWeight(_ weight: Double, step: Double) -> Double {
        guard weight > 0 else { return weight }
        let raw = weight * 0.6
        guard step > 0 else { return round2(raw) }
        let r = round2((raw / step + 0.5).rounded(.down) * step)
        return min(weight, r > 0 ? r : step)
    }

    /// Il piano di un allenamento della settimana di scarico: scendono i pesi previsti, il resto resta. Si applica alla copia del piano del
    /// nuovo allenamento, mai alla scheda. `stepOf` nil = esercizio assistito: lì il peso è l'aiuto, e meno aiuto sarebbe più fatica.
    static func deloadPlan(_ plan: [TemplateItem], stepOf: (UUID) -> Double?) -> [TemplateItem] {
        plan.map { item in
            guard let step = stepOf(item.exercise) else { return item }
            var copy = item
            copy.weight = item.weight.map { deloadWeight($0, step: step) }
            copy.rows = item.rows?.map { var r = $0; r.weight = r.weight.map { deloadWeight($0, step: step) }; return r }
            return copy
        }
    }

    // MARK: - 10.4 Il report

    struct MuscleLine: Codable, Equatable { var muscle: String; var sets: Double; var band: [Double]; var status: String }
    struct GoalLine: Codable, Equatable { var target: Int; var done: Int; var reached: Bool }
    struct Report: Codable, Equatable {
        var goal: GoalLine
        /// Gli esercizi «in crescita», dal più alto.
        var growing: [Statistics.ExerciseProgress]
        /// Serie degli ultimi 7 giorni per muscolo (lavorati o da curare) contro la fascia consigliata: below, inside, above.
        var muscles: [MuscleLine]
        /// Peso medio per ripetizione negli ultimi 7 giorni, in kg.
        var averageWeight: Double
    }

    /// L'obiettivo automatico dalle ultime 8 settimane, come `weeklyGoal` in common/stats.ts.
    static func automaticGoal(_ ds: [Statistics.Digest], today: String) -> Int {
        let this = Statistics.startOfWeek(today), oldest = Statistics.addDays(this, -56)
        let weeks = ds.map { Statistics.startOfWeek($0.day) }
        let counted = weeks.filter { $0 < this && $0 >= oldest }
        guard Set(counted).count >= 2, let first = weeks.min() else { return 3 }
        let span = max(1, min(8, Statistics.daysBetween(first, this) / 7))
        return min(5, max(2, Int((Double(counted.count) / Double(span) + 0.5).rounded(.down))))
    }

    /// `muscleOrder`: tutti i muscoli, nell'ordine di `MUSCLES`.
    static func report(_ ds: [Statistics.Digest], weeklyGoal: Int, focus: [String], muscleOrder: [String], today: String) -> Report {
        let from = Statistics.addDays(today, -6)
        let target = weeklyGoal > 0 ? weeklyGoal : automaticGoal(ds, today: today)
        let done = Statistics.weeklyActivity(ds, weeks: 1, today: today).first?.workouts ?? 0
        let sets = Statistics.musclesIn(ds, from: from, to: today)
        let band = Statistics.recommendedWeeklySets
        let recent = ds.filter { $0.day >= from && $0.day <= today }
        let reps = recent.reduce(0) { $0 + $1.reps }
        return Report(
            goal: GoalLine(target: target, done: done, reached: done >= target),
            growing: Statistics.exerciseProgress(ds, today: today).filter { $0.label == .growing },
            muscles: muscleOrder.filter { sets[$0, default: 0] > 0 || focus.contains($0) }.map { m in
                let n = sets[m, default: 0]
                return MuscleLine(muscle: m, sets: n, band: [band.low, band.high], status: n < band.low ? "below" : n > band.high ? "above" : "inside")
            },
            averageWeight: reps > 0 ? round2(recent.reduce(0) { $0 + $1.volume } / Double(reps)) : 0
        )
    }
}
