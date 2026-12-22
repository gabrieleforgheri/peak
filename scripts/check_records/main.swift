// Esegue i vettori di prova condivisi sulle regole Swift, senza simulatore né Xcode:
// common/fixtures/records.json (record) e common/fixtures/progression.json (doppia progressione), common/fixtures/stats.json (serie per muscolo).
// La compila e la lancia scripts/check_records.sh.
import Foundation

struct Vector: Decodable {
    struct Manual: Decodable { let uuid: String; let exercise: String; let weight: Double; let reps: Int; let at: String; let singleArm: Bool? }
    struct Set: Decodable {
        let uuid: String; let exercise: String?; let workout: String; let weight: Double; let reps: Int
        let order: Int; let at: String; let isWarmup: Bool?; let noRecord: Bool?; let singleArm: Bool?
        let seconds: Int?; let distance: Double?
    }
    let name: String
    /// Solo in records-measure.json: il tipo di misura degli esercizi del caso (assente = peso x ripetizioni).
    let measure: String?
    let workouts: [String]
    let manual: [Manual]
    let sets: [Set]
    let pr: [String]
}

func date(_ text: String) -> Date {
    // con e senza millisecondi: il formatter ISO8601 li vuole separati
    let withMs = ISO8601DateFormatter()
    withMs.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return withMs.date(from: text) ?? plain.date(from: text)!
}

let args = CommandLine.arguments
func argument(_ i: Int, _ fallback: String) -> String { args.count > i ? args[i] : fallback }

// Record: records.json (peso x ripetizioni, mai cambiato) e records-measure.json (gli altri tipi di misura).
var failed = 0
for (label, path) in [("", argument(1, "common/fixtures/records.json")), ("misura: ", argument(5, "common/fixtures/records-measure.json"))] {
    let vectors = try JSONDecoder().decode([Vector].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
    var failedHere = 0
    for vector in vectors {
        let live = Swift.Set(vector.workouts)
        var exercises = Swift.Set<String>()
        vector.manual.forEach { exercises.insert($0.exercise) }
        vector.sets.compactMap(\.exercise).forEach { exercises.insert($0) }
        // un valore sconosciuto non esiste nelle fixture: sarebbe un errore di battitura, non un caso da accettare in silenzio
        if let m = vector.measure, Measure(rawValue: m) == nil { print("FAIL  \(label)\(vector.name): tipo di misura \(m) sconosciuto"); failedHere += 1; continue }
        let measure = Measure(raw: vector.measure)

        var got: [String] = []
        for exercise in exercises {
            let manual = vector.manual.filter { $0.exercise == exercise }
                .map { RecordRules.ManualRecord(uuid: $0.uuid, date: date($0.at), weight: $0.weight, reps: $0.reps, singleArm: $0.singleArm ?? false) }
            let sets = vector.sets.filter { $0.exercise == exercise && live.contains($0.workout) }
                .map { RecordRules.SetEntry(uuid: $0.uuid, createdAt: date($0.at), order: $0.order, weight: $0.weight, reps: $0.reps,
                                            isWarmup: $0.isWarmup ?? false, excludedFromRecords: $0.noRecord ?? false, singleArm: $0.singleArm ?? false,
                                            seconds: $0.seconds, distance: $0.distance) }
            got += RecordRules.personalRecordSets(manual: manual, sets: sets, measure: measure)
        }
        if got.sorted() == vector.pr.sorted() {
            print("  ok  \(label)\(vector.name)")
        } else {
            failedHere += 1
            print("FAIL  \(label)\(vector.name): attesi \(vector.pr.sorted()), ottenuti \(got.sorted())")
        }
    }
    failed += failedHere
    print(failedHere == 0 ? "\n\(vectors.count) vettori passati (\(path))." : "\n\(failedHere) vettori falliti (\(path)).")
}

// Doppia progressione: stesso file di common/domain.test.ts.
struct ProgressionVector: Decodable {
    struct Entry: Decodable { let weight: Double; let reps: Int }
    struct Expected: Decodable { let weight: Double; let reps: Int; let up: Bool }
    let name: String
    let lastSession: [Entry]
    let step: Double
    let range: [Int]
    let expected: Expected?
}

let progressionPath = argument(2, "common/fixtures/progression.json")
let progressionVectors = try JSONDecoder().decode([ProgressionVector].self, from: Data(contentsOf: URL(fileURLWithPath: progressionPath)))
var progressionFailed = 0
for vector in progressionVectors {
    let got = Progression.next(lastSession: vector.lastSession.map { (weight: $0.weight, reps: $0.reps) },
                               step: vector.step, range: vector.range[0]...vector.range[1])
    let want = vector.expected.map { Progression.Suggestion(weight: $0.weight, reps: $0.reps, up: $0.up) }
    if got == want {
        print("  ok  progressione: \(vector.name)")
    } else {
        progressionFailed += 1
        print("FAIL  progressione: \(vector.name): attesi \(String(describing: want)), ottenuti \(String(describing: got))")
    }
}
print(progressionFailed == 0 ? "\n\(progressionVectors.count) vettori di progressione passati." : "\n\(progressionFailed) vettori di progressione falliti.")

// Serie per muscolo: stesso file di common/domain.test.ts.
struct StatsVector: Decodable {
    struct Entry: Decodable { let muscles: [String]; let isWarmup: Bool? }
    let name: String
    let sets: [Entry]
    let expected: [String: Double]
}

let statsPath = argument(3, "common/fixtures/stats.json")
let statsVectors = try JSONDecoder().decode([StatsVector].self, from: Data(contentsOf: URL(fileURLWithPath: statsPath)))
var statsFailed = 0
for vector in statsVectors {
    let got = MuscleSets.count(vector.sets.map { (muscles: $0.muscles, isWarmup: $0.isWarmup ?? false) })
    if got == vector.expected {
        print("  ok  serie per muscolo: \(vector.name)")
    } else {
        statsFailed += 1
        print("FAIL  serie per muscolo: \(vector.name): attesi \(vector.expected), ottenuti \(got)")
    }
}
print(statsFailed == 0 ? "\n\(statsVectors.count) vettori di serie per muscolo passati." : "\n\(statsFailed) vettori di serie per muscolo falliti.")
// Serie previste: stesso file di common/plan.test.ts (common/fixtures/plan.json).
struct PlanFixture: Decodable {
    struct Summary: Decodable { let name: String; let rows: [PlanRow]; let expected: Expected }
    struct Expected: Decodable { let sets: Int; let repsMin: Int; let repsMax: Int; let weight: Double? }
    struct Expand: Decodable { let name: String; let item: TemplateItem; let ids: [UUID]; let expected: [PlanRow] }
    struct Copy: Decodable { let name: String; let ids: [UUID]; let items: [TemplateItem]; let expected: [TemplateItem] }
    struct Targets: Decodable { let name: String; let item: TemplateItem; let targets: Expected; let expected: TemplateItem }
    let summary: [Summary]
    let expand: [Expand]
    let copy: [Copy]
    let targets: [Targets]
    struct Changes: Decodable { let name: String; let gone: [UUID]?; let today: [TemplateItem]; let template: [TemplateItem]; let done: [String: Int]; let expected: Plan.Changes }
    struct Update: Decodable { let name: String; let today: [TemplateItem]; let template: [TemplateItem]; let done: [String: Int]; let expected: [TemplateItem] }
    let changes: [Changes]
    let update: [Update]
}

var planFailed = 0
var planTotal = 0
func planCheck(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    planTotal += 1
    if ok { print("  ok  piano: \(name)") } else { planFailed += 1; print("FAIL  piano: \(name) \(detail())") }
}

let planPath = argument(4, "common/fixtures/plan.json")
let plan = try JSONDecoder().decode(PlanFixture.self, from: Data(contentsOf: URL(fileURLWithPath: planPath)))
for c in plan.summary {
    let got = Plan.summarizeRows(c.rows)
    planCheck("campi vecchi dalle righe: \(c.name)", got == Plan.Targets(sets: c.expected.sets, repsMin: c.expected.repsMin, repsMax: c.expected.repsMax, weight: c.expected.weight), "\(got)")
}
for c in plan.expand { planCheck("riga espansa: \(c.name)", Plan.expandItem(c.item, ids: c.ids) == c.expected) }
for c in plan.copy {
    var k = 0
    let got = Plan.withNewRowIds(c.items, newId: { defer { k += 1 }; return c.ids[k] })
    planCheck("copia con id nuovi: \(c.name)", got == c.expected)
}
for c in plan.targets {
    let t = Plan.Targets(sets: c.targets.sets, repsMin: c.targets.repsMin, repsMax: c.targets.repsMax, weight: c.targets.weight)
    planCheck("obiettivo cambiato: \(c.name)", Plan.withTargets(c.item, t) == c.expected)
}
func byExercise(_ done: [String: Int]) -> [UUID: Int] { Dictionary(uniqueKeysWithValues: done.map { (UUID(uuidString: $0)!, $1) }) }
for c in plan.changes {
    let got = Plan.changes(today: c.today, template: c.template, exists: { !(c.gone ?? []).contains($0) }, done: byExercise(c.done))
    planCheck("cosa è cambiato: \(c.name)", got == c.expected, "\(got)")
}
for c in plan.update {
    let got = Plan.updatedItems(today: c.today, template: c.template, done: byExercise(c.done))
    planCheck("scheda aggiornata: \(c.name)", got == c.expected, "\(got)")
}

// Una riga senza i campi nuovi si codifica byte per byte come prima di loro: la sincronizzazione confronta gli hash dei
// documenti, e se cambiassero tutti i documenti con un piano o una scheda verrebbero rimandati al server con `m` = adesso.
let oldItem = TemplateItem(exercise: UUID(uuidString: "00000000-0000-4000-8000-000000000900")!, sets: 3, repsMin: 8, repsMax: 10, weight: 60)
let oldBlank = TemplateItem(exercise: UUID(uuidString: "00000000-0000-4000-8000-000000000901")!)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let diskBytes = String(decoding: try encoder.encode([oldItem, oldBlank]), as: UTF8.self)
planCheck("byte invariati: disco", diskBytes == #"[{"exercise":"00000000-0000-4000-8000-000000000900","repsMax":10,"repsMin":8,"sets":3,"weight":60},{"exercise":"00000000-0000-4000-8000-000000000901","repsMax":0,"repsMin":0,"sets":0}]"#, diskBytes)
let docBytes = String(decoding: try JSONSerialization.data(withJSONObject: TemplateItems.json([oldItem, oldBlank]), options: [.sortedKeys]), as: UTF8.self)
planCheck("byte invariati: documento", docBytes == #"[{"exercise":"00000000-0000-4000-8000-000000000900","repsMax":10,"repsMin":8,"sets":3,"weight":60},{"exercise":"00000000-0000-4000-8000-000000000901","repsMax":0,"repsMin":0,"sets":0,"weight":null}]"#, docBytes)
planCheck("un vecchio testo su disco si legge ancora", TemplateItems.decode(diskBytes) == [oldItem, oldBlank])

// Andata e ritorno del documento con tutti i campi nuovi, e valori di base che non si scrivono.
var rich = oldItem
rich.rows = [PlanRow(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, type: .warmup, weight: 20, repsMin: 10, repsMax: 10),
             PlanRow(id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!, type: .drop, weight: nil, repsMin: 0, repsMax: 0, seconds: 45, distance: 400)]
rich.rest = 0
rich.note = "piano"
rich.superset = 2
let richDoc = TemplateItems.json([rich])
planCheck("documento: campi nuovi presenti", (richDoc[0]["rest"] as? Int) == 0 && (richDoc[0]["superset"] as? Int) == 2 && (richDoc[0]["note"] as? String) == "piano" && (richDoc[0]["rows"] as? [Any])?.count == 2)
planCheck("documento: andata e ritorno", TemplateItems.parse(richDoc) == [rich])
planCheck("disco: andata e ritorno", TemplateItems.decode(TemplateItems.encode([rich])) == [rich])
var empty = oldItem
empty.rows = []
empty.note = ""
planCheck("righe vuote e nota vuota non si scrivono", TemplateItems.json([empty])[0].keys.sorted() == ["exercise", "repsMax", "repsMin", "sets", "weight"])
planCheck("un tipo di riga sconosciuto si legge normale", TemplateItems.decode(#"[{"exercise":"00000000-0000-4000-8000-000000000900","sets":1,"repsMin":1,"repsMax":1,"rows":[{"id":"00000000-0000-4000-8000-000000000001","type":"nuovo","repsMin":1,"repsMax":1}]}]"#).first?.rows?.first?.type == .normal)

// Prima sincronizzazione dopo l'aggiornamento: le righe locali (senza campi nuovi) riprendono quelli del server, senza toccare il resto.
let ex = oldItem.exercise
var server = [rich, rich]
server[1].note = "seconda"; server[1].rest = 30; server[1].rows = nil
let localEdited = [TemplateItem(exercise: ex, sets: 3, repsMin: 8, repsMax: 10, weight: 60), TemplateItem(exercise: ex, sets: 5, repsMin: 8, repsMax: 10, weight: 60), TemplateItem(exercise: oldBlank.exercise)]
let filled = Plan.fillingNewFields(localEdited, from: server)
planCheck("riprende recupero, nota e superset dal server, l'n-esima con l'n-esima", filled[0].note == "piano" && filled[0].rest == 0 && filled[0].superset == 2 && filled[1].note == "seconda" && filled[1].rest == 30)
planCheck("riprende le serie previste solo se l'obiettivo è invariato", filled[0].rows == rich.rows && filled[1].rows == nil)
planCheck("non inventa nulla per una riga che sul server non c'è", filled[2] == localEdited[2])
var mine = localEdited[0]
mine.note = "scritta qui"
planCheck("non sovrascrive ciò che c'è già", Plan.fillingNewFields([mine], from: server)[0].note == "scritta qui")
planCheck("hasNewFields", TemplateItems.hasNewFields(richDoc) && !TemplateItems.hasNewFields(TemplateItems.json([oldItem])))

// Tipo di misura e 1RM: solo peso x ripetizioni e zavorra ne hanno uno.
planCheck("1RM solo per peso x ripetizioni e zavorra", Measure.allCases.filter(\.hasOneRm) == [.weightReps, .weighted])
planCheck("tipo di misura assente o sconosciuto = di base", Measure(raw: nil) == .weightReps && Measure(raw: "boh") == .weightReps && Measure.weightReps.stored == nil && Measure.duration.stored == "duration")
// Recupero dei campi nuovi alla prima sincronizzazione dopo l'aggiornamento: quale documento si applica, quale tiene le modifiche locali.
func choose(_ name: String, _ expected: SyncRules.Choice, dirty: Bool = false, m: Int64 = 100, docM: Int64 = 100, hashChanged: Bool? = false,
            deleted: Bool = false, skipped: Bool = false, hasEntry: Bool = true, newFields: Bool = true) {
    let local = hasEntry ? SyncRules.Local(dirty: dirty, m: m, deleted: deleted, skipped: skipped, hashChanged: hashChanged) : nil
    let got = SyncRules.choice(local: local, docM: docM, docHasNewFields: newFields)
    planCheck("sincronizzazione: \(name)", got == expected, "\(got)")
}
choose("non modificato, stessa m: si applica intero", .refresh)
choose("non modificato, il server è più nuovo: si applica", .refresh, docM: 200)
choose("modificato dopo l'istantanea (non sporco), stessa m: MAI sovrascritto", .keepLocal, hashChanged: true)
choose("modificato dopo l'istantanea, il server è più nuovo: MAI sovrascritto", .keepLocal, docM: 500, hashChanged: true)
choose("sporco con m più nuova: restano le modifiche, si prendono i campi nuovi", .keepLocal, dirty: true, m: 300, docM: 200)
choose("sporco con m uguale: vince il server", .refresh, dirty: true, m: 200, docM: 200)
choose("sporco con m più vecchia: vince il server", .refresh, dirty: true, m: 100, docM: 200)
choose("sporco e modificato ancora, m più nuova", .keepLocal, dirty: true, m: 300, docM: 200, hashChanged: true)
choose("senza campi nuovi: niente da recuperare", .ignore, newFields: false)
choose("qui non c'è lo stato: lo vede il pull di sempre", .ignore, hasEntry: false)
choose("cancellato in locale", .ignore, dirty: true, m: 300, deleted: true)
choose("non applicabile (manca il genitore)", .ignore, skipped: true)
choose("il documento locale non c'è più", .ignore, hashChanged: nil)
// Impostazioni nuove: «in attesa del server» solo se mai viste e ancora al valore di base.
func pendingSetting(_ name: String, _ expected: Bool, known: Bool = false, hasEntry: Bool = false, isDefault: Bool = true) {
    let got = SyncRules.settingIsPending(known: known, hasEntry: hasEntry, isDefault: isDefault)
    planCheck("sincronizzazione: impostazione nuova \(name)", got == expected, "\(got)")
}
pendingSetting("ancora al valore di base: si chiede al server, non si spinge", true)
pendingSetting("già cambiata dall'utente: è una scelta, va come ogni modifica", false, isDefault: false)
pendingSetting("chiave già nota: mai in attesa", false, known: true)
pendingSetting("chiave con uno stato: mai in attesa", false, hasEntry: true)
pendingSetting("nota, con stato e cambiata", false, known: true, hasEntry: true, isDefault: false)
// La tabella delle serie e i superset (scripts/check_records/session.swift): contano insieme ai controlli del piano.
let sessionResult = try runSessionChecks(sessionPath: argument(6, "common/fixtures/session.json"), planPath: planPath)
planTotal += sessionResult.total
planFailed += sessionResult.failed
print(planFailed == 0 ? "\n\(planTotal) controlli del piano passati." : "\n\(planFailed) controlli del piano falliti.")

// Esercizio, statistiche, misure e volume col peso corporeo: scripts/check_records/stats_checks.swift.
let statisticsFailed = runStatsChecks(exerciseStats: argument(7, "common/fixtures/exercise-stats.json"), strength: argument(8, "common/strength.json"),
                                      statistics: argument(9, "common/fixtures/statistics.json"), measurements: argument(10, "common/fixtures/measurements.json"),
                                      volume: argument(11, "common/fixtures/volume.json"))

// L'allenamento in corso (1.10, 1.11, 1.14, 1.15, 1.17): scripts/check_records/live_checks.swift.
let live = runLiveChecks(duration: argument(12, "common/fixtures/duration.json"), liveRecords: argument(13, "common/fixtures/live-records.json"),
                         warmup: argument(14, "common/fixtures/warmup.json"), plates: argument(15, "common/fixtures/plates.json"),
                         sound: argument(16, "common/fixtures/sound.json"), warmupStats: argument(17, "common/fixtures/warmup-stats.json"))
print(live.failed == 0 ? "\n\(live.total) controlli dell'allenamento in corso passati." : "\n\(live.failed) controlli dell'allenamento in corso falliti.")

// Il profilo del primo avvio (fase 11): scripts/check_records/profile_checks.swift.
let profile = runProfileChecks(argument(18, "common/fixtures/onboarding.json"))
print(profile.failed == 0 ? "\n\(profile.total) controlli del profilo passati." : "\n\(profile.failed) controlli del profilo falliti.")

let lift = runLiftChecks(argument(19, "common/fixtures/lift.json"))
print(lift.failed == 0 ? "\n\(lift.total) controlli del peso sollevato passati." : "\n\(lift.failed) controlli del peso sollevato falliti.")

let muscleEdit = runMuscleEditChecks(argument(25, "common/fixtures/muscles-edit.json"))
print(muscleEdit.failed == 0 ? "\n\(muscleEdit.total) controlli dei muscoli passati." : "\n\(muscleEdit.failed) controlli dei muscoli falliti.")

// Giorni spostati, programmi pronti, report e allenatore (fasi 6, 7 e 10): scripts/check_records/coach_checks.swift.
let coach = runCoachChecks(days: argument(20, "common/fixtures/program-days.json"), programs: argument(21, "common/fixtures/programs-save.json"),
                           reports: argument(22, "common/fixtures/reports.json"), coach: argument(23, "common/fixtures/coach.json"),
                           catalog: argument(24, "common/catalog.json"), statistics: argument(9, "common/fixtures/statistics.json"))
print(coach.failed == 0 ? "\n\(coach.total) controlli di schede, report e allenatore passati." : "\n\(coach.failed) controlli di schede, report e allenatore falliti.")

// «Stai ancora allenandoti?» (common/still-working.ts).
var stillTotal = 0, stillFailed = 0
for c in load(argument(26, "common/fixtures/still-working.json"))["cases"] as! [[String: Any]] {
    func date(_ k: String) -> Date { Date(timeIntervalSince1970: num(c[k])! / 1000) }
    let snooze = num(c["snoozedUntil"])! > 0 ? date("snoozedUntil") : nil
    let at = StillWorking.at(lastActivity: date("last"), snoozedUntil: snooze)
    let due = StillWorking.isDue(now: date("now"), lastActivity: date("last"), snoozedUntil: snooze)
    stillTotal += 1
    if at == date("at") && due == (c["due"] as! Bool) { print("  ok  ancora in allenamento: \(c["name"]!)") } else { stillFailed += 1; print("FAIL  ancora in allenamento: \(c["name"]!) \(at) \(due)") }
}
print(stillFailed == 0 ? "\n\(stillTotal) controlli di «stai ancora allenandoti?» passati." : "\n\(stillFailed) controlli di «stai ancora allenandoti?» falliti.")

// Medaglie: soglie, livello, prossima soglia e avanzamento (common/medals.ts, fixture condivisa).
var medalTotal = 0, medalFailed = 0
for c in load(argument(27, "common/fixtures/medals.json"))["cases"] as! [[String: Any]] {
    let i = c["input"] as! [String: Any]
    let input = MedalInput(sessions: Int(num(i["sessions"])!), records: Int(num(i["records"])!), streak: Int(num(i["streak"])!), volumeKg: num(i["volumeKg"])!,
                           bestOneRm: num(i["bestOneRm"])!, machines: Int(num(i["machines"])!), friends: Int(num(i["friends"])!),
                           sets: Int(num(i["sets"])!), heaviestKg: num(i["heaviestKg"])!)
    let expect = c["expect"] as! [String: [String: Any]]
    let list = Medals.list(input)
    var ok = list.count == expect.count
    for m in list {
        guard let e = expect[m.kind.rawValue] else { ok = false; continue }
        let next = e["next"] as? Double
        if m.tier != Int(num(e["tier"])!) || m.next != next || abs(m.progress - num(e["progress"])!) > 1e-5 { ok = false; print("  \(m.kind.rawValue): livello \(m.tier) prossima \(String(describing: m.next)) avanzamento \(m.progress)") }
    }
    medalTotal += 1
    if ok { print("  ok  medaglie: \(c["name"]!)") } else { medalFailed += 1; print("FAIL  medaglie: \(c["name"]!)") }
}
print(medalFailed == 0 ? "\n\(medalTotal) controlli delle medaglie passati." : "\n\(medalFailed) controlli delle medaglie falliti.")

// Uno o due arti di base, dal catalogo o dal nome (common/domain.ts, fixture condivisa).
var limbsTotal = 0, limbsFailed = 0
for c in try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: argument(28, "common/fixtures/limbs.json")))) as! [[String: String]] {
    let got = Limbs.defaultLimbs(catalog: c["catalog"]!, name: c["exercise"]!, muscleGroup: c["group"]!)
    limbsTotal += 1
    if got.rawValue == c["expected"]! { print("  ok  arti: \(c["name"]!)") } else { limbsFailed += 1; print("FAIL  arti: \(c["name"]!): \(got.rawValue)") }
}
print(limbsFailed == 0 ? "\n\(limbsTotal) controlli di «uno o due arti» passati." : "\n\(limbsFailed) controlli di «uno o due arti» falliti.")

// I link peak:// che aprono l'app: solo invito e scheda condivisa, con codici della forma giusta.
let code = String(repeating: "a", count: 43)
let linkChecks: [(String, DeepLink?)] = [
    ("peak://invite/\(code)", .invite(code)), ("PEAK://invite/\(code)", .invite(code)), ("peak://shared/12.\(code)", .shared("12.\(code)")),
    ("peak://login?code=\(code)", nil), ("peak://invite/corto", nil), ("peak://invite/\(code)%0A", nil), ("peak://invite/\(code)/import", nil),
    ("peak://shared/\(code)", nil), ("https://invite/\(code)", nil), ("peak://", nil)
]
let linksFailed = linkChecks.filter { DeepLink(URL(string: $0.0)!) != $0.1 }
for c in linksFailed { print("FAIL  link: \(c.0)") }
print("\n\(linkChecks.count - linksFailed.count) di \(linkChecks.count) controlli dei link peak:// passati.")

exit(linksFailed.count + limbsFailed + medalFailed + stillFailed + muscleEdit.failed + coach.failed + failed + progressionFailed + statsFailed + planFailed + statisticsFailed + live.failed + profile.failed + lift.failed == 0 ? 0 : 1)
