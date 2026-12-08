// Volume di una sessione con il peso corporeo (HEVY 5.4). Fixture condivisa con Swift: fixtures/volume.json.
//
// Solo gli esercizi con `measure` reps / weighted / assisted usano il peso del giorno; tutti gli altri (anche senza `measure`,
// cioe' ogni esercizio fatto finora) restano peso x ripetizioni, identico a prima. Senza nessuna pesata il conto e' quello di prima.

import type { Measure } from './domain.ts'

export interface WeighIn { date: number; weight: number }

/**
 * Il peso corporeo di un giorno: l'ultima pesata fino a quell'istante (`at` compreso), altrimenti la prima dopo, altrimenti null.
 * Si confrontano gli istanti, non i giorni di calendario: cosi' il risultato non dipende dal fuso del dispositivo.
 */
export function bodyWeightOn(weighIns: readonly WeighIn[], at: number): number | null {
  let before: WeighIn | null = null
  let after: WeighIn | null = null
  for (const w of weighIns) {
    if (w.date <= at) { if (!before || w.date > before.date) before = w }
    else if (!after || w.date < after.date) after = w
  }
  return (before ?? after)?.weight ?? null
}

/**
 * Il carico sollevato da una serie. `bodyKg` null = nessuna pesata: peso x ripetizioni come prima.
 * reps: corpo x rip; weighted: (corpo + zavorra) x rip; assisted: (corpo - assistenza) x rip, mai sotto zero.
 */
export function volumeOf(set: { weight: number; reps: number }, measure: Measure | undefined, bodyKg: number | null): number {
  if (bodyKg === null) return set.weight * set.reps
  switch (measure) {
    case 'reps': return bodyKg * set.reps
    case 'weighted': return (bodyKg + set.weight) * set.reps
    case 'assisted': return Math.max(0, bodyKg - set.weight) * set.reps
    default: return set.weight * set.reps
  }
}

/** Il volume di una sessione: riscaldamento escluso, peso corporeo preso alla data dell'allenamento. */
export function sessionVolume(
  workout: { date: number; sets: readonly { exercise: string | null; weight: number; reps: number; isWarmup: boolean }[] },
  measureOf: (exercise: string) => Measure | undefined, weighIns: readonly WeighIn[],
): number {
  const body = bodyWeightOn(weighIns, workout.date)
  return workout.sets.reduce((sum, s) => sum + (s.isWarmup ? 0 : volumeOf(s, s.exercise ? measureOf(s.exercise) : undefined, body)), 0)
}
