import Foundation

/// I muscoli di un esercizio personalizzato: il primo è il principale, gli altri sono secondari (HEVY 6.7).
/// Come `withPrimary`/`withSecondary` in common/muscles.ts; vettori in common/fixtures/muscles-edit.json.
enum MuscleEdit {
    /// Tocco in modalità «principale»: `m` passa in testa (il vecchio principale resta fra i secondari); se lo è già, si toglie.
    static func withPrimary<M: Equatable>(_ muscles: [M], _ m: M) -> [M] {
        muscles.first == m ? Array(muscles.dropFirst()) : [m] + muscles.filter { $0 != m }
    }

    /// Tocco in modalità «secondari»: `m` entra in coda o esce; il principale non si toglie da qui.
    static func withSecondary<M: Equatable>(_ muscles: [M], _ m: M) -> [M] {
        muscles.first == m ? muscles : muscles.contains(m) ? muscles.filter { $0 != m } : muscles + [m]
    }
}
