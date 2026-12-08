// I vettori dell'allenamento in corso (HEVY 1.10, 1.11, 1.14, 1.15, 1.17): gli stessi file delle prove TypeScript (common/live.test.ts)
// sulle regole Swift di WorkoutTime, LiveRecords, Warmup, PlateNearest, SoundGain e Statistics.digest. Le chiama main.swift.
import Foundation

private func iso(_ text: String?) -> Date? {
    guard let text else { return nil }
    let withMs = ISO8601DateFormatter(); withMs.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter(); plain.formatOptions = [.withInternetDateTime]
    return withMs.date(from: text) ?? plain.date(from: text)
}

private func isoString(_ date: Date?) -> Any {
    guard let date else { return NSNull() }
    let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]
    return f.string(from: date)
}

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

/// Esegue tutti i vettori; restituisce quanti sono falliti. Il secondo numero è quanti controlli ha fatto.
func runLiveChecks(duration: String, liveRecords: String, warmup: String, plates: String, sound: String, warmupStats: String) -> (total: Int, failed: Int) {
    var total = 0, failed = 0
    func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        total += 1
        if ok { print("  ok  \(name)") } else { failed += 1; print("FAIL  \(name) \(detail())") }
    }

    // ---- 1.14 durata e pausa (common/stats.ts)
    let d = load(duration)
    func span(_ w: [String: Any]) -> (date: Date, endedAt: Date?, paused: Int, pausedAt: Date?) {
        (iso(w["date"] as? String)!, iso(w["endedAt"] as? String), int(w["paused"]) ?? 0, iso(w["pausedAt"] as? String))
    }
    for c in d["seconds"] as! [[String: Any]] {
        let w = span(c["w"] as! [String: Any])
        let got = WorkoutTime.seconds(date: w.date, endedAt: w.endedAt, paused: w.paused, pausedAt: w.pausedAt, now: iso(c["now"] as? String)!)
        check("durata: \(c["name"]!)", got == int(c["expected"])!, "\(got)")
    }
    for c in d["pause"] as! [[String: Any]] {
        let st = c["state"] as! [String: Any]
        let s = WorkoutTime.Pause(paused: int(st["paused"])!, pausedAt: iso(st["pausedAt"] as? String))
        let now = iso(c["now"] as? String)!
        let out = c["op"] as? String == "start" ? WorkoutTime.startPause(s, now: now) : WorkoutTime.endPause(s, now: now)
        var got: [String: Any] = ["paused": out.paused]
        if let at = out.pausedAt { got["pausedAt"] = isoString(at) }
        check("pausa: \(c["name"]!)", same(got, c["expected"]), "\(got)")
    }
    for c in d["edit"] as! [[String: Any]] {
        let w = span(c["w"] as! [String: Any])
        let e = c["edit"] as! [String: Any]
        let out = WorkoutTime.editTimes(date: w.date, endedAt: w.endedAt, paused: w.paused, pausedAt: w.pausedAt, newDate: iso(e["date"] as? String),
                                        newSeconds: int(e["seconds"]), now: iso(c["now"] as? String)!)
        check("modifica dei tempi: \(c["name"]!)", same(["date": isoString(out.date), "endedAt": isoString(out.endedAt)], c["expected"]), "\(out)")
    }

    // ---- 1.15 record in diretta (common/live-records.ts)
    for c in load(liveRecords)["kinds"] as! [[String: Any]] {
        func perf(_ p: [String: Any]) -> MaxRanking.Perf { .init(weight: num(p["weight"])!, reps: int(p["reps"])!, seconds: int(p["seconds"]), distance: num(p["distance"])) }
        let got = LiveRecords.records(Measure(raw: c["measure"] as? String), perf(c["p"] as! [String: Any]), prior: (c["prior"] as! [[String: Any]]).map(perf)).map(\.rawValue)
        check("record in diretta: \(c["name"]!)", got == c["expected"] as! [String], "\(got)")
    }

    // ---- 1.10 riscaldamento (common/domain.ts)
    for c in load(warmup)["plans"] as! [[String: Any]] {
        let steps = (c["steps"] as? [[String: Any]]).map { $0.map { Warmup.Setting(percent: int($0["percent"])!, reps: int($0["reps"])!) } } ?? Warmup.defaultSteps
        let got = Warmup.plan(for: Measure(raw: c["measure"] as? String), base: num(c["base"]), step: num(c["step"])!, steps: steps, bar: num(c["bar"]) ?? 0)
            .map { ["percent": Int(($0.percent * 100).rounded()), "reps": $0.reps, "weight": $0.weight] as [String: Any] }
        check("riscaldamento: \(c["name"]!)", same(got, c["expected"]), "\(got)")
    }

    // ---- 1.11 dischi (common/domain.ts)
    for c in load(plates)["nearest"] as! [[String: Any]] {
        let n = PlateNearest.near(total: num(c["total"])!, bar: num(c["bar"])!, plates: (c["plates"] as! [NSNumber]).map(\.doubleValue))
        var got: [String: Any] = ["nearest": n.nearest, "below": n.below, "exact": n.exact]
        got["above"] = n.above ?? NSNull()
        check("dischi, peso montabile più vicino: \(c["name"]!)", same(got, c["expected"]), "\(got)")
    }

    // ---- 1.17 suoni e riscaldamento nelle statistiche
    for c in load(sound)["gains"] as! [[String: Any]] {
        let volume = num(c["volume"]) ?? .nan
        let got = SoundGain.gain(SoundGain.Kind(rawValue: c["kind"] as! String)!, volume: volume)
        check("suoni: \(c["name"]!)", abs(got - num(c["expected"])!) < 1e-9, "\(got)")
    }
    let ws = load(warmupStats)
    let exercises = ws["exercises"] as! [String: [String: Any]]
    let groups = ["chest": "petto", "triceps": "braccia", "biceps": "braccia"]
    let lookup = Statistics.Lookup(musclesOf: { (exercises[$0]?["muscles"] as? [String]) ?? [] }, groupOf: { exercises[$0]?["group"] as? String },
                                   groupOfMuscle: { groups[$0] }, measureOf: { _ in .weightReps })
    let w = ws["workout"] as! [String: Any]
    let input = Statistics.WorkoutIn(id: w["id"] as! String, date: iso(w["at"] as? String)!, seconds: int(w["seconds"])!, volume: nil, sets: (w["sets"] as! [[String: Any]]).map {
        .init(exercise: $0["exercise"] as? String, weight: num($0["weight"])!, reps: int($0["reps"])!, isWarmup: ($0["isWarmup"] as? Bool) ?? false, seconds: nil, distance: nil)
    })
    for c in ws["cases"] as! [[String: Any]] {
        var got = json(Statistics.digest(input, lookup, warmupCounts: c["warmupInStats"] as! Bool)) as! [String: Any]
        for k in ["id", "date", "day", "seconds"] { got[k] = nil }
        check("riscaldamento nelle statistiche: \(c["name"]!)", same(got, c["expected"]), "\(got)")
    }
    return (total, failed)
}
