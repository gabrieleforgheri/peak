import Foundation
import os

/// Volume di una sessione con il peso corporeo (HEVY 5.4). Gemello di `common/volume.ts`, provato sugli stessi vettori
/// (`common/fixtures/volume.json`).
///
/// Solo gli esercizi con tipo di misura reps / weighted / assisted usano il peso del giorno; tutti gli altri (anche senza tipo,
/// cioè ogni esercizio fatto finora) restano peso x ripetizioni, identico a prima. Senza nessuna pesata il conto è quello di prima.
enum BodyVolume {

    struct WeighIn { var date: Date; var weight: Double }

    /// Le pesate che `Workout.totalVolume` consulta: le rimette `Insights` a ogni salvataggio. Vuota = peso x ripetizioni come prima.
    static let weighIns = OSAllocatedUnfairLock<[WeighIn]>(initialState: [])

    /// Il peso corporeo di un giorno: l'ultima pesata fino a quell'istante (compreso), altrimenti la prima dopo, altrimenti nil.
    /// Si confrontano gli istanti, non i giorni di calendario: il risultato non dipende dal fuso del dispositivo.
    static func bodyWeight(on at: Date, _ weighIns: [WeighIn]) -> Double? {
        var before: WeighIn?, after: WeighIn?
        for w in weighIns {
            if w.date <= at { if before == nil || w.date > before!.date { before = w } }
            else if after == nil || w.date < after!.date { after = w }
        }
        return (before ?? after)?.weight
    }

    /// Il carico sollevato da una serie. `bodyKg` nil = nessuna pesata: peso x ripetizioni come prima.
    /// reps: corpo x rip; weighted: (corpo + zavorra) x rip; assisted: (corpo - assistenza) x rip, mai sotto zero.
    static func volume(weight: Double, reps: Int, measure: Measure, bodyKg: Double?) -> Double {
        guard let bodyKg else { return weight * Double(reps) }
        switch measure {
        case .reps: return bodyKg * Double(reps)
        case .weighted: return (bodyKg + weight) * Double(reps)
        case .assisted: return max(0, bodyKg - weight) * Double(reps)
        default: return weight * Double(reps)
        }
    }

    struct SetIn { var exercise: String?; var weight: Double; var reps: Int; var isWarmup: Bool }

    /// Il volume di una sessione: riscaldamento escluso, peso corporeo preso alla data dell'allenamento.
    static func sessionVolume(date: Date, sets: [SetIn], measureOf: (String) -> Measure, weighIns: [WeighIn]) -> Double {
        let body = bodyWeight(on: date, weighIns)
        return sets.reduce(0) { sum, s in
            sum + (s.isWarmup ? 0 : volume(weight: s.weight, reps: s.reps, measure: s.exercise.map(measureOf) ?? .weightReps, bodyKg: body))
        }
    }
}
