import Foundation

/// I nomi dei campi delle misure e il loro raggruppamento (coppie sinistra/destra affiancate). Come `measure-names.ts`.
enum MeasureNames {
    static func name(_ field: String) -> String {
        switch field {
        case "bodyFat": return "Massa grassa"
        case "leanMass": return "Massa magra"
        case "neck": return "Collo"
        case "shoulders": return "Spalle"
        case "chest": return "Petto"
        case "waist": return "Vita"
        case "abdomen": return "Addome"
        case "hips": return "Fianchi"
        case "bicepsL": return "Bicipite sinistro"
        case "bicepsR": return "Bicipite destro"
        case "forearmL": return "Avambraccio sinistro"
        case "forearmR": return "Avambraccio destro"
        case "thighL": return "Coscia sinistra"
        case "thighR": return "Coscia destra"
        case "calfL": return "Polpaccio sinistro"
        case "calfR": return "Polpaccio destro"
        default: return field
        }
    }

    /// Le lunghezze singole, poi le coppie (sinistra, destra) con il nome del muscolo.
    static let singles = ["neck", "shoulders", "chest", "waist", "abdomen", "hips"]
    static let pairs: [(name: String, left: String, right: String)] = [
        ("Bicipite", "bicepsL", "bicepsR"), ("Avambraccio", "forearmL", "forearmR"),
        ("Coscia", "thighL", "thighR"), ("Polpaccio", "calfL", "calfR"),
    ]
}
