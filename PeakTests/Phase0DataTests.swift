import XCTest
import SwiftData
@testable import Massimali

/// Fase 0 di HEVY.md: tipo di serie, durata, distanza, tipo di esercizio, serie previste, recupero, nota e superset.
/// Le regole pure (record per tipo, `Plan`) sono provate dalle fixture comuni con `scripts/check_records.sh`, che non
/// usa SwiftData. Qui ci sono quelle che lo richiedono: modelli, backup, documenti di sincronizzazione, record salvati.
/// NON eseguiti sul Mac (niente `xcodebuild test`): da lanciare solo con un OK esplicito.
@MainActor
final class Phase0DataTests: XCTestCase {

    private func makeContext() throws -> ModelContext {
        ModelContext(try AppStore.makeContainer(inMemory: true))
    }

    private func settings() -> AppSettings {
        AppSettings(defaults: UserDefaults(suiteName: "phase0-\(UUID().uuidString)")!)
    }

    private func richItem(_ exercise: UUID) -> TemplateItem {
        var item = TemplateItem(exercise: exercise, sets: 2, repsMin: 8, repsMax: 10, weight: 60)
        item.rows = [PlanRow(type: .warmup, weight: 20, repsMin: 10, repsMax: 10), PlanRow(type: .drop, weight: 60, repsMin: 8, repsMax: 10, seconds: 30, distance: 100)]
        item.rest = 0
        item.note = "piano"
        item.superset = 2
        return item
    }

    // MARK: - Backup

    func testBackupRoundTripKeepsNewFields() throws {
        let source = try makeContext()
        let plank = Exercise(name: "Plank", muscleGroup: .core)
        plank.measure = .duration
        source.insert(plank)
        let workout = Workout(date: .now, note: "")
        workout.plan = [richItem(plank.uuid)]
        source.insert(workout)
        let set = WorkoutSet(weight: 0, reps: 0, order: 0, exercise: plank, workout: workout)
        set.type = .failure
        set.seconds = 75
        set.distance = 12.5
        source.insert(set)
        source.insert(WorkoutTemplate(name: "Core", items: [richItem(plank.uuid)]))
        try source.save()

        let destination = try makeContext()
        try BackupService.restore(from: BackupService.data(context: source), context: destination, mode: .replace)

        let exercise = try XCTUnwrap(try destination.fetch(FetchDescriptor<Exercise>()).first)
        XCTAssertEqual(exercise.measure, .duration)
        let restored = try XCTUnwrap(try destination.fetch(FetchDescriptor<WorkoutSet>()).first)
        XCTAssertEqual(restored.type, .failure)
        XCTAssertEqual(restored.seconds, 75)
        XCTAssertEqual(restored.distance, 12.5)
        XCTAssertEqual(try destination.fetch(FetchDescriptor<Workout>()).first?.plan, [richItem(plank.uuid)])
        XCTAssertEqual(try destination.fetch(FetchDescriptor<WorkoutTemplate>()).first?.items, [richItem(plank.uuid)])
    }

    /// Un file scritto prima della fase 0 non ha nessuna delle chiavi nuove: si importa con i valori di base.
    func testOldBackupWithoutNewKeysImportsWithDefaults() throws {
        let old = """
        {"version":1,"exportedAt":"2026-01-01T10:00:00Z","exercises":[{"uuid":"00000000-0000-4000-8000-000000000001","name":"Panca","muscleGroup":"petto","notes":"","incrementStep":2.5,"sortIndex":0,"isArchived":false,"createdAt":"2026-01-01T10:00:00Z","records":[]}],
        "workouts":[{"uuid":"00000000-0000-4000-8000-000000000002","date":"2026-01-01T10:00:00Z","note":"","plan":[{"exerciseUUID":"00000000-0000-4000-8000-000000000001","sets":3,"repsMin":8,"repsMax":10,"weight":60}],
        "sets":[{"uuid":"00000000-0000-4000-8000-000000000003","exerciseUUID":"00000000-0000-4000-8000-000000000001","weight":60,"reps":8,"isWarmup":false,"order":0,"createdAt":"2026-01-01T10:05:00Z","isPersonalRecord":false}]}]}
        """
        let context = try makeContext()
        try BackupService.restore(from: Data(old.utf8), context: context, mode: .replace)
        let exercise = try XCTUnwrap(try context.fetch(FetchDescriptor<Exercise>()).first)
        XCTAssertEqual(exercise.measure, .weightReps)
        XCTAssertNil(exercise.measureRaw)
        let set = try XCTUnwrap(try context.fetch(FetchDescriptor<WorkoutSet>()).first)
        XCTAssertEqual(set.type, .normal)
        XCTAssertNil(set.seconds)
        XCTAssertNil(set.distance)
        let plan = try XCTUnwrap(try context.fetch(FetchDescriptor<Workout>()).first).plan
        XCTAssertEqual(plan.count, 1)
        XCTAssertNil(plan[0].rows)
        XCTAssertNil(plan[0].rest)
    }

    /// Un'esportazione senza dati nuovi non contiene le chiavi nuove (come il file di prima).
    func testBackupOmitsNewKeysWhenDefault() throws {
        let context = try makeContext()
        let bench = Exercise(name: "Panca", muscleGroup: .petto)
        context.insert(bench)
        let workout = Workout(date: .now, note: "")
        workout.plan = [TemplateItem(exercise: bench.uuid, sets: 3, repsMin: 8, repsMax: 10, weight: 60)]
        context.insert(workout)
        context.insert(WorkoutSet(weight: 60, reps: 8, order: 0, exercise: bench, workout: workout))
        try context.save()
        let text = String(decoding: try BackupService.data(context: context), as: UTF8.self)
        for key in ["\"measure\"", "\"seconds\"", "\"distance\"", "\"rows\"", "\"rest\"", "\"superset\"", "\"type\""] {
            XCTAssertFalse(text.contains(key), key)
        }
    }

    // MARK: - Sincronizzazione

    func testSyncEncodingOmitsNewKeysWhenDefault() throws {
        let context = try makeContext()
        let bench = Exercise(name: "Panca", muscleGroup: .petto)
        context.insert(bench)
        let workout = Workout(date: .now, note: "")
        workout.plan = [TemplateItem(exercise: bench.uuid, sets: 3, repsMin: 8, repsMax: 10, weight: 60)]
        context.insert(workout)
        let set = WorkoutSet(weight: 60, reps: 8, order: 0, exercise: bench, workout: workout)
        context.insert(set)
        try context.save()
        let docs = try SyncDocs.encodeModels(context: context, photoSha: { _ in "" })
        XCTAssertNil(docs[SyncDocs.key("exercise", bench.uuid)]?["measure"])
        let setDoc = try XCTUnwrap(docs[SyncDocs.key("set", set.uuid)])
        XCTAssertNil(setDoc["type"]); XCTAssertNil(setDoc["seconds"]); XCTAssertNil(setDoc["distance"])
        let plan = try XCTUnwrap(docs[SyncDocs.key("workout", workout.uuid)]?["plan"] as? [[String: Any]])
        XCTAssertEqual(Set(plan[0].keys), ["exercise", "sets", "repsMin", "repsMax", "weight"])
    }

    /// Applicare un documento SENZA le chiavi nuove riporta i campi al valore di base (formato 2: assente = di base).
    func testApplyDocumentWithoutNewKeysResetsFields() throws {
        let context = try makeContext()
        let bench = Exercise(name: "Panca", muscleGroup: .petto)
        bench.measure = .duration
        context.insert(bench)
        let workout = Workout(date: .now, note: "")
        context.insert(workout)
        let set = WorkoutSet(weight: 60, reps: 8, order: 0, exercise: bench, workout: workout)
        set.type = .drop; set.seconds = 5; set.distance = 9
        context.insert(set)
        try context.save()

        let docs = try SyncDocs.encodeModels(context: context, photoSha: { _ in "" })
        var exerciseDoc = try XCTUnwrap(docs[SyncDocs.key("exercise", bench.uuid)]); exerciseDoc["measure"] = nil
        var setDoc = try XCTUnwrap(docs[SyncDocs.key("set", set.uuid)]); setDoc["type"] = nil; setDoc["seconds"] = nil; setDoc["distance"] = nil
        _ = try SyncDocs.apply([
            WireDoc(kind: "exercise", uuid: bench.uuid.uuidString, data: exerciseDoc, m: 1, deleted: false),
            WireDoc(kind: "set", uuid: set.uuid.uuidString, data: setDoc, m: 1, deleted: false),
        ], context: context, settings: settings(), photos: [:])
        XCTAssertEqual(bench.measure, .weightReps)
        XCTAssertEqual(set.type, .normal)
        XCTAssertNil(set.seconds)
        XCTAssertNil(set.distance)
    }

    /// Il recupero dei campi nuovi per un documento modificato in locale: arrivano dal server, le modifiche locali restano.
    func testMergeNewFieldsKeepsLocalEdits() throws {
        let context = try makeContext()
        let bench = Exercise(name: "Panca", muscleGroup: .petto)
        context.insert(bench)
        let workout = Workout(date: .now, note: "")
        context.insert(workout)
        let set = WorkoutSet(weight: 80, reps: 5, order: 0, exercise: bench, workout: workout)   // modificata qui: 80, il server ha 60
        context.insert(set)
        try context.save()
        let serverSet: [String: Any] = ["workout": workout.uuid.uuidString, "weight": 60, "reps": 8, "type": "failure", "seconds": 40]
        try SyncDocs.mergeNewFields([WireDoc(kind: "set", uuid: set.uuid.uuidString, data: serverSet, m: 1, deleted: false)], context: context)
        XCTAssertEqual(set.weight, 80)
        XCTAssertEqual(set.reps, 5)
        XCTAssertEqual(set.type, .failure)
        XCTAssertEqual(set.seconds, 40)
    }

    // MARK: - Record

    /// Esercizio a durata: i record si ricalcolano dai secondi e portano durata e distanza.
    func testRecordsFollowMeasure() throws {
        let context = try makeContext()
        let plank = Exercise(name: "Plank", muscleGroup: .core)
        plank.measure = .duration
        context.insert(plank)
        let workout = Workout(date: .now, note: "")
        context.insert(workout)
        for (n, seconds) in [30, 20, 45].enumerated() {
            let set = WorkoutSet(weight: 0, reps: 0, order: n, exercise: plank, workout: workout)
            set.seconds = seconds
            set.createdAt = Date(timeIntervalSince1970: 1_800_000_000 + Double(n * 60))
            context.insert(set)
        }
        try context.save()
        RecordService.recompute(plank, context: context)
        let records = plank.recordList.filter(\.isEstimated).sorted { $0.date < $1.date }
        XCTAssertEqual(records.compactMap(\.seconds), [30, 45])
        XCTAssertEqual(plank.bestRecord?.seconds, 45)
        XCTAssertEqual(plank.bestRecord?.estimatedOneRepMax, 0, "senza 1RM stimato")
    }
}
