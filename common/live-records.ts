// Record in diretta (HEVY 1.15): alla spunta di una serie, quali tipi di record batte rispetto a tutto quello che c'era prima.
// Si calcola e non si salva; non tocca `deriveRecords` (i massimali, le medaglie e la serie «Cacciatore di record» restano come sempre).
// Fixture condivisa con Swift: fixtures/live-records.json.

import { EPSILON, counts, oneRepMax, type Measure, type Perf } from './domain.ts'

export const RECORD_KINDS = ['weight', 'oneRm', 'volume', 'reps', 'duration', 'distance'] as const
export type RecordKind = (typeof RECORD_KINDS)[number]

/** I tipi di record di un tipo di misura (`undefined` = peso x ripetizioni). Con l'aiuto (`assisted`) vale meno peso, non di piu'. */
export function recordKindsOf(measure: Measure | undefined): readonly RecordKind[] {
  switch (measure) {
    case undefined: case 'weighted': return ['weight', 'oneRm', 'volume']
    case 'assisted': return ['weight', 'reps']
    case 'reps': return ['reps']
    case 'duration': return ['duration']
    case 'durationWeight': return ['weight', 'duration']
    case 'distanceDuration': return ['distance']
    case 'weightDistance': return ['weight', 'distance']
  }
}

const valueOf = (kind: RecordKind, p: Perf): number => {
  switch (kind) {
    case 'weight': return p.weight
    case 'oneRm': return oneRepMax(p.weight, p.reps)
    case 'volume': return p.weight * p.reps
    case 'reps': return p.reps
    case 'duration': return p.seconds ?? 0
    case 'distance': return p.distance ?? 0
  }
}

/**
 * I tipi di record che `p` batte (strettamente) fra quelli del suo tipo di misura, rispetto a `prior`: le serie e i massimali
 * di prima, gia' filtrati da chi chiama (stesso esercizio e stessa linea a un braccio, niente riscaldamento ne' serie escluse).
 * Senza nessuna serie valida prima (la prima volta che fai l'esercizio) non c'e' nessun record da festeggiare: lista vuota.
 */
export function liveRecords(measure: Measure | undefined, p: Perf, prior: readonly Perf[]): RecordKind[] {
  const before = prior.filter((x) => counts(measure, x))
  if (!counts(measure, p) || before.length === 0) return []
  return recordKindsOf(measure).filter((kind) => {
    const v = valueOf(kind, p)
    if (kind === 'weight' && measure === 'assisted') return v < Math.min(...before.map((x) => x.weight)) - EPSILON
    return v > Math.max(...before.map((x) => valueOf(kind, x))) + EPSILON
  })
}
