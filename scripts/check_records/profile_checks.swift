// Primo avvio (fase 11): i vettori di common/fixtures/onboarding.json, gli stessi di common/onboarding.test.ts, su ProfileFacts.
import Foundation

func runProfileChecks(_ path: String) -> (total: Int, failed: Int) {
    let f = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
    var total = 0, failed = 0
    func check(_ ok: Bool, _ what: String) { total += 1; if !ok { failed += 1; print("FAIL  onboarding: \(what)") } }
    check(f["heardFrom"] as! [String] == ProfileFacts.heardFrom, "heardFrom")
    let h = f["height"] as! [String: Int]
    check(h["min"] == ProfileFacts.heightRange.lowerBound && h["max"] == ProfileFacts.heightRange.upperBound, "limiti dell'altezza")
    for v in f["heights"] as! [[String: Int]] {
        let r = ProfileFacts.feetInches(v["cm"]!)
        check(r.ft == v["ft"] && r.inch == v["inch"], "\(v["cm"]!) cm -> \(r.ft)' \(r.inch)\"")
    }
    for v in f["ftInToCm"] as! [[String: Int]] {
        check(ProfileFacts.centimeters(ft: v["ft"]!, inch: v["inch"]!) == v["cm"], "\(v["ft"]!)' \(v["inch"]!)\" -> cm")
    }
    for v in f["profile"] as! [[String: Any]] {
        let sex = v["sex"] as! String, year = v["birthYear"] as! Int, height = v["height"] as! Int, weight = v["hasWeight"] as! Bool
        let missing = ProfileFacts.missing(sex: sex, birthYear: year, height: height, hasWeight: weight).map(\.rawValue)
        check(missing == v["missing"] as! [String], "\(v["name"]!): mancano \(missing)")
        check(ProfileFacts.percent(sex: sex, birthYear: year, height: height, hasWeight: weight) == v["percent"] as! Int, "\(v["name"]!): percentuale")
    }
    return (total, failed)
}
