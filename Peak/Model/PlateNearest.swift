import Foundation

/// Il carico montabile più vicino (HEVY 1.11), quando il peso scritto non si può fare con i dischi che hai.
/// Gemello di `nearestLoadable` in common/domain.ts, fixture common/fixtures/plates.json (la legge `scripts/check_records.sh`).
enum PlateNearest {

    struct Near: Equatable {
        /// Il carico totale più vicino che si può montare con questi dischi (a pari distanza il più basso).
        var nearest: Double
        /// Il più alto montabile che non supera `total`, e il più basso che non scende sotto (nil = nessun disco abbastanza grande).
        var below: Double
        var above: Double?
        var exact: Bool
    }

    private static func round2(_ x: Double) -> Double { (x * 100).rounded() / 100 }

    /// Si cercano le somme per lato con al massimo 6 dischi per taglia (come `Plates.load`). Sotto la sbarra non si scende.
    /// Pesi nell'unità di `total` (kg, o lb se così si mostra: bar e dischi vanno nella stessa unità).
    static func near(total: Double, bar: Double, plates: [Double]) -> Near {
        func cents(_ x: Double) -> Int { Int((x * 100).rounded()) }
        let start = cents(max(0, (total - bar) / 2))
        var sizes: [Int] = []
        for p in plates.map(cents) where p > 0 && !sizes.contains(p) { sizes.append(p) }
        let cap = start + (sizes.min() ?? 0)
        var sums: Set<Int> = [0]
        for p in sizes {
            var next = sums
            for s in sums {
                var k = 1
                while k <= 6 && s + k * p <= cap { next.insert(s + k * p); k += 1 }
            }
            sums = next
        }
        var low = 0
        var high: Int?
        for s in sums {
            if s <= start && s > low { low = s }
            if s >= start && (high == nil || s < high!) { high = s }
        }
        func totalOf(_ perSide: Int) -> Double { round2(bar + Double(2 * perSide) / 100) }
        let below = totalOf(low)
        let above = high.map(totalOf)
        let exact = low == start && total >= bar - 0.005
        let nearest = above.map { $0 - total < total - below ? $0 : below } ?? below
        return Near(nearest: nearest, below: below, above: above, exact: exact)
    }
}
