import Foundation
import SwiftData

/// Una voce delle misure (HEVY 5.1): una per data, tutto facoltativo ma almeno un valore, una foto o una nota.
/// Lunghezze in cm, massa grassa in %, massa magra in kg, sempre: l'unità mostrata si sceglie solo nella vista.
/// Il peso corporeo resta in `BodyWeightEntry`. Documento `measurement` (stessi nomi di `MeasurementDoc` in common/docs.ts).
///
/// La foto dei progressi non sta qui: è un file sul dispositivo (`ProgressPhotos`) e qui resta solo il suo sha256.
/// Né la foto né il suo sha lasciano l'iPhone se `photosOnAccount` è spento (`SyncDocs`).
@Model
final class BodyMeasurement {
    var uuid: UUID = UUID()
    var date: Date = Date()
    var bodyFat: Double?
    var leanMass: Double?
    var neck: Double?
    var shoulders: Double?
    var chest: Double?
    var waist: Double?
    var abdomen: Double?
    var hips: Double?
    var bicepsL: Double?
    var bicepsR: Double?
    var forearmL: Double?
    var forearmR: Double?
    var thighL: Double?
    var thighR: Double?
    var calfL: Double?
    var calfR: Double?
    var note: String = ""
    /// sha256 del file della foto; vuoto = nessuna foto.
    var photoSha: String = ""

    init(date: Date = Date()) {
        self.uuid = UUID()
        self.date = date
    }

    /// Il valore di un campo (nomi di `Measurements.valueFields`).
    subscript(field: String) -> Double? {
        get {
            switch field {
            case "bodyFat": return bodyFat
            case "leanMass": return leanMass
            case "neck": return neck
            case "shoulders": return shoulders
            case "chest": return chest
            case "waist": return waist
            case "abdomen": return abdomen
            case "hips": return hips
            case "bicepsL": return bicepsL
            case "bicepsR": return bicepsR
            case "forearmL": return forearmL
            case "forearmR": return forearmR
            case "thighL": return thighL
            case "thighR": return thighR
            case "calfL": return calfL
            case "calfR": return calfR
            default: return nil
            }
        }
        set {
            switch field {
            case "bodyFat": bodyFat = newValue
            case "leanMass": leanMass = newValue
            case "neck": neck = newValue
            case "shoulders": shoulders = newValue
            case "chest": chest = newValue
            case "waist": waist = newValue
            case "abdomen": abdomen = newValue
            case "hips": hips = newValue
            case "bicepsL": bicepsL = newValue
            case "bicepsR": bicepsR = newValue
            case "forearmL": forearmL = newValue
            case "forearmR": forearmR = newValue
            case "thighL": thighL = newValue
            case "thighR": thighR = newValue
            case "calfL": calfL = newValue
            case "calfR": calfR = newValue
            default: break
            }
        }
    }

    /// I valori che ci sono, per campo.
    var values: [String: Double] {
        Measurements.valueFields.reduce(into: [:]) { out, f in if let v = self[f] { out[f] = v } }
    }

    var entry: Measurements.Entry { .init(date: date, values: values) }

    var hasContent: Bool { Measurements.hasContent(values: values, photo: photoSha, note: note) }
}
