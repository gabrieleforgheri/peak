// Vettori delle statistiche, dell'esercizio, delle misure e del volume col peso corporeo: gli stessi file delle prove TypeScript
// (common/exercise-stats.test.ts, statistics.test.ts, measurements.test.ts, volume.test.ts). Le chiama main.swift.
// I risultati si codificano in JSON e si confrontano con quelli attesi: numeri a 1e-6, un campo assente vale null.
import Foundation

private func isoDate(_ text: String) -> Date {
    let withMs = ISO8601DateFormatter(); withMs.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter(); plain.formatOptions = [.withInternetDateTime]
    return withMs.date(from: text) ?? plain.date(from: text)!
}

/// Il calendario dei vettori: Roma, come `process.env.TZ` nelle prove TypeScript.
private let rome: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Rome")!
    return c
}()

/// 'AAAA-MM-GGTHH:mm' senza fuso = ora locale di Roma.
private func localDate(_ text: String) -> Date {
    let p = text.split(whereSeparator: { "-T:".contains($0) }).map { Int($0)! }
    return rome.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: p[3], minute: p[4]))!
}

private func ms(_ v: Any?) -> Date { Date(timeIntervalSince1970: ((v as? NSNumber)?.doubleValue ?? 0) / 1000) }
private func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
private func int(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue }

private func same(_ a: Any?, _ b: Any?) -> Bool {
    let a = a is NSNull ? nil : a, b = b is NSNull ? nil : b
    switch (a, b) {
    case (nil, nil): return true
    case let (x as [String: Any], y as [String: Any]):
        return Swift.Set(x.keys).union(y.keys).allSatisfy { same(x[$0], y[$0]) }
    case let (x as [Any], y as [Any]):
        return x.count == y.count && zip(x, y).allSatisfy { same($0, $1) }
    case let (x as String, y as String): return x == y
    case let (x as NSNumber, y as NSNumber): return abs(x.doubleValue - y.doubleValue) < 1e-6
    default: return false
    }
}

private func json<T: Encodable>(_ value: T) -> Any {
    (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: .fragmentsAllowed)) ?? NSNull()
}

private func load(_ path: String) -> [String: Any] {
    try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
}

/// Esegue tutti i vettori; restituisce quanti sono falliti.
func runStatsChecks(exerciseStats: String, strength: String, statistics: String, measurements: String, volume: String) -> Int {
    var total = 0, failed = 0
    func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        total += 1
        if ok { print("  ok  \(name)") } else { failed += 1; print("FAIL  \(name) \(detail())") }
    }

    // ---- common/exercise-stats.ts
    let ex = load(exerciseStats)
    let table = try! JSONDecoder().decode(ExerciseStats.StrengthTable.self, from: Data(contentsOf: URL(fileURLWithPath: strength)))
    func entries(_ raw: Any?) -> [ExerciseStats.Entry] {
        (raw as! [[String: Any]]).map { s in
            .init(uuid: s["uuid"] as! String, workout: s["workout"] as! String, workoutDate: ms(s["workoutDate"]), createdAt: ms(s["createdAt"] ?? s["workoutDate"]),
                  order: int(s["order"]) ?? 0, isWarmup: (s["isWarmup"] as? Bool) ?? false, noRecord: (s["noRecord"] as? Bool) ?? false,
                  weight: num(s["weight"])!, reps: int(s["reps"])!, seconds: int(s["seconds"]), distance: num(s["distance"]))
        }
    }
    func manuals(_ raw: Any?) -> [ExerciseStats.Manual] {
        ((raw as? [[String: Any]]) ?? []).map { .init(uuid: $0["uuid"] as! String, date: ms($0["date"]), weight: num($0["weight"])!, reps: int($0["reps"])!) }
    }
    func measure(_ c: [String: Any]) -> Measure { Measure(raw: c["measure"] as? String) }
    for c in ex["series"] as! [[String: Any]] {
        let got = ExerciseStats.metricSeries(entries(c["sets"]), ExerciseStats.Metric(rawValue: c["metric"] as! String)!, measure: measure(c))
        check("esercizio, serie: \(c["name"]!)", same(json(got), c["expected"]), "\(got)")
    }
    for c in ex["records"] as! [[String: Any]] {
        let got = ExerciseStats.personalRecords(entries(c["sets"]), measure: measure(c), manual: manuals(c["manual"]))
        check("esercizio, record: \(c["name"]!)", same(json(got), c["expected"]), "\(got)")
    }
    for c in ex["reps"] as! [[String: Any]] {
        check("esercizio, ripetizioni: \(c["name"]!)", same(json(ExerciseStats.repsTable(entries(c["sets"]), measure: measure(c))), c["expected"]))
    }
    for c in ex["oneRm"] as! [[String: Any]] {
        let got = ExerciseStats.bestOneRm(entries(c["sets"]), measure: measure(c), manual: manuals(c["manual"]))
        check("esercizio, 1RM: \(c["name"]!)", abs(got - num(c["expected"])!) < 1e-6, "\(got)")
    }
    for c in ex["strength"] as! [[String: Any]] {
        let got = ExerciseStats.strengthLevel(table, lift: c["lift"] as! String, sex: c["sex"] as! String, birthYear: int(c["birthYear"])!, year: int(c["year"])!, bodyKg: num(c["bodyKg"])!, oneRmKg: num(c["oneRm"])!)
        check("esercizio, forza: \(c["name"]!)", same(got.map(json), c["expected"]), "\(String(describing: got))")
    }

    // ---- common/statistics.ts
    let st = load(statistics)
    let now = isoDate(st["now"] as! String)
    let today = Statistics.dayKey(now, calendar: rome)
    let muscleGroups = ["chest": "petto", "deltoids": "spalle", "trapezius": "schiena", "upperBack": "schiena", "lowerBack": "schiena", "abs": "core", "obliques": "core",
                        "biceps": "braccia", "triceps": "braccia", "forearm": "braccia", "quadriceps": "gambe", "adductors": "gambe", "tibialis": "gambe",
                        "gluteal": "gambe", "hamstring": "gambe", "calves": "gambe"]
    let exercises = st["exercises"] as! [String: [String: Any]]
    let lookup = Statistics.Lookup(musclesOf: { (exercises[$0]?["muscles"] as? [String]) ?? [] }, groupOf: { exercises[$0]?["group"] as? String },
                                   groupOfMuscle: { muscleGroups[$0] }, measureOf: { Measure(raw: exercises[$0]?["measure"] as? String) })
    let inputs: [Statistics.WorkoutIn] = (st["workouts"] as! [[String: Any]]).map { w in
        .init(id: w["id"] as! String, date: isoDate(w["at"] as! String), seconds: int(w["seconds"])!, volume: nil, sets: (w["sets"] as! [[String: Any]]).map {
            .init(exercise: $0["exercise"] as? String, weight: num($0["weight"])!, reps: int($0["reps"])!, isWarmup: ($0["isWarmup"] as? Bool) ?? false, seconds: int($0["seconds"]), distance: num($0["distance"]))
        })
    }
    let ds = inputs.map { Statistics.digest($0, lookup, calendar: rome) }
    let digests = ds.map { d -> Any in var o = json(d) as! [String: Any]; o["date"] = nil; return o }
    check("statistiche: il riassunto di ogni allenamento", same(digests, st["digests"]))
    let days = st["days"] as! [String: [[String: Any]]]
    for c in days["startOfWeek"]! { check("statistiche: inizio settimana \(c["day"]!) \(c["first"]!)", Statistics.startOfWeek(c["day"] as! String, first: .init(rawValue: c["first"] as! String)!) == c["expected"] as! String) }
    for c in days["addDays"]! { check("statistiche: addDays \(c["day"]!) \(c["n"]!)", Statistics.addDays(c["day"] as! String, int(c["n"])!) == c["expected"] as! String) }
    for c in days["daysBetween"]! { check("statistiche: daysBetween \(c["a"]!) \(c["b"]!)", Statistics.daysBetween(c["a"] as! String, c["b"] as! String) == int(c["expected"])!) }
    for c in days["bucketStart"]! { check("statistiche: bucketStart \(c["day"]!) \(c["bucket"]!)", Statistics.bucketStart(c["day"] as! String, .init(rawValue: c["bucket"] as! String)!) == c["expected"] as! String) }
    for c in days["nextBucket"]! { check("statistiche: nextBucket \(c["start"]!) \(c["bucket"]!)", Statistics.nextBucket(c["start"] as! String, .init(rawValue: c["bucket"] as! String)!) == c["expected"] as! String) }
    for c in st["weeklyActivity"] as! [[String: Any]] {
        check("statistiche: attività \(c["weeks"]!) settimane", same(json(Statistics.weeklyActivity(ds, weeks: int(c["weeks"])!, today: today)), c["expected"]))
    }
    for c in st["setsOverTime"] as! [[String: Any]] {
        check("statistiche: serie per muscolo \(c["bucket"]!) da \(c["from"]!)", same(json(Statistics.setsOverTime(ds, .init(rawValue: c["bucket"] as! String)!, from: c["from"] as? String, today: today)), c["expected"]))
    }
    for c in st["recommendedBand"] as! [[String: Any]] {
        let got = Statistics.recommendedBand(c["start"] as! String, .init(rawValue: c["bucket"] as! String)!).map { ($0 * 100 + 0.5).rounded(.down) / 100 }
        check("statistiche: fascia consigliata \(c["start"]!) \(c["bucket"]!)", same(got, c["expected"]), "\(got)")
    }
    for c in st["comparePeriods"] as! [[String: Any]] {
        check("statistiche: periodo contro precedente \(c["days"]!) giorni", same(json(Statistics.comparePeriods(ds, days: int(c["days"])!, today: today, groupIds: ["petto", "schiena", "gambe", "spalle", "braccia", "core"])), c["expected"]))
    }
    for c in st["lastDays"] as! [[String: Any]] { check("statistiche: ultimi \(c["n"]!) giorni", same(json(Statistics.lastDays(ds, n: int(c["n"])!, today: today)), c["expected"])) }
    for c in st["weekMuscles"] as! [[String: Any]] { check("statistiche: muscoli della settimana \(c["week"]!)", same(json(Statistics.weekMuscles(ds, week: c["week"] as! String)), c["expected"])) }
    for c in st["muscleIntensity"] as! [[String: Any]] { check("statistiche: intensità \(c["sets"]!) serie", abs(Statistics.muscleIntensity(num(c["sets"])!) - num(c["expected"])!) < 1e-9) }
    for c in st["topExercises"] as! [[String: Any]] {
        check("statistiche: esercizi principali \(c["days"]!)", same(json(Statistics.topExercises(ds, days: int(c["days"]), limit: int(c["limit"])!, today: today)), c["expected"]))
    }
    for c in st["progressMetric"] as! [[String: Any]] {
        let s = c["set"] as! [String: Any]
        let got = Statistics.progressMetric(Measure(raw: c["measure"] as? String), weight: num(s["weight"])!, reps: int(s["reps"])!, seconds: int(s["seconds"]), distance: num(s["distance"]))
        check("statistiche: valore di progresso \(c["measure"] ?? "peso x rip") \(s)", abs((got * 100 + 0.5).rounded(.down) / 100 - num(c["expected"])!) < 1e-9, "\(got)")
    }
    for c in st["exerciseProgress"] as! [[String: Any]] { check("statistiche: progressi per esercizio", same(json(Statistics.exerciseProgress(ds, today: today)), c["expected"])) }
    let dates = inputs.map(\.date)
    for c in st["restDays"] as! [[String: Any]] {
        let got = Statistics.restDays(c["noWorkouts"] as? Bool == true ? [] : dates, today: Statistics.dayKey(isoDate(c["now"] as! String), calendar: rome), calendar: rome)
        check("statistiche: giorni di riposo \(c["now"]!)", got == int(c["expected"]), "\(String(describing: got))")
    }
    for c in st["workoutsByDay"] as! [[String: Any]] {
        let got = Statistics.workoutsByDay(inputs, date: \.date, calendar: rome).map { [$0.day, $0.items.map(\.id)] as [Any] }
        check("statistiche: allenamenti per giorno", same(got, c["expected"]))
    }
    let two = [("b", isoDate("2026-03-24T17:00:00Z")), ("a", isoDate("2026-03-24T07:00:00Z"))]
    check("statistiche: due allenamenti nello stesso giorno, in ordine di orario", same(Statistics.workoutsByDay(two, date: { $0.1 }, calendar: rome).map { [$0.day, $0.items.map(\.0)] as [Any] }, [["2026-03-24", ["a", "b"]]]))
    for c in st["yearOverview"] as! [[String: Any]] { check("statistiche: anni", same(json(Statistics.yearOverview(dates, today: today, calendar: rome)), c["expected"])) }
    for c in st["monthGrid"] as! [[String: Any]] {
        let g = Statistics.monthGrid(year: int(c["year"])!, month: int(c["month"])!, first: .init(rawValue: c["first"] as! String)!)
        let flat = g.flatMap { $0 }
        let got: [String: Any] = ["rows": g.count, "firstDay": g[0][0].day, "lastDay": g.last!.last!.day, "inMonth": flat.filter(\.inMonth).count, "firstInMonth": flat.first { $0.inMonth }!.day]
        let consecutive = zip(flat, flat.dropFirst()).allSatisfy { Statistics.addDays($0.day, 1) == $1.day } && g.allSatisfy { $0.count == 7 }
        check("statistiche: mese \(c["first"]!) \(c["year"]!)-\(c["month"]!)", same(got, c["expected"]) && consecutive)
    }
    // giorno locale: 23:59 di domenica a Roma è ancora domenica; il lunedì a mezzanotte e mezza è già il lunedì
    check("statistiche: il giorno è quello locale, non UTC", ds.first { $0.id == "w2" }?.day == "2026-03-22" && ds.first { $0.id == "w1" }?.day == "2026-03-23")

    // ---- common/measurements.ts
    let me = load(measurements)
    func weighIns(_ raw: Any?) -> [Measurements.WeighIn] { (raw as! [[String: Any]]).map { .init(date: localDate($0["date"] as! String), weight: num($0["weight"])!) } }
    for c in me["weeks"] as! [[String: Any]] {
        let w = weighIns(c["entries"])
        check("misure: media settimanale, \(c["name"]!)", same(json(Measurements.weeklyAverages(w, calendar: rome)), c["weeks"]) && same(Measurements.weeklyTrend(w, calendar: rome), c["trend"]))
    }
    for c in me["last"] as! [[String: Any]] {
        let entries = (c["entries"] as! [[String: Any]]).map { e -> Measurements.Entry in
            var values: [String: Double] = [:]
            for (k, v) in e where k != "date" { values[k] = num(v) }
            return .init(date: localDate(e["date"] as! String), values: values)
        }
        check("misure: ultimo valore, \(c["name"]!)", same(Measurements.lastValues(entries), c["expected"]))
    }
    for c in me["lengths"] as! [[String: Any]] {
        let unit = Measurements.LengthUnit(rawValue: c["unit"] as! String)!
        if let cm = num(c["cm"]), let shown = num(c["shown"]) { check("misure: \(cm) cm in \(unit)", Measurements.lengthShown(cm, unit) == shown) }
        else { check("misure: \(c["typed"]!) \(unit) in cm", Measurements.lengthToCm(num(c["typed"])!, unit) == num(c["cm"])!) }
    }
    for c in me["photo"] as! [[String: Any]] {
        let doc = c["doc"] as! [String: Any], onAccount = (c["onAccount"] as! [String])
        var got = doc
        got["photo"] = Measurements.wirePhoto(doc["photo"] as? String, onAccount: onAccount.contains)
        check("misure: foto sul filo, \(c["name"]!)", same(got, c["wire"]))
    }
    for c in me["pull"] as! [[String: Any]] {
        let incoming = c["incoming"] as! [String: Any], local = c["local"] as? [String: Any]
        var got = incoming
        got["photo"] = Measurements.photoAfterPull(incoming: incoming["photo"] as? String, local: local?["photo"] as? String, onAccount: (c["onAccount"] as! [String]).contains)
        check("misure: foto dopo il pull, \(c["name"]!)", same(got, c["result"]))
    }
    check("misure: una voce ha contenuto se ha un valore, una foto o una nota non vuota",
          !Measurements.hasContent(values: [:], photo: nil, note: nil) && !Measurements.hasContent(values: [:], photo: nil, note: "  ")
          && Measurements.hasContent(values: [:], photo: nil, note: "x") && Measurements.hasContent(values: ["bodyFat": 0], photo: nil, note: nil) && Measurements.hasContent(values: [:], photo: "a", note: nil))

    // ---- common/volume.ts
    let vo = load(volume)
    for c in vo["bodyWeightOn"] as! [[String: Any]] {
        check("volume: peso del giorno, \(c["name"]!)", BodyVolume.bodyWeight(on: localDate(c["at"] as! String), weighIns(c["weighIns"]).map { .init(date: $0.date, weight: $0.weight) }) == num(c["expected"]))
    }
    for c in vo["sessions"] as! [[String: Any]] {
        let measures = c["measures"] as! [String: String]
        let sets = (c["sets"] as! [[String: Any]]).map { BodyVolume.SetIn(exercise: $0["exercise"] as? String, weight: num($0["weight"])!, reps: int($0["reps"])!, isWarmup: ($0["isWarmup"] as? Bool) ?? false) }
        let got = BodyVolume.sessionVolume(date: localDate(c["date"] as! String), sets: sets, measureOf: { Measure(raw: measures[$0]) },
                                           weighIns: weighIns(c["weighIns"]).map { .init(date: $0.date, weight: $0.weight) })
        check("volume: sessione, \(c["name"]!)", abs(got - num(c["expected"])!) < 1e-9, "\(got)")
    }
    // senza tipo di misura i numeri sono quelli di sempre, con o senza pesate
    let plain: [(Double, Int)] = [(60, 10), (100, 3), (0, 20), (22.5, 7), (0, 0), (1999, 1)]
    check("volume: tipi senza peso corporeo e senza pesate restano peso x ripetizioni", plain.allSatisfy { w, r in
        Measure.allCases.allSatisfy { m in BodyVolume.volume(weight: w, reps: r, measure: m, bodyKg: nil) == w * Double(r) }
            && [Measure.weightReps, .duration, .durationWeight, .distanceDuration, .weightDistance].allSatisfy { BodyVolume.volume(weight: w, reps: r, measure: $0, bodyKg: 80) == w * Double(r) }
    })

    print(failed == 0 ? "\n\(total) controlli di statistiche, esercizio, misure e volume passati." : "\n\(failed) controlli di statistiche, esercizio, misure e volume falliti su \(total).")
    return failed
}
