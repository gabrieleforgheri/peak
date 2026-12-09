import Foundation
import SwiftData

/// I documenti sincronizzati con il server di Peak: come i modelli SwiftData diventano documenti
/// (`settingDocs` + `encodeModels`, insieme `encodeAll`) e come quelli che arrivano diventano modelli (`apply`).
///
/// Cosa NON viaggia mai: i massimali "da allenamento" (`MaxRecord.isEstimated`) e il flag
/// `isPersonalRecord`: si ricalcolano dalle serie (RecordService), uguali su ogni dispositivo.
/// I pesi sono sempre in kg, le date a secondi interi (PeakDates), gli uuid in maiuscolo.
@MainActor
enum SyncDocs {

    /// Chiave → contenuto del documento, pronto per il JSON.
    typealias Encoded = [String: [String: Any]]

    /// Ordine di applicazione: prima i genitori (macchinari, allenamenti), poi ciò che li richiama.
    static let applyOrder = ["setting", "exercise", "program", "template", "workout", "record", "set", "bodyweight", "measurement"]

    nonisolated static func key(_ kind: String, _ uuid: UUID) -> String { "\(kind):\(uuid.uuidString)" }

    // MARK: - Impostazioni condivise

    /// Le impostazioni che seguono l'account. Quelle del Watch, di Salute e dei dati interni restano del dispositivo.
    nonisolated static let settingKeys = [
        "unit", "accent", "restTimerEnabled", "restSeconds", "warmupRestPercent", "progressionEnabled", "repRangeMin",
        "repRangeMax", "plateCalculatorEnabled", "availablePlates", "tutorialDone", "tourSeen", "machineTipsSeen", "weeklyGoal", "language", "activeProgram",
        "rpeEnabled", "previousFrom", "supersetScroll", // fase 1
        "weekStart", "sex", "birthYear", "photosOnAccount", "lengthUnit",
        "warmupSteps", "bars", "keepAwake", "warmupInStats", "timerVolume", "checkVolume", "recordVolume", // 1.10, 1.11, 1.17
        "height", "heardFrom", "welcomeLetterClosed", // fase 11
        "defaultVisibility", "mutedFriends", "coach", "excludedExercises" // fasi 7, 9, 10
    ]

    private static func settingValue(_ name: String, _ settings: AppSettings) -> Any {
        switch name {
        case "unit": return settings.unit.rawValue
        case "accent": return settings.accent.rawValue
        case "restTimerEnabled": return settings.restTimerEnabled
        case "restSeconds": return settings.restSeconds
        case "warmupRestPercent": return settings.warmupRestPercent
        case "progressionEnabled": return settings.progressionEnabled
        case "repRangeMin": return settings.repRangeMin
        case "repRangeMax": return settings.repRangeMax
        case "plateCalculatorEnabled": return settings.plateCalculatorEnabled
        case "barWeight": return settings.barWeight
        case "availablePlates": return settings.availablePlates
        case "tutorialDone": return settings.tutorialDone
        case "tourSeen": return settings.tourSeen
        case "machineTipsSeen": return settings.machineTipsSeen
        case "weeklyGoal": return settings.weeklyGoal
        case "language": return settings.language
        case "activeProgram": return settings.activeProgram
        case "rpeEnabled": return settings.rpeEnabled
        case "previousFrom": return settings.previousFrom
        case "supersetScroll": return settings.supersetScroll
        case "weekStart": return settings.weekStart.rawValue
        case "sex": return settings.sex
        case "birthYear": return settings.birthYear
        case "height": return settings.height
        case "heardFrom": return settings.heardFrom
        case "welcomeLetterClosed": return settings.welcomeLetterClosed
        case "photosOnAccount": return settings.photosOnAccount
        case "lengthUnit": return settings.lengthUnit.rawValue
        case "warmupSteps": return settings.warmupSteps.map { ["percent": $0.percent, "reps": $0.reps] }
        case "bars": return settings.bars.map { ["id": $0.id, "name": $0.name, "weight": $0.weight] as [String: Any] }
        case "keepAwake": return settings.keepAwake
        case "warmupInStats": return settings.warmupInStats
        case "timerVolume": return settings.timerVolume
        case "checkVolume": return settings.checkVolume
        case "recordVolume": return settings.recordVolume
        case "defaultVisibility": return settings.defaultVisibility
        case "mutedFriends": return settings.mutedFriends
        case "coach": return coachJSON(settings.coach)
        case "excludedExercises": return settings.excludedExercises
        default: return NSNull()
        }
    }

    /// Il valore di base di una chiave (`AppSettings.Defaults`), nel formato del documento.
    nonisolated private static func settingDefault(_ name: String) -> Any {
        typealias D = AppSettings.Defaults
        switch name {
        case "unit": return D.unit.rawValue
        case "accent": return D.accent.rawValue
        case "restTimerEnabled": return D.restTimerEnabled
        case "restSeconds": return D.restSeconds
        case "warmupRestPercent": return D.warmupRestPercent
        case "progressionEnabled": return D.progressionEnabled
        case "repRangeMin": return D.repRangeMin
        case "repRangeMax": return D.repRangeMax
        case "plateCalculatorEnabled": return D.plateCalculatorEnabled
        case "availablePlates": return D.availablePlates
        case "tutorialDone": return D.tutorialDone
        case "tourSeen": return D.tourSeen
        case "machineTipsSeen": return D.machineTipsSeen
        case "weeklyGoal": return D.weeklyGoal
        case "language": return D.language
        case "activeProgram": return D.activeProgram
        case "rpeEnabled": return D.rpeEnabled
        case "previousFrom": return D.previousFrom
        case "supersetScroll": return D.supersetScroll
        case "weekStart": return D.weekStart.rawValue
        case "sex": return D.sex
        case "birthYear": return D.birthYear
        case "height": return D.height
        case "heardFrom": return D.heardFrom
        case "welcomeLetterClosed": return D.welcomeLetterClosed
        case "photosOnAccount": return D.photosOnAccount
        case "lengthUnit": return D.lengthUnit.rawValue
        case "warmupSteps": return D.warmupSteps.map { ["percent": $0.percent, "reps": $0.reps] }
        case "bars": return D.bars.map { ["id": $0.id, "name": $0.name, "weight": $0.weight] as [String: Any] }
        case "keepAwake": return D.keepAwake
        case "warmupInStats": return D.warmupInStats
        case "timerVolume": return D.timerVolume
        case "checkVolume": return D.checkVolume
        case "recordVolume": return D.recordVolume
        case "defaultVisibility": return D.defaultVisibility
        case "mutedFriends": return D.mutedFriends
        case "coach": return coachJSON(D.coach)
        case "excludedExercises": return D.excludedExercises
        default: return NSNull()
        }
    }

    nonisolated private static func coachJSON(_ c: Coach.Setting?) -> Any {
        guard let c else { return NSNull() }
        var o = ["program": c.program, "level": c.level.rawValue, "goal": c.goal.rawValue, "equipment": c.equipment, "days": c.days, "minutes": c.minutes,
                 "focus": c.focus, "deload": c.deload, "startedAt": PeakDates.string(c.startedAt)] as [String: Any]
        if let cardio = c.cardio { o["cardio"] = cardio.rawValue }
        return o
    }

    /// Come `cleanCoach` in common/docs.ts: tutti i campi giusti, altrimenti si scarta.
    private static func parseCoach(_ d: [String: Any]) -> Coach.Setting? {
        guard let program = (d["program"] as? String).flatMap(UUID.init(uuidString:)), let level = (d["level"] as? String).flatMap(Coach.Level.init(rawValue:)),
              let goal = (d["goal"] as? String).flatMap(Coach.Goal.init(rawValue:)), let equipment = d["equipment"] as? [String], equipment.allSatisfy(Equipment.all.contains),
              let days = (d["days"] as? NSNumber)?.intValue, Coach.dayRange.contains(days), let minutes = (d["minutes"] as? NSNumber)?.intValue, Coach.minuteRange.contains(minutes),
              let focus = d["focus"] as? [String], focus.count <= Coach.maxFocus, focus.allSatisfy({ MuscleId(rawValue: $0) != nil }), let deload = d["deload"] as? Bool,
              let startedAt = (d["startedAt"] as? String).flatMap(PeakDates.date) else { return nil }
        var cardio: Coach.Cardio?
        if let raw = d["cardio"] { guard let c = (raw as? String).flatMap(Coach.Cardio.init(rawValue:)) else { return nil }; cardio = c }
        return Coach.Setting(program: program.uuidString, level: level, goal: goal, equipment: equipment, days: days, minutes: minutes, focus: focus, deload: deload, startedAt: startedAt, cardio: cardio)
    }

    /// L'hash del documento `setting:<name>` col valore di base: se l'impostazione locale lo ha uguale, è ancora intatta.
    nonisolated static func defaultSettingHash(_ name: String) -> String? {
        guard settingKeys.contains(name) else { return nil }
        return hash(["value": settingDefault(name)])
    }

    private static func applySetting(_ name: String, _ value: Any?, to settings: AppSettings) -> Bool {
        func number(_ lo: Double, _ hi: Double) -> Double? {
            (value as? NSNumber).map(\.doubleValue).flatMap { $0 >= lo && $0 <= hi ? $0 : nil }
        }
        switch name {
        case "unit": guard let raw = value as? String, let v = WeightUnit(rawValue: raw) else { return false }; settings.unit = v
        case "accent": guard let raw = value as? String, let v = AccentPalette(rawValue: raw) else { return false }; settings.accent = v
        case "restTimerEnabled": guard let v = value as? Bool else { return false }; settings.restTimerEnabled = v
        case "restSeconds": guard let v = number(15, 600) else { return false }; settings.restSeconds = Int(v)
        case "warmupRestPercent": guard let v = number(0, 100) else { return false }; settings.warmupRestPercent = Int(v)
        case "progressionEnabled": guard let v = value as? Bool else { return false }; settings.progressionEnabled = v
        case "repRangeMin": guard let v = number(1, 30) else { return false }; settings.repRangeMin = Int(v)
        case "repRangeMax": guard let v = number(1, 30) else { return false }; settings.repRangeMax = Int(v)
        case "plateCalculatorEnabled": guard let v = value as? Bool else { return false }; settings.plateCalculatorEnabled = v
        case "barWeight": guard let v = number(0, 100) else { return false }; settings.barWeight = v
        case "tutorialDone": guard let v = value as? Bool else { return false }; settings.tutorialDone = v
        case "tourSeen": guard let v = number(1, 10) else { return false }; settings.tourSeen = Int(v)
        case "machineTipsSeen": guard let v = value as? Bool else { return false }; settings.machineTipsSeen = v
        case "weeklyGoal": guard let v = number(0, 7) else { return false }; settings.weeklyGoal = Int(v)
        case "language": guard let v = value as? String, ["", "it", "en", "es"].contains(v) else { return false }; settings.language = v
        case "activeProgram": guard let v = value as? String, v.isEmpty || UUID(uuidString: v) != nil else { return false }; settings.activeProgram = v.uppercased()
        case "rpeEnabled": guard let v = value as? Bool else { return false }; settings.rpeEnabled = v
        case "previousFrom": guard let v = value as? String, ["any", "template"].contains(v) else { return false }; settings.previousFrom = v
        case "supersetScroll": guard let v = value as? Bool else { return false }; settings.supersetScroll = v
        case "weekStart": guard let raw = value as? String, let v = Statistics.WeekStart(rawValue: raw) else { return false }; settings.weekStart = v
        case "sex": guard let v = value as? String, ["", "m", "f"].contains(v) else { return false }; settings.sex = v
        case "birthYear": guard let v = number(0, 2025), v == 0 || v >= 1900 else { return false }; settings.birthYear = Int(v)
        case "height": guard let v = number(0, Double(ProfileFacts.heightRange.upperBound)), v == v.rounded(), v == 0 || ProfileFacts.heightRange.contains(Int(v)) else { return false }; settings.height = Int(v)
        case "heardFrom": guard let v = value as? String, v.isEmpty || ProfileFacts.heardFrom.contains(v) else { return false }; settings.heardFrom = v
        case "welcomeLetterClosed": guard let v = value as? Bool else { return false }; settings.welcomeLetterClosed = v
        case "photosOnAccount": guard let v = value as? Bool else { return false }; settings.photosOnAccount = v
        case "lengthUnit": guard let raw = value as? String, let v = Measurements.LengthUnit(rawValue: raw) else { return false }; settings.lengthUnit = v
        case "availablePlates":
            guard let list = value as? [NSNumber] else { return false }
            settings.availablePlates = list.map(\.doubleValue)
        case "keepAwake": guard let v = value as? Bool else { return false }; settings.keepAwake = v
        case "warmupInStats": guard let v = value as? Bool else { return false }; settings.warmupInStats = v
        case "timerVolume": guard let v = number(0, 100), v == v.rounded() else { return false }; settings.timerVolume = Int(v)
        case "checkVolume": guard let v = number(0, 100), v == v.rounded() else { return false }; settings.checkVolume = Int(v)
        case "recordVolume": guard let v = number(0, 100), v == v.rounded() else { return false }; settings.recordVolume = Int(v)
        case "defaultVisibility": guard let v = value as? String, ["", "me", "friends"].contains(v) else { return false }; settings.defaultVisibility = v
        case "mutedFriends": guard let v = value as? [String], v.count <= 500 else { return false }; settings.mutedFriends = v
        case "excludedExercises": guard let v = value as? [String], v.count <= 300 else { return false }; settings.excludedExercises = v
        case "coach":
            if value == nil || value is NSNull { settings.coach = nil; return true }
            guard let d = value as? [String: Any], let c = parseCoach(d) else { return false }
            settings.coach = c
        case "warmupSteps":
            // come `cleanSetting`: al massimo 8 passi, percentuale 0...100 e ripetizioni 1...50, interi; altrimenti si scarta tutto
            guard let list = value as? [[String: Any]], list.count <= Warmup.maxSteps else { return false }
            var steps: [Warmup.Setting] = []
            for d in list {
                guard let p = (d["percent"] as? NSNumber)?.doubleValue, let r = (d["reps"] as? NSNumber)?.doubleValue,
                      p == p.rounded(), r == r.rounded(), (0...100).contains(p), (1...50).contains(r) else { return false }
                steps.append(Warmup.Setting(percent: Int(p), reps: Int(r)))
            }
            settings.warmupSteps = steps
        case "bars":
            // come `cleanSetting`: al massimo 12, id unici, nome 1...30 non vuoto, peso 0...200
            guard let list = value as? [[String: Any]], list.count <= AppSettings.maxBars else { return false }
            var bars: [AppSettings.CustomBar] = []
            for d in list {
                guard let id = d["id"] as? String, (1...64).contains(id.count), let name = d["name"] as? String, name.count <= 30,
                      !name.trimmingCharacters(in: .whitespaces).isEmpty, let w = (d["weight"] as? NSNumber)?.doubleValue, (0...200).contains(w),
                      !bars.contains(where: { $0.id == id }) else { return false }
                bars.append(.init(id: id, name: name, weight: w))
            }
            settings.bars = bars
        default: return false
        }
        return true
    }

    // MARK: - Codifica

    /// Le impostazioni: poche e economiche, restano sul main.
    static func settingDocs(_ settings: AppSettings) -> Encoded {
        var out: Encoded = [:]
        for name in settingKeys {
            out["setting:\(name)"] = ["value": settingValue(name, settings)]
        }
        return out
    }

    /// Tutto il resto, da un contesto qualunque (anche creato fuori dal main: la sincronizzazione lo fa per
    /// non bloccare l'interfaccia). `photoSha` dà lo sha256 della foto di un macchinario.
    /// `onAccount(sha)`: la foto dei progressi è già sull'account (solo allora il suo sha entra nel documento: di base non esce
    /// dall'iPhone); `localPhoto(sha)` è chiamata per ogni foto dei progressi che resta solo qui (la sincronizzazione la carica se serve),
    /// `workoutPhoto(sha)` per ogni foto di un allenamento (salgono sempre, come quelle dei macchinari).
    nonisolated static func encodeModels(context: ModelContext, photoSha: (Exercise) -> String,
                                         onAccount: (String) -> Bool = { _ in false }, localPhoto: (String) -> Void = { _ in },
                                         workoutPhoto: (String) -> Void = { _ in }) throws -> Encoded {
        var out: Encoded = [:]

        for exercise in try context.fetch(FetchDescriptor<Exercise>()) {
            out[key("exercise", exercise.uuid)] = [
                "name": exercise.name,
                "muscleGroup": exercise.muscleGroupRaw,
                "notes": exercise.notes,
                "incrementStep": exercise.incrementStep,
                "sortIndex": exercise.sortIndex,
                "isArchived": exercise.isArchived,
                "createdAt": PeakDates.string(exercise.createdAt),
                "glyph": exercise.glyphRaw,
                "photo": photoSha(exercise),
                "photoOffset": exercise.photoOffset,
                "isUnilateral": exercise.isUnilateral,
                "restSeconds": exercise.restSeconds,
                "catalog": exercise.catalogID,
                "hidden": exercise.isHidden,
                "muscles": exercise.muscleIDs.map(\.rawValue),
                "view": exercise.viewRaw,
                "custom": exercise.isCustom,
                "barWeight": exercise.barWeight,
                "weightDisplay": exercise.weightDisplay,
                "plateLoaded": exercise.plateLoaded,
                "perSide": exercise.perSide
            ]
            // solo se scelto: assente = di base, e un client vecchio non lo cancella (KEEP_IF_ABSENT)
            if let limbs = exercise.limbsRaw { out[key("exercise", exercise.uuid)]?["limbs"] = limbs }
            // dalla fase 0, come `limbs`: assente = peso x ripetizioni. Non si scrive mai il valore di base: l'hash dei documenti di prima non cambia
            if let measure = exercise.measure.stored { out[key("exercise", exercise.uuid)]?["measure"] = measure }
            // fase 1: solo se acceso «timer spento» (assente = acceso)
            if exercise.restOff == true { out[key("exercise", exercise.uuid)]?["restOff"] = true }
            // formato 3: l'unità solo di questo esercizio e l'attrezzo (solo per i personalizzati), assenti = di base
            if let unit = exercise.unitRaw, WeightUnit(rawValue: unit) != nil { out[key("exercise", exercise.uuid)]?["unit"] = unit }
            if let equipment = exercise.equipmentRaw, exercise.catalogID.isEmpty, Equipment.all.contains(equipment) { out[key("exercise", exercise.uuid)]?["equipment"] = equipment }
            // solo i massimali inseriti a mano: gli altri si ricalcolano dalle serie
            for record in exercise.recordList where !record.isEstimated {
                out[key("record", record.uuid)] = [
                    "exercise": exercise.uuid.uuidString,
                    "date": PeakDates.string(record.date),
                    "weight": record.weight,
                    "reps": record.reps,
                    "note": record.note,
                    "singleArm": record.singleArm
                ]
            }
        }

        for workout in try context.fetch(FetchDescriptor<Workout>()) {
            out[key("workout", workout.uuid)] = [
                "date": PeakDates.string(workout.date),
                "endedAt": workout.endedAt.map(PeakDates.string) ?? NSNull(),
                "note": workout.note,
                "name": workout.name,
                "focus": workout.focusRaw,
                "template": workout.templateRaw,
                "plan": TemplateItems.json(workout.plan)
            ]
            // formato 3: tutti assenti quando hanno il valore di base (nessuna pausa, nessuna foto, solo tu)
            if let paused = workout.paused, paused > 0 { out[key("workout", workout.uuid)]?["paused"] = min(WorkoutTime.maxPaused, paused) }
            if let at = workout.pausedAt { out[key("workout", workout.uuid)]?["pausedAt"] = PeakDates.string(at) }
            if !workout.photoShas.isEmpty {
                out[key("workout", workout.uuid)]?["photos"] = workout.photoShas
                workout.photoShas.forEach(workoutPhoto)
            }
            if workout.visibilityRaw == "friends" { out[key("workout", workout.uuid)]?["visibility"] = "friends" }
            for set in workout.setList {
                out[key("set", set.uuid)] = [
                    "workout": workout.uuid.uuidString,
                    "exercise": set.exercise?.uuid.uuidString ?? NSNull(),
                    "weight": set.weight,
                    "reps": set.reps,
                    "rpe": set.rpe ?? NSNull(),
                    "isWarmup": set.isWarmup,
                    "order": set.order,
                    "createdAt": PeakDates.string(set.createdAt),
                    "noRecord": set.excludedFromRecords,
                    "singleArm": set.singleArm
                ]
                // dalla fase 0, tutti assenti per una serie normale: lo stesso vale per i documenti di prima
                if set.type != .normal { out[key("set", set.uuid)]?["type"] = set.type.rawValue }
                if let seconds = set.seconds { out[key("set", set.uuid)]?["seconds"] = seconds }
                if let distance = set.distance { out[key("set", set.uuid)]?["distance"] = distance }
            }
        }

        for template in try context.fetch(FetchDescriptor<WorkoutTemplate>()) {
            out[key("template", template.uuid)] = [
                "name": template.name,
                "items": TemplateItems.json(template.items),
                "sortIndex": template.sortIndex,
                "createdAt": PeakDates.string(template.createdAt),
                "hidden": template.isHidden,
                "icon": template.iconRaw,
                "program": template.programRaw,
                "weekday": template.weekday
            ]
        }

        for program in try context.fetch(FetchDescriptor<WorkoutProgram>()) {
            out[key("program", program.uuid)] = [
                "name": program.name,
                "sortIndex": program.sortIndex,
                "createdAt": PeakDates.string(program.createdAt),
                "useDays": program.useDays
            ]
        }

        for entry in try context.fetch(FetchDescriptor<BodyWeightEntry>()) {
            out[key("bodyweight", entry.uuid)] = [
                "date": PeakDates.string(entry.date),
                "weight": entry.weight,
                "fromHealth": entry.fromHealth
            ]
        }

        // Misure (fase 5): campi vuoti assenti, come sul web. Una voce vuota non è un documento valido e non parte.
        for m in try context.fetch(FetchDescriptor<BodyMeasurement>()) {
            let photo: String? = m.photoSha.isEmpty ? nil : (onAccount(m.photoSha) ? m.photoSha : nil)
            if !m.photoSha.isEmpty, photo == nil { localPhoto(m.photoSha) }
            // una voce con la sola foto che resta sul telefono non ha nulla da dire al server (e lui la scarterebbe)
            guard Measurements.hasContent(values: m.values, photo: photo, note: m.note) else { continue }
            var doc: [String: Any] = ["date": PeakDates.string(m.date)]
            for (field, value) in m.values { doc[field] = value }
            if !m.note.isEmpty { doc["note"] = String(m.note.prefix(500)) }
            if let photo { doc["photo"] = photo }
            out[key("measurement", m.uuid)] = doc
        }
        return out
    }

    /// Impostazioni e modelli insieme, sul contesto principale: per ciò che si è appena applicato.
    static func encodeAll(context: ModelContext, settings: AppSettings, photoSha: (Exercise) -> String, onAccount: (String) -> Bool) throws -> Encoded {
        try settingDocs(settings).merging(encodeModels(context: context, photoSha: photoSha, onAccount: onAccount)) { first, _ in first }
    }

    /// Il JSON del documento, a chiavi ordinate: lo stesso contenuto dà sempre gli stessi byte.
    nonisolated static func bytes(_ data: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: data, options: [.sortedKeys])) ?? Data()
    }

    /// Hash del contenuto (sha256 di `bytes`): lo stesso contenuto dà sempre lo stesso hash.
    nonisolated static func hash(_ data: [String: Any]) -> String { PeakAPI.sha256(bytes(data)) }

    /// Gli sha256 validi di un elenco di foto (64 cifre esadecimali minuscole, senza doppioni, al massimo 3), come `parseDoc`.
    nonisolated static func validPhotos(_ list: [String]) -> [String] {
        var out: [String] = []
        for p in list where p.count == 64 && p.allSatisfy({ "0123456789abcdef".contains($0) }) && !out.contains(p) { out.append(p) }
        return Array(out.prefix(3))
    }

    // MARK: - Prima sincronizzazione dopo l'aggiornamento

    /// Il documento del server porta dei campi della fase 0 (tipo, durata e distanza di una serie, tipo di esercizio, serie
    /// previste, recupero, nota e superset di una riga)? Un documento senza non ha nulla da recuperare.
    nonisolated static func hasNewFields(_ doc: WireDoc) -> Bool {
        guard !doc.deleted, let d = doc.data else { return false }
        switch doc.kind {
        case "set": return d["type"] != nil || d["seconds"] != nil || d["distance"] != nil
        case "exercise": return d["measure"] != nil || d["restOff"] != nil || d["unit"] != nil || d["equipment"] != nil
        case "workout": return TemplateItems.hasNewFields(d["plan"]) || d["paused"] != nil || d["pausedAt"] != nil || d["photos"] != nil || d["visibility"] != nil
        case "template": return TemplateItems.hasNewFields(d["items"])
        default: return false
        }
    }

    /// Riprende dal server i soli campi nuovi, senza toccare il resto: per i documenti modificati qui dopo l'ultima
    /// sincronizzazione, che l'app di prima non sapeva scrivere interi. Un campo già valorizzato in locale è una modifica
    /// locale e resta. Non salva e non ricalcola i record.
    static func mergeNewFields(_ docs: [WireDoc], context: ModelContext) throws {
        func index<T: PersistentModel>(_ type: T.Type, _ uuid: KeyPath<T, UUID>) throws -> [UUID: T] {
            Dictionary(try context.fetch(FetchDescriptor<T>()).map { ($0[keyPath: uuid], $0) }, uniquingKeysWith: { first, _ in first })
        }
        let wanted = Set(docs.map(\.kind))
        let exercises = wanted.contains("exercise") ? try index(Exercise.self, \.uuid) : [:]
        let sets = wanted.contains("set") ? try index(WorkoutSet.self, \.uuid) : [:]
        let workouts = wanted.contains("workout") ? try index(Workout.self, \.uuid) : [:]
        let templates = wanted.contains("template") ? try index(WorkoutTemplate.self, \.uuid) : [:]
        for doc in docs {
            guard let uuid = UUID(uuidString: doc.uuid), let d = doc.data else { continue }
            switch doc.kind {
            case "exercise":
                if let e = exercises[uuid] {
                    if e.measureRaw == nil { e.measure = Measure(raw: d["measure"] as? String) }
                    if e.restOff == nil, d["restOff"] as? Bool == true { e.restOff = true }
                    if e.unitRaw == nil, let u = d["unit"] as? String, WeightUnit(rawValue: u) != nil { e.unitRaw = u }
                    if e.equipmentRaw == nil, let q = d["equipment"] as? String, e.catalogID.isEmpty, Equipment.all.contains(q) { e.equipmentRaw = q }
                }
            case "set":
                guard let s = sets[uuid] else { break }
                if s.typeRaw.isEmpty { s.type = SetType(raw: d["type"] as? String ?? "") }
                if s.seconds == nil { s.seconds = (d["seconds"] as? NSNumber)?.intValue }
                if s.distance == nil { s.distance = (d["distance"] as? NSNumber)?.doubleValue }
            case "workout":
                if let w = workouts[uuid] {
                    let merged = Plan.fillingNewFields(w.plan, from: TemplateItems.parse(d["plan"]))
                    if merged != w.plan { w.plan = merged }
                    if w.paused == nil, let p = (d["paused"] as? NSNumber)?.intValue, p > 0 { w.paused = min(WorkoutTime.maxPaused, p) }
                    if w.pausedAt == nil, let t = (d["pausedAt"] as? String).flatMap(PeakDates.date) { w.pausedAt = t }
                    if w.photosRaw == nil, let list = d["photos"] as? [String] { w.photoShas = validPhotos(list) }
                    if w.visibilityRaw == nil, d["visibility"] as? String == "friends" { w.visibilityRaw = "friends" }
                }
            case "template":
                if let t = templates[uuid] {
                    let merged = Plan.fillingNewFields(t.items, from: TemplateItems.parse(d["items"]))
                    if merged != t.items { t.items = merged }
                }
            default: break
            }
        }
    }

    // MARK: - Applicazione

    struct Applied {
        var upserted: Set<String> = []
        var deleted: Set<String> = []
        /// Documenti che non si possono applicare (il genitore non c'è): si ricordano, ma non si cancellano mai.
        var skipped: Set<String> = []
    }

    /// Applica i documenti arrivati dal server ai modelli, in una volta sola. `photos` ha i byte
    /// delle foto già scaricate (per sha256). Non salva e non ricalcola i record: lo fa il chiamante.
    /// `onAccount(sha)`: la foto dei progressi è sull'account; una voce che arriva senza foto non cancella il legame con quella che
    /// resta solo sul telefono (`Measurements.photoAfterPull`).
    static func apply(_ docs: [WireDoc], context: ModelContext, settings: AppSettings, photos: [String: Data],
                      onAccount: (String) -> Bool = { _ in true }) throws -> Applied {
        var result = Applied()

        func index<T: PersistentModel>(_ type: T.Type, _ uuid: KeyPath<T, UUID>) throws -> [UUID: T] {
            Dictionary(try context.fetch(FetchDescriptor<T>()).map { ($0[keyPath: uuid], $0) }, uniquingKeysWith: { first, _ in first })
        }
        var exercises = try index(Exercise.self, \.uuid)
        var workouts = try index(Workout.self, \.uuid)
        var templates = try index(WorkoutTemplate.self, \.uuid)
        var programs = try index(WorkoutProgram.self, \.uuid)
        var records = try index(MaxRecord.self, \.uuid)
        var sets = try index(WorkoutSet.self, \.uuid)
        var weights = try index(BodyWeightEntry.self, \.uuid)
        var measurements = try index(BodyMeasurement.self, \.uuid)

        func text(_ d: [String: Any], _ k: String) -> String? { d[k] as? String }
        func number(_ d: [String: Any], _ k: String) -> Double? { (d[k] as? NSNumber)?.doubleValue }
        func integer(_ d: [String: Any], _ k: String) -> Int? { (d[k] as? NSNumber)?.intValue }
        func flag(_ d: [String: Any], _ k: String) -> Bool { (d[k] as? Bool) ?? false }
        func date(_ d: [String: Any], _ k: String) -> Date? { text(d, k).flatMap(PeakDates.date) }

        let ordered = docs.sorted { (applyOrder.firstIndex(of: $0.kind) ?? 99) < (applyOrder.firstIndex(of: $1.kind) ?? 99) }
        for doc in ordered {
            let uuid = UUID(uuidString: doc.uuid)
            let key = doc.key

            if doc.deleted {
                if let uuid {
                    switch doc.kind {
                    case "exercise": if let m = exercises.removeValue(forKey: uuid) { context.delete(m) }
                    case "workout": if let m = workouts.removeValue(forKey: uuid) { context.delete(m) }
                    case "template": if let m = templates.removeValue(forKey: uuid) { context.delete(m) }
                    case "program": if let m = programs.removeValue(forKey: uuid) { context.delete(m) }
                    case "record": if let m = records.removeValue(forKey: uuid) { context.delete(m) }
                    case "set": if let m = sets.removeValue(forKey: uuid) { context.delete(m) }
                    case "bodyweight": if let m = weights.removeValue(forKey: uuid) { context.delete(m) }
                    case "measurement":
                        if let m = measurements.removeValue(forKey: uuid) {
                            // il file della foto va via solo se nessun'altra voce lo richiama
                            let sha = m.photoSha
                            context.delete(m)
                            if !sha.isEmpty, !measurements.values.contains(where: { $0.photoSha == sha }), !workouts.values.contains(where: { $0.photoShas.contains(sha) }) { ProgressPhotos.remove(sha) }
                        }
                    default: break
                    }
                }
                result.deleted.insert(key)
                continue
            }
            guard let d = doc.data else { result.skipped.insert(key); continue }

            switch doc.kind {
            case "setting":
                if applySetting(doc.uuid, d["value"], to: settings) { result.upserted.insert(key) } else { result.skipped.insert(key) }

            case "exercise":
                guard let uuid, let name = text(d, "name"), let created = date(d, "createdAt") else { result.skipped.insert(key); continue }
                let exercise = exercises[uuid] ?? {
                    let e = Exercise(name: name, muscleGroup: .petto)
                    e.uuid = uuid
                    context.insert(e)
                    exercises[uuid] = e
                    return e
                }()
                exercise.name = name
                exercise.muscleGroupRaw = MuscleGroup(rawValue: text(d, "muscleGroup") ?? "")?.rawValue ?? MuscleGroup.petto.rawValue
                exercise.notes = text(d, "notes") ?? ""
                exercise.incrementStep = number(d, "incrementStep") ?? 2.5
                exercise.sortIndex = integer(d, "sortIndex") ?? 0
                exercise.isArchived = flag(d, "isArchived")
                exercise.createdAt = created
                exercise.glyphRaw = MachineGlyph(rawValue: text(d, "glyph") ?? "")?.rawValue ?? ""
                exercise.photoOffset = number(d, "photoOffset") ?? 0
                exercise.isUnilateral = flag(d, "isUnilateral")
                exercise.restSeconds = integer(d, "restSeconds") ?? 0
                exercise.catalogID = text(d, "catalog") ?? ""
                exercise.isHidden = flag(d, "hidden")
                // i campi dei muscoli: un server vecchio non li manda, e allora restano quelli che ci sono
                if let muscles = d["muscles"] as? [String] { exercise.musclesRaw = muscles.joined(separator: ",") }
                if let view = text(d, "view") { exercise.viewRaw = view }
                if let custom = d["custom"] as? Bool { exercise.isCustom = custom }
                if let bar = number(d, "barWeight") { exercise.barWeight = bar }
                if let wd = text(d, "weightDisplay"), ["absolute", "relative"].contains(wd) { exercise.weightDisplay = wd }
                if let plate = d["plateLoaded"] as? Bool { exercise.plateLoaded = plate }
                if let side = d["perSide"] as? Bool { exercise.perSide = side }
                if let l = text(d, "limbs"), Limbs(rawValue: l) != nil { exercise.limbsRaw = l }
                // un documento senza `measure` vuol dire peso x ripetizioni (il server di prima della fase 0 non lo conosce, ma si rilascia per primo)
                exercise.measure = Measure(raw: text(d, "measure"))
                exercise.restOff = d["restOff"] as? Bool == true ? true : nil
                // formato 3: assenti = di base (un client che dichiara il formato 3 li manda sempre quando valgono)
                exercise.unitRaw = text(d, "unit").flatMap { WeightUnit(rawValue: $0) != nil ? $0 : nil }
                exercise.equipmentRaw = text(d, "equipment").flatMap { Equipment.all.contains($0) && exercise.catalogID.isEmpty ? $0 : nil }
                let sha = text(d, "photo") ?? ""
                if sha.isEmpty { exercise.photo = nil }
                else if let bytes = photos[sha] { exercise.photo = bytes }
                result.upserted.insert(key)

            case "workout":
                guard let uuid, let start = date(d, "date") else { result.skipped.insert(key); continue }
                let workout = workouts[uuid] ?? {
                    let w = Workout(date: start)
                    w.uuid = uuid
                    context.insert(w)
                    workouts[uuid] = w
                    return w
                }()
                workout.date = start
                workout.endedAt = date(d, "endedAt")
                workout.note = text(d, "note") ?? ""
                workout.name = text(d, "name") ?? ""
                workout.focusRaw = text(d, "focus") ?? ""
                workout.templateRaw = text(d, "template") ?? ""
                workout.plan = TemplateItems.parse(d["plan"])
                // formato 3: assenti = di base (nessuna pausa, nessuna foto, solo tu)
                workout.paused = integer(d, "paused").flatMap { $0 > 0 ? min(WorkoutTime.maxPaused, $0) : nil }
                workout.pausedAt = date(d, "pausedAt")
                workout.photoShas = validPhotos(d["photos"] as? [String] ?? [])
                workout.visibilityRaw = text(d, "visibility") == "friends" ? "friends" : nil
                for sha in workout.photoShas { if let bytes = photos[sha] { ProgressPhotos.write(bytes) } }
                result.upserted.insert(key)

            case "template":
                guard let uuid, let name = text(d, "name"), let created = date(d, "createdAt") else { result.skipped.insert(key); continue }
                let template = templates[uuid] ?? {
                    let t = WorkoutTemplate(name: name)
                    t.uuid = uuid
                    context.insert(t)
                    templates[uuid] = t
                    return t
                }()
                template.name = name
                template.items = TemplateItems.parse(d["items"])
                template.sortIndex = integer(d, "sortIndex") ?? 0
                template.createdAt = created
                template.isHidden = flag(d, "hidden")
                template.iconRaw = text(d, "icon") ?? ""
                template.programRaw = text(d, "program")?.uppercased() ?? ""
                template.weekday = integer(d, "weekday") ?? -1
                result.upserted.insert(key)

            case "program":
                guard let uuid, let name = text(d, "name"), let created = date(d, "createdAt") else { result.skipped.insert(key); continue }
                let program = programs[uuid] ?? {
                    let p = WorkoutProgram(name: name)
                    p.uuid = uuid
                    context.insert(p)
                    programs[uuid] = p
                    return p
                }()
                program.name = name
                program.sortIndex = integer(d, "sortIndex") ?? 0
                program.createdAt = created
                program.useDays = flag(d, "useDays")
                result.upserted.insert(key)

            case "record":
                guard let uuid, let when = date(d, "date"), let weight = number(d, "weight"), let reps = integer(d, "reps"),
                      let exUUID = text(d, "exercise").flatMap(UUID.init(uuidString:)), let exercise = exercises[exUUID] else {
                    result.skipped.insert(key); continue
                }
                let record = records[uuid] ?? {
                    let r = MaxRecord(weight: weight, reps: reps, date: when)
                    r.uuid = uuid
                    context.insert(r)
                    records[uuid] = r
                    return r
                }()
                record.weight = weight
                record.reps = reps
                record.date = when
                record.isEstimated = false
                record.note = text(d, "note") ?? ""
                record.singleArm = flag(d, "singleArm")
                if record.exercise !== exercise { record.exercise = exercise }
                result.upserted.insert(key)

            case "set":
                guard let uuid, let created = date(d, "createdAt"), let weight = number(d, "weight"), let reps = integer(d, "reps"),
                      let wkUUID = text(d, "workout").flatMap(UUID.init(uuidString:)), let workout = workouts[wkUUID] else {
                    result.skipped.insert(key); continue
                }
                let set = sets[uuid] ?? {
                    let s = WorkoutSet(weight: weight, reps: reps)
                    s.uuid = uuid
                    context.insert(s)
                    sets[uuid] = s
                    return s
                }()
                set.weight = weight
                set.reps = reps
                set.rpe = number(d, "rpe")
                set.isWarmup = flag(d, "isWarmup")
                set.order = integer(d, "order") ?? 0
                set.createdAt = created
                set.excludedFromRecords = flag(d, "noRecord")
                set.singleArm = flag(d, "singleArm")
                // assenti = valore di base (serie normale, né durata né distanza)
                set.type = SetType(raw: text(d, "type") ?? "")
                set.seconds = integer(d, "seconds")
                set.distance = number(d, "distance")
                if set.workout !== workout { set.workout = workout }
                let exercise = text(d, "exercise").flatMap(UUID.init(uuidString:)).flatMap { exercises[$0] }
                if set.exercise !== exercise { set.exercise = exercise }
                result.upserted.insert(key)

            case "bodyweight":
                guard let uuid, let when = date(d, "date"), let weight = number(d, "weight") else { result.skipped.insert(key); continue }
                let entry = weights[uuid] ?? {
                    let b = BodyWeightEntry(weight: weight, date: when)
                    b.uuid = uuid
                    context.insert(b)
                    weights[uuid] = b
                    return b
                }()
                entry.weight = weight
                entry.date = when
                entry.fromHealth = flag(d, "fromHealth")
                result.upserted.insert(key)

            case "measurement":
                guard let uuid, let when = date(d, "date") else { result.skipped.insert(key); continue }
                let entry = measurements[uuid] ?? {
                    let m = BodyMeasurement(date: when)
                    m.uuid = uuid
                    context.insert(m)
                    measurements[uuid] = m
                    return m
                }()
                entry.date = when
                // `formato` 2: un campo assente è un campo vuoto
                for field in Measurements.valueFields { entry[field] = number(d, field) }
                entry.note = text(d, "note") ?? ""
                let incoming = text(d, "photo")
                if let sha = incoming, let bytes = photos[sha] { ProgressPhotos.write(bytes) }
                entry.photoSha = Measurements.photoAfterPull(incoming: incoming, local: entry.photoSha, onAccount: onAccount) ?? ""
                result.upserted.insert(key)

            default:
                result.skipped.insert(key)
            }
        }
        return result
    }
}
