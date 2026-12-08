import Foundation
import SwiftData

enum RestoreMode {
    /// Cancella tutto e riparte dal file.
    case replace
    /// Aggiunge solo ciò che non è già presente (confronto per uuid).
    case merge
}

enum BackupError: LocalizedError {
    case invalidFile
    case unsupportedVersion(Int)
    case workoutInProgress

    var errorDescription: String? {
        switch self {
        case .invalidFile:
            return "Il file non è un backup di Massimali valido."
        case .unsupportedVersion(let version):
            return "Backup in versione \(version): serve una versione più recente dell'app."
        case .workoutInProgress:
            return "Termina l'allenamento in corso prima di importare."
        }
    }
}

/// Export, import e backup automatico dei dati.
///
/// Con la firma gratuita l'app va rilanciata da Xcode ogni 7 giorni: i dati sopravvivono
/// finché l'app non viene disinstallata. Il backup automatico in `Documents` (visibile
/// nell'app File grazie a `UIFileSharingEnabled`) è la rete di sicurezza.
private extension Array {
    /// Un elenco vuoto non si scrive nel backup: assente = di base.
    var nilIfEmpty: [Element]? { isEmpty ? nil : self }
}

enum BackupService {

    static let autoBackupFilename = "backup-latest.json"

    // MARK: - Codifica

    /// Date ISO 8601 a **secondi interi**, come le scrive e le legge il server di Peak: i
    /// millisecondi non servono a niente e un confronto fra due dispositivi non deve dipendere da loro.
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(PeakDates.string(date))
        }
        return encoder
    }

    /// Legge anche le date con i millisecondi (un file passato dal sito o da un altro programma).
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            guard let date = PeakDates.date(text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "data non valida: \(text)"))
            }
            return date
        }
        return decoder
    }

    // MARK: - Snapshot

    /// `includeProgressPhotos`: le foto dei progressi nel file. Un file che resta sul telefono o va all'utente le ha sempre; quello
    /// che parte per il server solo con `photosOnAccount` acceso.
    static func snapshot(context: ModelContext, includeProgressPhotos: Bool = true) throws -> BackupFile {
        let exercises = try context.fetch(
            FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.sortIndex)])
        )
        let workouts = try context.fetch(
            FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.date)])
        )
        let weights = try context.fetch(
            FetchDescriptor<BodyWeightEntry>(sortBy: [SortDescriptor(\.date)])
        )
        let templates = try context.fetch(
            FetchDescriptor<WorkoutTemplate>(sortBy: [SortDescriptor(\.sortIndex)])
        )
        let programs = try context.fetch(
            FetchDescriptor<WorkoutProgram>(sortBy: [SortDescriptor(\.sortIndex)])
        )
        // una voce che senza la foto resterebbe vuota non è un documento valido per il server: non entra nel file
        let measurements: [MeasurementDTO] = try context.fetch(FetchDescriptor<BodyMeasurement>()).sorted(by: { $0.date < $1.date }).compactMap { m in
            let photo = includeProgressPhotos ? ProgressPhotos.data(m.photoSha)?.base64EncodedString() : nil
            guard Measurements.hasContent(values: m.values, photo: photo, note: m.note) else { return nil }
            return MeasurementDTO(uuid: m.uuid, date: m.date, values: m.values, note: m.note.isEmpty ? nil : String(m.note.prefix(500)), photo: photo)
        }
        let liveExercises = Set(exercises.map(\.uuid))
        func dtos(_ items: [TemplateItem]) -> [TemplateItemDTO] {
            items.filter { liveExercises.contains($0.exercise) }.map(TemplateItemDTO.init)
        }

        return BackupFile(
            version: BackupFile.currentVersion,
            exportedAt: Date(),
            exercises: exercises.map { exercise in
                ExerciseDTO(
                    uuid: exercise.uuid,
                    name: exercise.name,
                    muscleGroup: exercise.muscleGroupRaw,
                    notes: exercise.notes,
                    incrementStep: exercise.incrementStep,
                    sortIndex: exercise.sortIndex,
                    isArchived: exercise.isArchived,
                    createdAt: exercise.createdAt,
                    glyph: exercise.glyphRaw.isEmpty ? nil : exercise.glyphRaw,
                    photo: exercise.photo?.base64EncodedString(),
                    photoOffset: exercise.photoOffset == 0 ? nil : exercise.photoOffset,
                    isUnilateral: exercise.isUnilateral ? true : nil,
                    restSeconds: exercise.restSeconds == 0 ? nil : exercise.restSeconds,
                    catalogID: exercise.catalogID.isEmpty ? nil : exercise.catalogID,
                    isHidden: exercise.isHidden ? true : nil,
                    muscles: exercise.muscleIDs.isEmpty ? nil : exercise.muscleIDs.map(\.rawValue),
                    view: exercise.viewRaw.isEmpty ? nil : exercise.viewRaw,
                    isCustom: exercise.isCustom ? true : nil,
                    barWeight: exercise.barWeight > 0 ? exercise.barWeight : nil,
                    weightDisplay: exercise.weightDisplay == "absolute" ? nil : exercise.weightDisplay,
                    plateLoaded: exercise.plateLoaded ? true : nil,
                    perSide: exercise.perSide ? true : nil,
                    limbs: exercise.limbsRaw,
                    measure: exercise.measure.stored,
                    restOff: exercise.restOff == true ? true : nil,
                    unit: exercise.unitRaw,
                    equipment: exercise.equipmentRaw,
                    records: exercise.recordList.map { record in
                        MaxRecordDTO(
                            uuid: record.uuid,
                            date: record.date,
                            weight: record.weight,
                            reps: record.reps,
                            isEstimated: record.isEstimated,
                            note: record.note,
                            singleArm: record.singleArm ? true : nil,
                            seconds: record.seconds,
                            distance: record.distance
                        )
                    }
                )
            },
            workouts: workouts.map { workout in
                WorkoutDTO(
                    uuid: workout.uuid,
                    date: workout.date,
                    endedAt: workout.endedAt,
                    note: workout.note,
                    focus: workout.focusRaw,
                    name: workout.name,
                    template: workout.templateUUID,
                    plan: workout.plan.isEmpty ? nil : dtos(workout.plan),
                    // le foto che questo iPhone ha (le scarica la sincronizzazione): le altre restano sull'account
                    photos: workout.photoShas.compactMap { ProgressPhotos.data($0)?.base64EncodedString() }.nilIfEmpty,
                    visibility: workout.visibilityRaw,
                    paused: workout.paused,
                    pausedAt: workout.pausedAt,
                    sets: workout.orderedSets.map { set in
                        WorkoutSetDTO(
                            uuid: set.uuid,
                            exerciseUUID: set.exercise?.uuid,
                            weight: set.weight,
                            reps: set.reps,
                            rpe: set.rpe,
                            isWarmup: set.isWarmup,
                            order: set.order,
                            createdAt: set.createdAt,
                            isPersonalRecord: set.isPersonalRecord,
                            excludedFromRecords: set.excludedFromRecords ? true : nil,
                            singleArm: set.singleArm ? true : nil,
                            type: set.type == .normal ? nil : set.type.rawValue,
                            seconds: set.seconds,
                            distance: set.distance
                        )
                    }
                )
            },
            bodyWeights: weights.map { entry in
                BodyWeightDTO(
                    uuid: entry.uuid,
                    date: entry.date,
                    weight: entry.weight,
                    fromHealth: entry.fromHealth
                )
            },
            templates: templates.map { template in
                TemplateDTO(
                    uuid: template.uuid,
                    name: template.name,
                    sortIndex: template.sortIndex,
                    createdAt: template.createdAt,
                    isHidden: template.isHidden ? true : nil,
                    icon: template.iconRaw.isEmpty ? nil : template.iconRaw,
                    programID: UUID(uuidString: template.programRaw),
                    weekday: template.weekday >= 0 ? template.weekday : nil,
                    items: dtos(template.items)
                )
            },
            programs: programs.isEmpty ? nil : programs.map { program in
                ProgramDTO(uuid: program.uuid, name: program.name, sortIndex: program.sortIndex,
                           createdAt: program.createdAt, useDays: program.useDays ? true : nil)
            },
            measurements: measurements.isEmpty ? nil : measurements
        )
    }

    static func data(context: ModelContext, includeProgressPhotos: Bool = true) throws -> Data {
        try encoder().encode(snapshot(context: context, includeProgressPhotos: includeProgressPhotos))
    }

    /// Lo stesso file senza le foto dei progressi, per un file scelto dall'utente che sta per partire per il server con l'opzione spenta.
    /// Lavora sul JSON così com'è: un campo che questa versione non conosce non va perso.
    static func removingProgressPhotos(from data: Data) -> Data {
        guard var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let list = root["measurements"] as? [[String: Any]] else { return data }
        // e una voce che resta senza nulla (aveva solo la foto) non è valida per il server
        root["measurements"] = list.map { var m = $0; m["photo"] = nil; return m }.filter { $0.keys.contains { $0 != "uuid" && $0 != "date" } }
        return (try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])) ?? data
    }

    /// Rimette le foto dei progressi di un file alle voci con lo stesso uuid che ne sono senza: dopo un ripristino passato dal server,
    /// che non le ha (opzione spenta) e le avrebbe lasciate indietro.
    static func attachProgressPhotos(from data: Data, context: ModelContext) {
        guard let file = try? decoder().decode(BackupFile.self, from: data), let list = file.measurements else { return }
        let photos = Dictionary(list.compactMap { dto in dto.photo.flatMap { Data(base64Encoded: $0) }.map { (dto.uuid, $0) } }, uniquingKeysWith: { first, _ in first })
        guard !photos.isEmpty, let local = try? context.fetch(FetchDescriptor<BodyMeasurement>()) else { return }
        for m in local where m.photoSha.isEmpty { if let bytes = photos[m.uuid], let sha = ProgressPhotos.write(bytes) { m.photoSha = sha } }
        try? context.save()
    }

    // MARK: - File su disco

    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var autoBackupURL: URL {
        documentsURL.appendingPathComponent(autoBackupFilename)
    }

    /// Scrive/aggiorna il backup automatico. Restituisce la data di scrittura.
    @discardableResult
    static func writeAutoBackup(context: ModelContext) throws -> Date {
        // Con lo store di emergenza (in memoria) sovrascriverebbe il backup buono con un file vuoto.
        guard !AppStore.isFallback else { throw CocoaError(.featureUnsupported) }
        let payload = try data(context: context)
        try payload.write(to: autoBackupURL, options: .atomic)
        return Date()
    }

    /// Prepara un file con nome parlante da passare al foglio di condivisione.
    static func makeShareFile(context: ModelContext) throws -> URL {
        let payload = try data(context: context)
        let stamp = Date().formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Peak-\(stamp).json")
        try payload.write(to: url, options: .atomic)
        return url
    }

    // MARK: - Ripristino

    @discardableResult
    static func restore(from data: Data, context: ModelContext, mode: RestoreMode) throws -> BackupFile {
        let file: BackupFile
        do {
            file = try decoder().decode(BackupFile.self, from: data)
        } catch {
            throw BackupError.invalidFile
        }
        guard file.version <= BackupFile.currentVersion else {
            throw BackupError.unsupportedVersion(file.version)
        }

        if mode == .replace {
            // sostituire tutto con un allenamento in corso lo cancellerebbe sotto gli occhi della sessione
            guard try context.fetchCount(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil })) == 0 else {
                throw BackupError.workoutInProgress
            }
            try context.delete(model: WorkoutSet.self)
            try context.delete(model: Workout.self)
            try context.delete(model: MaxRecord.self)
            try context.delete(model: Exercise.self)
            try context.delete(model: BodyWeightEntry.self)
            try context.delete(model: BodyMeasurement.self)
            try context.delete(model: WorkoutTemplate.self)
            try context.delete(model: WorkoutProgram.self)
            try context.save()
        }

        // Esercizi già presenti, indicizzati per uuid: serve sia al merge sia a
        // ricollegare le serie degli allenamenti.
        var exercisesByUUID: [UUID: Exercise] = [:]
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) {
            exercisesByUUID[exercise.uuid] = exercise
        }

        for dto in file.exercises {
            // In merge un esercizio già presente non viene sovrascritto: si aggiungono
            // solo i record che mancano. In replace la mappa è vuota, quindi si ricrea tutto.
            if let existing = exercisesByUUID[dto.uuid] {
                addMissingRecords(from: dto, to: existing, context: context)
                continue
            }

            let exercise = Exercise(
                name: dto.name,
                muscleGroup: MuscleGroup(rawValue: dto.muscleGroup) ?? .petto,
                incrementStep: dto.incrementStep,
                notes: dto.notes,
                sortIndex: dto.sortIndex
            )
            exercise.uuid = dto.uuid
            exercise.createdAt = dto.createdAt
            exercise.isArchived = dto.isArchived
            exercise.glyphRaw = dto.glyph ?? ""
            exercise.photo = dto.photo.flatMap { Data(base64Encoded: $0) }
            exercise.photoOffset = dto.photoOffset ?? 0
            exercise.isUnilateral = dto.isUnilateral ?? false
            exercise.restSeconds = dto.restSeconds ?? 0
            // un backup vecchio non ha l'id: lo si ricava dal nome; se resta personalizzato tiene l'icona che vedeva
            exercise.catalogID = dto.catalogID ?? Catalog.match(name: dto.name)?.id ?? ""
            if dto.catalogID == nil, exercise.catalogID.isEmpty, !exercise.hasCustomGlyph {
                exercise.glyphRaw = MachineGlyph.suggested(for: exercise.name, group: exercise.muscleGroup).rawValue
            }
            exercise.isHidden = dto.isHidden ?? false
            exercise.musclesRaw = (dto.muscles ?? []).joined(separator: ",")
            exercise.viewRaw = dto.view ?? ""
            exercise.isCustom = dto.isCustom ?? false
            exercise.barWeight = dto.barWeight ?? 0
            exercise.weightDisplay = dto.weightDisplay ?? "absolute"
            exercise.plateLoaded = dto.plateLoaded ?? false
            exercise.perSide = dto.perSide ?? false
            exercise.limbsRaw = dto.limbs.flatMap { Limbs(rawValue: $0) }?.rawValue
            exercise.measure = Measure(raw: dto.measure)
            exercise.restOff = dto.restOff == true ? true : nil
            exercise.unitRaw = dto.unit.flatMap { WeightUnit(rawValue: $0) != nil ? $0 : nil }
            exercise.equipmentRaw = dto.equipment.flatMap { Equipment.all.contains($0) && exercise.catalogID.isEmpty ? $0 : nil }
            context.insert(exercise)
            exercisesByUUID[dto.uuid] = exercise
            addMissingRecords(from: dto, to: exercise, context: context)
        }

        var existingWorkoutUUIDs = Set<UUID>()
        for workout in try context.fetch(FetchDescriptor<Workout>()) {
            existingWorkoutUUIDs.insert(workout.uuid)
        }

        for dto in file.workouts where !existingWorkoutUUIDs.contains(dto.uuid) {
            let workout = Workout(date: dto.date, note: dto.note)
            workout.uuid = dto.uuid
            workout.endedAt = dto.endedAt
            workout.focusRaw = dto.focus ?? ""
            workout.name = dto.name ?? ""
            workout.templateRaw = dto.template?.uuidString ?? ""
            workout.plan = (dto.plan ?? []).map(\.item).filter { exercisesByUUID[$0.exercise] != nil }
            workout.paused = dto.paused.flatMap { $0 > 0 ? min(WorkoutTime.maxPaused, $0) : nil }
            workout.pausedAt = dto.pausedAt
            workout.visibilityRaw = dto.visibility == "friends" ? "friends" : nil
            workout.photoShas = (dto.photos ?? []).prefix(3).compactMap { Data(base64Encoded: $0) }.compactMap { ProgressPhotos.write($0) }
            context.insert(workout)

            for setDTO in dto.sets {
                let set = WorkoutSet(
                    weight: setDTO.weight,
                    reps: setDTO.reps,
                    rpe: setDTO.rpe,
                    isWarmup: setDTO.isWarmup,
                    singleArm: setDTO.singleArm ?? false,
                    order: setDTO.order
                )
                set.uuid = setDTO.uuid
                set.createdAt = setDTO.createdAt
                set.excludedFromRecords = setDTO.excludedFromRecords ?? false
                set.type = SetType(raw: setDTO.type ?? "")
                set.seconds = setDTO.seconds
                set.distance = setDTO.distance
                context.insert(set)
                set.exercise = setDTO.exerciseUUID.flatMap { exercisesByUUID[$0] }
                set.workout = workout
            }
        }

        var existingWeightUUIDs = Set<UUID>()
        for entry in try context.fetch(FetchDescriptor<BodyWeightEntry>()) {
            existingWeightUUIDs.insert(entry.uuid)
        }

        for dto in file.bodyWeights ?? [] where !existingWeightUUIDs.contains(dto.uuid) {
            let entry = BodyWeightEntry(weight: dto.weight, date: dto.date, fromHealth: dto.fromHealth)
            entry.uuid = dto.uuid
            context.insert(entry)
        }

        // Misure: stessi limiti del server (`parseDoc`), così una voce ripristinata può sempre partire. Foto: file sul telefono.
        var existingMeasurementUUIDs = Set<UUID>()
        for m in try context.fetch(FetchDescriptor<BodyMeasurement>()) { existingMeasurementUUIDs.insert(m.uuid) }
        for dto in file.measurements ?? [] where !existingMeasurementUUIDs.contains(dto.uuid) {
            let m = BodyMeasurement(date: dto.date)
            m.uuid = dto.uuid
            for (field, value) in dto.values {
                let range: ClosedRange<Double> = field == "bodyFat" ? 0...80 : (field == "leanMass" ? 1...400 : 5...300)
                m[field] = min(max(value, range.lowerBound), range.upperBound)
            }
            m.note = String((dto.note ?? "").prefix(500))
            if let bytes = dto.photo.flatMap({ Data(base64Encoded: $0) }), let sha = ProgressPhotos.write(bytes) { m.photoSha = sha }
            guard m.hasContent else { continue }
            context.insert(m)
        }

        var existingProgramUUIDs = Set<UUID>()
        for program in try context.fetch(FetchDescriptor<WorkoutProgram>()) { existingProgramUUIDs.insert(program.uuid) }
        for dto in file.programs ?? [] where !existingProgramUUIDs.contains(dto.uuid) {
            let program = WorkoutProgram(name: dto.name, sortIndex: dto.sortIndex)
            program.uuid = dto.uuid
            program.createdAt = dto.createdAt
            program.useDays = dto.useDays ?? false
            context.insert(program)
            existingProgramUUIDs.insert(dto.uuid)
        }

        var existingTemplateUUIDs = Set<UUID>()
        for template in try context.fetch(FetchDescriptor<WorkoutTemplate>()) {
            existingTemplateUUIDs.insert(template.uuid)
        }
        for dto in file.templates ?? [] where !existingTemplateUUIDs.contains(dto.uuid) {
            let template = WorkoutTemplate(
                name: dto.name,
                items: dto.items.map(\.item).filter { exercisesByUUID[$0.exercise] != nil },
                sortIndex: dto.sortIndex
            )
            template.uuid = dto.uuid
            template.createdAt = dto.createdAt
            template.isHidden = dto.isHidden ?? false
            template.iconRaw = dto.icon ?? ""
            template.programRaw = dto.programID.flatMap { existingProgramUUIDs.contains($0) ? $0.uuidString : nil } ?? ""
            template.weekday = (0...6).contains(dto.weekday ?? -1) ? dto.weekday! : -1
            context.insert(template)
        }

        try context.save()
        if mode == .replace {
            // le foto di prima, che nessuna voce richiama più, vanno via: «sostituisci» riparte dal file
            let kept = try context.fetch(FetchDescriptor<BodyMeasurement>()).map(\.photoSha) + context.fetch(FetchDescriptor<Workout>()).flatMap(\.photoShas)
            ProgressPhotos.prune(keeping: Set(kept))
        }
        // I record "da allenamento" non si importano: si ricalcolano dalle serie (RecordService).
        RecordService.recomputeAll(context: context)
        return file
    }

    private static func addMissingRecords(from dto: ExerciseDTO, to exercise: Exercise, context: ModelContext) {
        let existing = Set(exercise.recordList.map(\.uuid))
        for recordDTO in dto.records where !recordDTO.isEstimated && !existing.contains(recordDTO.uuid) {
            let record = MaxRecord(
                weight: recordDTO.weight,
                reps: recordDTO.reps,
                date: recordDTO.date,
                isEstimated: recordDTO.isEstimated,
                note: recordDTO.note,
                singleArm: recordDTO.singleArm ?? false
            )
            record.uuid = recordDTO.uuid
            context.insert(record)
            record.exercise = exercise
        }
    }
}
