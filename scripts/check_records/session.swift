// I vettori di common/fixtures/session.json (la tabella delle serie) e le sezioni `superset` di plan.json, sulle regole Swift di
// Peak/Model/SessionTable.swift e PlanItems.swift. Gli id dei vettori sono parole («r1», «a2»): `SessionTable.syntheticID` li
// trasforma in UUID che si ordinano come le parole.
import Foundation

typealias JSON = [String: Any]

private let id = SessionTable.syntheticID

private func str(_ d: JSON, _ k: String) -> String? { d[k] as? String }
private func num(_ d: JSON, _ k: String) -> Double? { (d[k] as? NSNumber)?.doubleValue }
private func int(_ d: JSON, _ k: String) -> Int? { (d[k] as? NSNumber)?.intValue }
private func flag(_ d: JSON, _ k: String) -> Bool { (d[k] as? Bool) ?? false }
private func list(_ d: JSON, _ k: String) -> [JSON] { (d[k] as? [JSON]) ?? [] }

private func planRow(_ d: JSON) -> PlanRow {
    PlanRow(id: id(str(d, "id")!), type: PlanRowType(rawValue: str(d, "type") ?? "normal") ?? .normal, weight: num(d, "weight"),
            repsMin: int(d, "repsMin") ?? 0, repsMax: int(d, "repsMax") ?? 0, seconds: int(d, "seconds"), distance: num(d, "distance"))
}

private func item(_ d: JSON) -> TemplateItem {
    var i = TemplateItem(exercise: id(str(d, "exercise")!), sets: int(d, "sets") ?? 0, repsMin: int(d, "repsMin") ?? 0, repsMax: int(d, "repsMax") ?? 0, weight: num(d, "weight"))
    if d["rows"] != nil { i.rows = list(d, "rows").map(planRow) }
    i.rest = int(d, "rest")
    i.note = str(d, "note")
    i.superset = int(d, "superset")
    return i
}

private func set(_ d: JSON) -> SessionSet {
    SessionSet(uuid: id(str(d, "uuid")!), weight: num(d, "weight") ?? 0, reps: int(d, "reps") ?? 0, isWarmup: flag(d, "isWarmup"), order: int(d, "order") ?? 0,
               type: SetType(raw: str(d, "type") ?? ""), seconds: int(d, "seconds"), distance: num(d, "distance"), singleArm: flag(d, "singleArm"))
}

private func prevSet(_ d: JSON) -> PrevSession {
    PrevSession(set: set(d), workout: id(str(d, "workout")!), exercise: id(str(d, "exercise")!), createdAt: num(d, "createdAt") ?? 0)
}

private func measure(_ d: JSON) -> Measure? {
    guard let m = str(d, "measure") else { return Measure.weightReps }
    return Measure(rawValue: m) // un nome sbagliato nel vettore è un errore del vettore, non un caso da accettare
}

private func orderItems(_ d: JSON) -> [SessionTable.OrderItem] {
    list(d, "items").map { i in
        SessionTable.OrderItem(exercise: id(str(i, "exercise")!), superset: int(i, "superset"), rows: list(i, "rows").map {
            SessionTable.OrderRow(id: id(str($0, "id")!), done: flag($0, "done"), type: PlanRowType(rawValue: str($0, "type") ?? "normal") ?? .normal)
        })
    }
}

private func tickRow(_ d: JSON) -> SessionTable.TickRow {
    SessionTable.TickRow(type: PlanRowType(rawValue: str(d, "type") ?? "normal") ?? .normal, weight: num(d, "weight"),
                         repsMin: int(d, "repsMin") ?? 0, repsMax: int(d, "repsMax") ?? 0, seconds: int(d, "seconds"), distance: num(d, "distance"))
}

/// Esegue tutti i vettori; ritorna (provati, falliti).
func runSessionChecks(sessionPath: String, planPath: String) throws -> (total: Int, failed: Int) {
    let F = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: sessionPath))) as! JSON
    let P = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: planPath))) as! JSON
    var total = 0, failed = 0
    func check(_ section: String, _ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        total += 1
        if ok { print("  ok  \(section): \(name)") } else { failed += 1; print("FAIL  \(section): \(name) \(detail())") }
    }
    func cases(_ k: String) -> [JSON] { list(F, k) }

    for c in cases("tableRows") {
        let got = SessionTable.tableRows(item(c["item"] as! JSON), list(c, "sets").map(set))
        let want = list(c, "expected").map { e -> (UUID, SessionTable.Kind, UUID?) in
            let kind: SessionTable.Kind = str(e, "kind") == "plan" ? .plan : str(e, "kind") == "extra" ? .extra : .virtual
            return (id(str(e, "id")!), kind, str(e, "set").map(id))
        }
        let ok = got.count == want.count && zip(got, want).allSatisfy { $0.id == $1.0 && $0.kind == $1.1 && $0.set?.uuid == $1.2 }
        check("tableRows", str(c, "name")!, ok, "\(got.map { "\($0.kind)" })")
    }

    for c in cases("rowTypes") {
        let rows = list(c, "rows").map { x -> SessionTable.Row in
            let rowType = PlanRowType(rawValue: str(x, "row")!)!
            var s: SessionSet?
            if let t = str(x, "set") {
                s = SessionSet(uuid: id("x"), weight: 1, reps: 1, isWarmup: t == "warmup", order: 0, type: t == "failure" || t == "drop" ? SetType(raw: t) : .normal)
            }
            return SessionTable.Row(id: id("x"), kind: .plan, row: PlanRow(id: id("x"), type: rowType, weight: nil), set: s)
        }
        check("rowType", str(c, "name")!, rows.map { SessionTable.rowType($0).rawValue } == (c["expected"] as! [String]))
    }

    for c in cases("labels") {
        let types = (c["types"] as! [String]).map { PlanRowType(rawValue: $0)! }
        check("rowLabels", str(c, "name")!, SessionTable.rowLabels(types) == (c["expected"] as! [String]))
    }

    for c in cases("convert") {
        let ids = (c["ids"] as? [String] ?? []).map(id)
        let got = SessionTable.convertRows(item(c["item"] as! JSON), list(c, "sets").map(set), ids: ids)
        check("convertRows", str(c, "name")!, got == list(c, "expected").map(planRow), "\(got)")
    }

    for c in cases("previousWorkout") {
        let cur = c["current"] as! JSON
        let workouts = list(c, "workouts").map { PrevWorkout(uuid: id(str($0, "uuid")!), date: num($0, "date") ?? 0, template: str($0, "template") ?? "", ended: flag($0, "ended")) }
        let got = SessionTable.previousWorkout(exercise: id(str(c, "exercise")!), current: (id(str(cur, "uuid")!), str(cur, "template") ?? ""), workouts: workouts,
                                               sets: list(c, "sets").map(prevSet), fromTemplate: str(c, "from") == "template")
        check("previousWorkout", str(c, "name")!, got == str(c, "expected").map(id), "\(String(describing: got))")
    }
    for c in cases("previousSets") {
        let got = SessionTable.previousSets(exercise: id(str(c, "exercise")!), workout: str(c, "workout").map(id), sets: list(c, "sets").map(prevSet)).map(\.set.uuid)
        check("previousSets", str(c, "name")!, got == (c["expected"] as! [String]).map(id))
    }
    for c in cases("previousRows") {
        let lines = list(c, "lines").map { (warmup: flag($0, "warmup"), arm: flag($0, "arm")) }
        let got = SessionTable.previousRows(list(c, "prev").map(prevSet), lines: lines).map { $0?.set.uuid }
        check("previousRows", str(c, "name")!, got == (c["expected"] as! [Any]).map { ($0 as? String).map(id) })
    }
    for c in cases("prefill") {
        let ids = (c["ids"] as? [String] ?? []).map(id)
        let got = SessionTable.prefillRows(list(c, "prev").map { set($0) }, ids: ids)
        check("prefillRows", str(c, "name")!, got == list(c, "expected").map(planRow), "\(got)")
    }

    for c in cases("restFor") {
        let i = c["in"] as! JSON
        let got = SessionTable.restFor(planRest: int(i, "planRest"), restOff: flag(i, "restOff"), exerciseRest: int(i, "exerciseRest") ?? 0, general: int(i, "general") ?? 0,
                                       isWarmup: flag(c, "warmup"), warmupPercent: int(c, "percent") ?? 0)
        check("restFor", str(c, "name")!, got == int(c, "expected"), "\(got)")
    }

    for c in cases("rowOrder") {
        let got = SessionTable.rowOrder(orderItems(c))
        let want = list(c, "expected").map { (id(str($0, "rowId")!), int($0, "group")!, int($0, "round")!) }
        check("rowOrder", str(c, "name")!, got.count == want.count && zip(got, want).allSatisfy { $0.rowID == $1.0 && $0.group == $1.1 && $0.round == $1.2 })
    }
    for c in cases("nextRow") {
        let got = SessionTable.nextRow(SessionTable.rowOrder(orderItems(c)), after: str(c, "after").map(id))?.rowID
        check("nextRow", str(c, "name")!, got == str(c, "expected").map(id))
    }
    for c in cases("restStarts") {
        check("restStarts", str(c, "name")!, SessionTable.restStarts(SessionTable.rowOrder(orderItems(c)), rowID: id(str(c, "row")!)) == flag(c, "expected"))
    }

    for c in cases("tickValues") {
        func ref(_ k: String) -> SessionTable.TickRef? { (c[k] as? JSON).map { SessionTable.TickRef(weight: num($0, "weight") ?? 0, reps: int($0, "reps") ?? 0, seconds: int($0, "seconds"), distance: num($0, "distance")) } }
        let hint = (c["hint"] as? JSON).map { SessionTable.Hint(weight: num($0, "weight"), reps: int($0, "reps")) }
        let got = SessionTable.tickValues(measure(c)!, tickRow(c["row"] as! JSON), prev: ref("prev"), hint: hint)
        let e = c["expected"] as! JSON
        let want: SessionTable.Tick
        if let m = str(e, "missing") { want = .missing(SessionTable.Field(rawValue: m)!) }
        else { want = .values(weight: num(e, "weight") ?? 0, reps: int(e, "reps") ?? 0, seconds: int(e, "seconds"), distance: num(e, "distance")) }
        check("tickValues", str(c, "name")!, got == want, "\(got) <> \(want)")
    }

    for c in cases("columns") {
        let m = measure(c)!
        check("columnsOf", str(c, "measure") ?? "weightReps", SessionTable.columnsOf(m).map(\.rawValue) == (c["expected"] as! [String]))
    }

    // plan.json, sezione superset: le righe sono coppie [esercizio, numero]
    for c in list(P, "superset") {
        func items(_ k: String) -> [TemplateItem] {
            (c[k] as! [[Any]]).map { var i = TemplateItem(exercise: id($0[0] as! String)); i.superset = ($0[1] as? NSNumber)?.intValue; return i }
        }
        let got: [TemplateItem]
        if let join = c["join"] as? [String] { got = Plan.joiningSuperset(items("items"), join.map(id)) }
        else if let gone = c["remove"] as? String { got = Plan.removing(items("items"), id(gone)) }
        else { got = Plan.leavingSuperset(items("items"), id(c["leave"] as! String)) }
        let want = (c["expected"] as! [[Any]]).map { (id($0[0] as! String), ($0[1] as? NSNumber)?.intValue) }
        check("superset", str(c, "name")!, got.count == want.count && zip(got, want).allSatisfy { $0.exercise == $1.0 && $0.superset == $1.1 }, "\(got.map(\.superset))")
    }
    return (total, failed)
}
