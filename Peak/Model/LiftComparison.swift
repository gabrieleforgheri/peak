import Foundation

/// Peso sollevato (7.2): l'oggetto più pesante che sta nel volume e quanti ne servirebbero. Gemella di `liftComparison` in
/// `common/stats.ts`, fixture `common/fixtures/lift.json` (la prova `scripts/check_records.sh`). I nomi si traducono nelle viste.
enum LiftComparison {
    /// Id e kg, dal più leggero.
    static let objects: [(id: String, kg: Double)] = [
        ("cat", 4), ("bicycle", 15), ("washer", 70), ("motorbike", 200), ("piano", 300),
        ("car", 1000), ("van", 3000), ("elephant", 5000), ("bus", 12000), ("whale", 100000)
    ]

    /// Sotto il più leggero, niente.
    static func of(volumeKg: Double) -> (object: String, count: Int)? {
        guard let o = objects.last(where: { $0.kg <= volumeKg }) else { return nil }
        return (o.id, Int((volumeKg / o.kg).rounded()))
    }
}
