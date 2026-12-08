import Foundation

/// Primo avvio, fase 11 (HEVY.md 11.2-11.8): le regole pure del profilo. Gemella di `common/onboarding.ts`,
/// stessa fixture `common/fixtures/onboarding.json` (la prova `scripts/check_records.sh`).
enum ProfileFacts {
    /// Le risposte a «Come ci hai conosciuto?»: gli id vanno in `heardFrom`, i testi li mette la vista. "" = non risposto.
    static let heardFrom = ["friend", "social", "video", "web", "altstore", "other"]

    /// L'altezza si salva in cm interi (`height`, 0 = non detta). Limiti di `parseDoc`; le ruote ne usano un pezzo.
    static let heightRange = 50...260
    private static let cmPerInch = 2.54

    /// Piedi e pollici di un'altezza in cm (pollici interi, 0...11).
    static func feetInches(_ cm: Int) -> (ft: Int, inch: Int) {
        let total = Int((Double(cm) / cmPerInch).rounded())
        return (total / 12, total % 12)
    }

    /// I cm interi di piedi e pollici.
    static func centimeters(ft: Int, inch: Int) -> Int { Int((Double(ft * 12 + inch) * cmPerInch).rounded()) }

    /// I dati del profilo nell'ordine delle pagine. Le unità hanno sempre un valore, quindi non contano.
    enum Item: String, CaseIterable { case sex, birthYear, height, weight }

    /// Cosa manca: sesso "" e anno 0 = non detti, altezza 0 = non detta, nessuna pesata.
    static func missing(sex: String, birthYear: Int, height: Int, hasWeight: Bool) -> [Item] {
        Item.allCases.filter {
            switch $0 {
            case .sex: return sex.isEmpty
            case .birthYear: return birthYear == 0
            case .height: return height == 0
            case .weight: return !hasWeight
            }
        }
    }

    /// «Profilo completo al N %»: un quarto per ogni dato.
    static func percent(sex: String, birthYear: Int, height: Int, hasWeight: Bool) -> Int {
        let n = Item.allCases.count
        return Int((100 * Double(n - missing(sex: sex, birthYear: birthYear, height: height, hasWeight: hasWeight).count) / Double(n)).rounded())
    }
}
