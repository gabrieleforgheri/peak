// Peso sollevato (7.2): i vettori di common/fixtures/lift.json, gli stessi di common/lift.test.ts, su LiftComparison.
import Foundation

func runLiftChecks(_ path: String) -> (total: Int, failed: Int) {
    let f = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
    var total = 0, failed = 0
    for c in f["cases"] as! [[String: Any]] {
        total += 1
        let v = (c["volume"] as! NSNumber).doubleValue
        let got = LiftComparison.of(volumeKg: v)
        let want = c["expected"] as? [String: Any]
        let ok = got == nil ? want == nil : (want?["object"] as? String == got!.object && (want?["count"] as? NSNumber)?.intValue == got!.count)
        if !ok { failed += 1; print("FAIL  lift: \(v) kg -> \(String(describing: got))") }
    }
    return (total, failed)
}

// Muscolo principale e secondari (6.7): common/fixtures/muscles-edit.json, gli stessi di common/muscles.test.ts, su MuscleEdit.
func runMuscleEditChecks(_ path: String) -> (total: Int, failed: Int) {
    let cases = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [[String: Any]]
    var failed = 0
    for c in cases {
        let before = c["before"] as! [String], m = c["muscle"] as! String
        let got = c["op"] as! String == "primary" ? MuscleEdit.withPrimary(before, m) : MuscleEdit.withSecondary(before, m)
        if got != c["after"] as! [String] { failed += 1; print("FAIL  muscoli: \(c["nome"] ?? "") -> \(got)") }
    }
    return (cases.count, failed)
}
