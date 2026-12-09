// Fasi 6, 7 e 10: gli stessi vettori di common/plan.test.ts (program-days), programs.test.ts, reports.test.ts e coach.test.ts.
import Foundation

private func rows(_ raw: Any?) -> [PlanRow] { (TemplateItems.parse([["exercise": UUID().uuidString, "rows": raw ?? []]]).first?.rows) ?? [] }
/// Le fixture usano id brevi («A»): qui diventano uuid, sempre gli stessi.
private func item(_ raw: [String: Any]) -> TemplateItem {
    var d = raw
    if UUID(uuidString: d["exercise"] as? String ?? "") == nil { d["exercise"] = "00000000-0000-4000-8000-0000000000AA" }
    return TemplateItems.parse([d])[0]
}

/// Gli allenamenti di una fixture (`exercises` + `workouts`) come riassunti, con il fuso di Roma.
private func digests(_ fx: [String: Any]) -> [Statistics.Digest] {
    let exercises = fx["exercises"] as! [String: [String: Any]]
    let groupOfMuscle: [String: String] = ["chest": "petto", "deltoids": "spalle", "trapezius": "schiena", "upperBack": "schiena", "lowerBack": "schiena", "abs": "core",
                                           "obliques": "core", "biceps": "braccia", "triceps": "braccia", "forearm": "braccia", "quadriceps": "gambe", "adductors": "gambe",
                                           "tibialis": "gambe", "gluteal": "gambe", "hamstring": "gambe", "calves": "gambe"]
    let lk = Statistics.Lookup(musclesOf: { exercises[$0]?["muscles"] as? [String] ?? [] }, groupOf: { exercises[$0]?["group"] as? String },
                               groupOfMuscle: { groupOfMuscle[$0] }, measureOf: { Measure(raw: exercises[$0]?["measure"] as? String) })
    return (fx["workouts"] as! [[String: Any]]).map { w in
        let sets = (w["sets"] as! [[String: Any]]).map {
            Statistics.SetIn(exercise: $0["exercise"] as? String, weight: num($0["weight"])!, reps: int($0["reps"])!, isWarmup: $0["isWarmup"] as? Bool ?? false,
                             seconds: int($0["seconds"]), distance: num($0["distance"]))
        }
        return Statistics.digest(.init(id: w["id"] as! String, date: isoDate(w["at"] as! String), seconds: int(w["seconds"])!, volume: nil, sets: sets), lk, calendar: rome)
    }
}

private func day(_ iso: Any?) -> String { Statistics.dayKey(isoDate(iso as! String), calendar: rome) }

func runCoachChecks(days: String, programs: String, reports: String, coach: String, catalog: String, statistics: String) -> (total: Int, failed: Int) {
    var total = 0, failed = 0
    func check(_ name: String, _ got: Any?, _ expected: Any?) {
        total += 1
        if same(got, expected) { print("  ok  \(name)") } else { failed += 1; print("FAIL  \(name)\n  avuto  \(String(describing: got))\n  atteso \(String(describing: expected))") }
    }

    // ---- program-days.json
    let pd = load(days)
    for c in pd["withRows"] as! [[String: Any]] {
        let got = Plan.withRows(item(c["item"] as! [String: Any]), rows(c["rows"]))
        check("serie del giorno: \(c["name"]!)", TemplateItems.json([got]), TemplateItems.json([item(c["expected"] as! [String: Any])]))
    }
    for c in pd["nextRow"] as! [[String: Any]] {
        check("aggiungi serie: \(c["name"]!)", json([Plan.nextRow(rows(c["rows"]), id: UUID(uuidString: c["id"] as! String)!)]), json(rows([c["expected"]!])))
    }
    for c in pd["place"] as! [[String: Any]] {
        let got = Plan.placeDays(order: c["order"] as! [String], days: (c["days"] as! [[Any]]).map { ($0[0] as! String, $0[1] as! String, int($0[2])!) },
                                 programs: (c["programs"] as! [[Any]]).map { ($0[0] as! String, $0[1] as! Bool) })
        check("giorni spostati: \(c["name"]!)", got.map { [$0.id, $0.program, $0.weekday, $0.sortIndex] as [Any] }, c["expected"])
    }

    // ---- programs-save.json
    let ps = load(programs)
    let programDay = try! JSONDecoder().decode(ProgramDay.self, from: JSONSerialization.data(withJSONObject: ps["giorno"]!))
    let ids = ps["esercizi"] as! [String: String]
    for lang in ["it", "en", "es"] {
        var n = 0
        let got = ReadyPrograms.items(programDay, exerciseOf: { ids[$0].flatMap(UUID.init(uuidString:)) }, lang: lang) { n += 1; return UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))! }
        check("programma salvato (\(lang))", TemplateItems.json(got), (ps["atteso"] as! [String: Any])[lang])
    }

    // ---- reports.json
    let fx = load(reports), ds = digests(fx)
    let records = (fx["records"] as! [[String: Any]]).map { r -> Reports.Record in
        let date = isoDate(r["at"] as! String)
        return .init(uuid: r["uuid"] as! String, exercise: r["exercise"] as! String, date: date.timeIntervalSince1970 * 1000, weight: num(r["weight"])!, reps: int(r["reps"])!,
                     seconds: int(r["seconds"]), distance: nil, day: Statistics.dayKey(date, calendar: rome))
    }
    func cases(_ k: String, _ of: [String: Any]) -> [[String: Any]] { of[k] as! [[String: Any]] }
    for c in cases("monthReport", fx) { check("report del mese: \(c["name"]!)", json(Reports.month(ds, records, c["month"] as! String, today: day(c["now"]))), c["expected"]) }
    for c in cases("yearReport", fx) { check("riepilogo dell'anno: \(c["name"]!)", json(Reports.year(ds, records, int(c["year"])!, today: day(c["now"]))), c["expected"]) }
    for c in cases("yearAvailable", fx) { check("riepilogo disponibile: \(c["year"]!) il \(c["now"]!)", Reports.yearAvailable(ds, int(c["year"])!, today: day(c["now"])), c["expected"]) }
    for c in cases("yearReportYears", fx) { check("anni con il riepilogo il \(c["now"]!)", Reports.years(ds, today: day(c["now"])), c["expected"]) }
    for (i, c) in cases("streak", fx).enumerated() { check("settimane di fila \(i)", Reports.longestStreak(c["days"] as! [String]).map { json($0) }, c["expected"]) }
    for c in cases("notices", fx) { check("avviso: \(c["name"]!)", json(Reports.notices(ds, seen: Set(c["seen"] as! [String]), today: day(c["now"]))), c["expected"]) }
    for c in cases("months", fx) { check("mese \(c["month"]!) + \(c["n"]!)", Reports.addMonths(c["month"] as! String, int(c["n"])!), c["expected"]) }

    // ---- coach.json
    let co = load(coach)
    let raw = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: catalog))) as! [[String: Any]]
    let entries = raw.map { Coach.Entry(id: $0["id"] as! String, equipment: $0["equipment"] as? String, measure: $0["measure"] as? String, muscles: $0["muscles"] as? [String] ?? [], niche: $0["niche"] as? Bool) }
    // `Onboarding.suggested`, che ha bisogno di SwiftData: la lista è la stessa, letta da common/onboarding.ts
    let source = try! String(contentsOfFile: "common/onboarding.ts", encoding: .utf8)
    let block = source[source.range(of: "SUGGESTED_MACHINES")!.upperBound..<source.range(of: "SUGGESTED_PRESELECTED")!.lowerBound]
    let suggested = Set(block.split(separator: "'").map(String.init).filter { id in entries.contains { $0.id == id } })
    for c in cases("generate", co) {
        let a = c["answers"] as! [String: Any]
        let answers = Coach.Answers(level: Coach.Level(rawValue: a["level"] as! String)!, goal: Coach.Goal(rawValue: a["goal"] as! String)!, equipment: a["equipment"] as! [String],
                                    days: int(a["days"])!, minutes: int(a["minutes"])!, focus: a["focus"] as! [String], excluded: a["excluded"] as? [String] ?? [], block: int(a["block"]) ?? 0,
                                    cardio: (a["cardio"] as? String).flatMap(Coach.Cardio.init(rawValue:)))
        let p = Coach.generate(answers, catalog: entries, suggested: suggested, owned: Set(c["owned"] as! [String]))
        let compact: [String: Any] = [
            "split": p.split.rawValue, "kinds": p.kinds.map(\.rawValue), "daysPerWeek": p.days.count, "name": ["it": p.it.name, "en": p.en.name, "es": p.es.name], "minutes": p.minutes, "weeklySets": p.weeklySets,
            "days": p.days.map { d in
                ["it": d.it, "en": d.en, "es": d.es ?? "", "icon": d.icon ?? "", "items": d.items.map { it -> [String: Any] in
                    let work = it.rows.filter { $0.type != .warmup }
                    var o: [String: Any] = ["catalog": it.catalog, "warmup": it.rows.count - work.count, "sets": work.count, "rest": it.rest ?? -1]
                    if let s = work[0].seconds { o["seconds"] = s } else { o["reps"] = [work[0].repsMin, work[0].repsMax] }
                    return o
                }] as [String: Any]
            }
        ]
        check("allenatore: \(c["name"]!)", compact, c["expected"])
    }
    let q = co["questions"] as! [String: Any]
    check("domande: posti", Coach.places.map { ["id": $0.id.rawValue, "equipment": $0.equipment] as [String: Any] }, q["places"])
    check("domande: gruppi da curare", Coach.focusGroups.map { ["id": $0.id.rawValue, "muscles": $0.muscles] as [String: Any] }, q["focusGroups"])
    check("domande: giorni, durate e consigliati", ["days": Coach.dayOptions, "minutes": Coach.minuteOptions, "recommendedDays": Coach.recommendedDays, "recommendedMinutes": Coach.recommendedMinutes] as [String: Any],
          ["days": q["days"]!, "minutes": q["minutes"]!, "recommendedDays": q["recommendedDays"]!, "recommendedMinutes": q["recommendedMinutes"]!])
    for c in q["placeOf"] as! [[String: Any]] { check("posto da attrezzi: \((c["equipment"] as! [String]).joined(separator: ","))", Coach.place(of: c["equipment"] as! [String])?.rawValue as Any? ?? NSNull(), c["expected"]) }
    for c in q["focusGroupOf"] as! [[String: Any]] { check("gruppo da muscoli: \((c["focus"] as! [String]).joined(separator: ","))", Coach.focusGroup(of: c["focus"] as! [String])?.rawValue as Any? ?? NSNull(), c["expected"]) }
    for c in cases("alternatives", co) {
        let e = c["exercise"] as! [String: Any], x = c["context"] as! [String: Any]
        check("alternative: \(c["name"]!)", Coach.alternatives(id: e["id"] as! String, muscles: e["muscles"] as! [String], equipment: e["equipment"] as? String, catalog: entries,
                                                               equipment: x["equipment"] as? [String], excluded: x["excluded"] as? [String] ?? [], inDay: x["inDay"] as? [String] ?? [],
                                                               owned: x["owned"] as? [String] ?? []), c["expected"])
    }
    for c in cases("loadStatus", co) {
        let range = c["range"] as? [Int] ?? [8, 12]
        let history = (c["history"] as! [[[String: Any]]]).map { $0.map { (weight: num($0["weight"])!, reps: int($0["reps"])!) } }
        check("etichetta del carico: \(c["name"]!)", Coach.loadStatus(history, range: range[0]...range[1]).rawValue, c["expected"])
    }
    for c in cases("coachWeek", co) {
        let s = c["coach"] as? [String: Any], start = (s?["startedAt"] as? String).map(isoDate), now = isoDate(c["now"] as! String)
        check("settimana dell'allenatore: \(c["name"]!)", ["week": Coach.week(startedAt: start, now: now, calendar: rome) as Any? ?? NSNull(), "block": Coach.block(startedAt: start, now: now, calendar: rome),
                                                           "deload": Coach.deloadWeek(startedAt: start, deload: s?["deload"] as? Bool ?? false, now: now, calendar: rome)] as [String: Any],
              ["week": c["week"]!, "block": c["block"]!, "deload": c["deload"]!])
    }
    for c in cases("deloadWeight", co) { check("scarico: \(c["weight"]!) kg a passi di \(c["step"]!)", Coach.deloadWeight(num(c["weight"])!, step: num(c["step"])!), c["expected"]) }
    for c in cases("deloadPlan", co) {
        let steps = c["steps"] as! [String: Any]
        let got = Coach.deloadPlan(TemplateItems.parse(c["plan"])) { id in steps[id.uuidString].map { $0 is NSNull ? nil : num($0) } ?? 0 }
        check("piano di scarico: \(c["name"]!)", TemplateItems.json(got), TemplateItems.json(TemplateItems.parse(c["expected"])))
    }
    let order = ["chest", "deltoids", "trapezius", "upperBack", "lowerBack", "abs", "obliques", "biceps", "triceps", "forearm", "quadriceps", "adductors", "tibialis", "gluteal", "hamstring", "calves"]
    let sds = digests(load(statistics))
    for c in cases("report", co) {
        check("report del programma: \(c["name"]!)", json(Coach.report(sds, weeklyGoal: int(c["weeklyGoal"])!, focus: c["focus"] as! [String], muscleOrder: order, today: day(c["now"]))), c["expected"])
    }
    return (total, failed)
}
