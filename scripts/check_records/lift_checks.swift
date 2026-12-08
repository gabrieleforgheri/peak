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
