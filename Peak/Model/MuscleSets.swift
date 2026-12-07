import Foundation

/// Serie per muscolo. Regola gemella di `setsByMuscle` in `common/stats.ts`, provata sugli stessi
/// vettori (`common/fixtures/stats.json`) da `scripts/check_records.sh`.
enum MuscleSets {

    /// Il primo muscolo dell'esercizio è il principale e prende 1 per serie, gli altri mezza ciascuno
    /// (un muscolo scritto due volte conta una volta, come principale). Il riscaldamento non conta, come nel volume.
    static func count(_ sets: [(muscles: [String], isWarmup: Bool)]) -> [String: Double] {
        var totals: [String: Double] = [:]
        for set in sets where !set.isWarmup {
            for muscle in Swift.Set(set.muscles) {
                totals[muscle, default: 0] += muscle == set.muscles.first ? 1 : 0.5
            }
        }
        return totals
    }
}
