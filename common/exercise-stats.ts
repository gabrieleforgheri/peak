// La pagina dell'esercizio (HEVY.md fase 2): un punto per allenamento per ogni metrica, i record personali,
// il peso migliore per ripetizioni e il livello di forza. Logica pura: stessi risultati su web e iPhone
// (Peak/Model/ExerciseStats.swift), vettori di prova condivisi in fixtures/exercise-stats.json.
//
// Cosa conta: come per i massimali di sempre, solo le serie che non sono riscaldamento, non sono escluse dai record
// (`noRecord`) e valgono per il tipo di misura (`counts`). La linea a un braccio è separata: chi chiama passa solo le
// serie di UNA linea (a due o a un braccio), come fa `recordsByExercise`.
//
// Metriche per tipo di misura (la prima è quella mostrata di base). "S" = una per serie (nell'allenamento vale la
// migliore), "A" = somma dell'allenamento.
//
//   tipo               metriche
//   weightReps         maxWeight S, oneRm S, bestSetVolume S, sessionVolume A, totalReps A
//   weighted           come weightReps (maxWeight è la zavorra, anche 0)
//   reps               maxReps S, totalReps A
//   assisted           minAssist S (meno aiuto = meglio), maxReps S, totalReps A
//   duration           maxSeconds S, totalSeconds A
//   durationWeight     maxWeight S, maxSeconds S, totalSeconds A
//   distanceDuration   maxDistance S, bestSpeed S (km/h, servono distanza e tempo), totalDistance A
//   weightDistance     maxWeight S, maxDistance S, totalDistance A
//
// Record personali: `best` è il massimale di sempre (le regole di `deriveRecords`: stesso ordine di eventi, stesso
// `beatsFor`, quindi coincide con l'ultimo record automatico); poi, per tipo:
//   weightReps/weighted oneRm, bestSetVolume, sessionVolume · reps totalReps · assisted maxReps · duration totalSeconds
//   durationWeight maxSeconds · distanceDuration bestSpeed, totalDistance · weightDistance maxDistance
// A parità vince chi l'ha ottenuto per primo.
//
// Pesi in kg, distanze in metri, tempi in secondi: la conversione è solo nella vista.

import { beatsFor, counts, EPSILON, hasOneRm, oneRepMax, type Measure, type Perf } from './domain.ts'
import { floorSec } from './docs.ts'

/** Una serie con la data del suo allenamento: ciò che serve qui. */
export interface ExSet extends Perf {
  uuid: string; workout: string; workoutDate: number; createdAt: number; order: number
  isWarmup: boolean; noRecord: boolean
}
/** Un massimale scritto a mano: partecipa solo al `best`, come in `deriveRecords`. */
export interface ManualMax { uuid: string; date: number; weight: number; reps: number }

export type Metric =
  | 'maxWeight' | 'oneRm' | 'bestSetVolume' | 'sessionVolume' | 'totalReps' | 'maxReps' | 'minAssist'
  | 'maxSeconds' | 'totalSeconds' | 'maxDistance' | 'totalDistance' | 'bestSpeed'
/** Come si scrive il valore: kg (nell'unità scelta), kg x rip. (volume), numero, secondi, metri, km/h. */
export type MetricKind = 'weight' | 'volume' | 'reps' | 'seconds' | 'meters' | 'kmh'

export const METRIC_KIND: Record<Metric, MetricKind> = {
  maxWeight: 'weight', oneRm: 'weight', bestSetVolume: 'volume', sessionVolume: 'volume', totalReps: 'reps', maxReps: 'reps', minAssist: 'weight',
  maxSeconds: 'seconds', totalSeconds: 'seconds', maxDistance: 'meters', totalDistance: 'meters', bestSpeed: 'kmh',
}

type MeasureKey = Measure | 'weightReps'
const key = (m: Measure | undefined): MeasureKey => m ?? 'weightReps'

export const METRICS: Record<MeasureKey, readonly Metric[]> = {
  weightReps: ['maxWeight', 'oneRm', 'bestSetVolume', 'sessionVolume', 'totalReps'],
  weighted: ['maxWeight', 'oneRm', 'bestSetVolume', 'sessionVolume', 'totalReps'],
  reps: ['maxReps', 'totalReps'],
  assisted: ['minAssist', 'maxReps', 'totalReps'],
  duration: ['maxSeconds', 'totalSeconds'],
  durationWeight: ['maxWeight', 'maxSeconds', 'totalSeconds'],
  distanceDuration: ['maxDistance', 'bestSpeed', 'totalDistance'],
  weightDistance: ['maxWeight', 'maxDistance', 'totalDistance'],
}
export const metricsFor = (measure: Measure | undefined): readonly Metric[] => METRICS[key(measure)]

const SESSION = new Set<Metric>(['sessionVolume', 'totalReps', 'totalSeconds', 'totalDistance'])

/** Il valore di una serie per una metrica "S"; null se la serie non la produce (es. velocità senza tempo). */
function setScore(metric: Metric, s: Perf): number | null {
  const seconds = s.seconds ?? 0, distance = s.distance ?? 0
  switch (metric) {
    case 'maxWeight': case 'minAssist': return s.weight
    case 'oneRm': return oneRepMax(s.weight, s.reps)
    case 'bestSetVolume': return s.weight * s.reps
    case 'maxReps': return s.reps
    case 'maxSeconds': return seconds > 0 ? seconds : null
    case 'maxDistance': return distance > 0 ? distance : null
    case 'bestSpeed': return distance > 0 && seconds > 0 ? (distance / seconds) * 3.6 : null
    default: return null
  }
}
/** Il contributo di una serie a una metrica "A". */
function setPart(metric: Metric, s: Perf): number {
  switch (metric) {
    case 'sessionVolume': return s.weight * s.reps
    case 'totalReps': return s.reps
    case 'totalSeconds': return s.seconds ?? 0
    case 'totalDistance': return s.distance ?? 0
    default: return 0
  }
}

const usable = (measure: Measure | undefined, s: ExSet): boolean => !s.isWarmup && !s.noRecord && counts(measure, s)
const byTime = (a: ExSet, b: ExSet) => floorSec(a.createdAt) - floorSec(b.createdAt) || a.order - b.order || (a.uuid < b.uuid ? -1 : a.uuid > b.uuid ? 1 : 0)

// ---- un punto per allenamento ------------------------------------------------------------------------

export interface WorkoutPoint { workout: string; date: number; value: number }

/** Un punto per ogni allenamento in cui la metrica esiste, dal più vecchio al più recente. */
export function metricSeries(sets: readonly ExSet[], metric: Metric, measure?: Measure): WorkoutPoint[] {
  const per = new Map<string, { date: number; value: number | null }>()
  const session = SESSION.has(metric)
  const lowerIsBetter = metric === 'minAssist'
  for (const s of sets) {
    if (!usable(measure, s)) continue
    const cur = per.get(s.workout) ?? per.set(s.workout, { date: s.workoutDate, value: null }).get(s.workout)!
    if (session) { cur.value = (cur.value ?? 0) + setPart(metric, s); continue }
    const v = setScore(metric, s)
    if (v === null) continue
    if (cur.value === null || (lowerIsBetter ? v < cur.value : v > cur.value)) cur.value = v
  }
  const out: WorkoutPoint[] = []
  for (const [workout, p] of per) if (p.value !== null && (session ? p.value > 0 : true)) out.push({ workout, date: p.date, value: p.value })
  return out.sort((a, b) => a.date - b.date || (a.workout < b.workout ? -1 : a.workout > b.workout ? 1 : 0))
}

// ---- record personali --------------------------------------------------------------------------------

export type RecordKind = 'best' | Metric
export interface PersonalRecord {
  kind: RecordKind
  /** Il numero del record, nella sua unità (vedi `METRIC_KIND`; per `best`: `bestKind`). */
  value: number
  date: number
  /** La serie da cui viene (assente per un massimale scritto a mano e per i record di allenamento intero). */
  set: string | null
  workout: string | null
  weight: number; reps: number; seconds?: number; distance?: number
}

const EXTRAS: Record<MeasureKey, readonly Metric[]> = {
  weightReps: ['oneRm', 'bestSetVolume', 'sessionVolume'], weighted: ['oneRm', 'bestSetVolume', 'sessionVolume'],
  reps: ['totalReps'], assisted: ['maxReps'], duration: ['totalSeconds'], durationWeight: ['maxSeconds'],
  distanceDuration: ['bestSpeed', 'totalDistance'], weightDistance: ['maxDistance'],
}

/** Che cosa misura il numero di `best`: il peso, le ripetizioni, la durata o la distanza. */
export function bestKind(measure: Measure | undefined): Metric {
  switch (measure) {
    case 'reps': return 'maxReps'
    case 'duration': return 'maxSeconds'
    case 'distanceDuration': return 'maxDistance'
    case 'assisted': return 'minAssist'
    default: return 'maxWeight'
  }
}

/** I record della linea passata (a due o a un braccio): il massimale di sempre e gli altri del tipo, ognuno con la serie e l'allenamento. */
export function personalRecords(sets: readonly ExSet[], measure?: Measure, manual: readonly ManualMax[] = []): PersonalRecord[] {
  const out: PersonalRecord[] = []
  const valid = sets.filter((s) => usable(measure, s)).sort(byTime)

  // massimale di sempre: gli stessi eventi, nello stesso ordine, dello stesso confronto di deriveRecords
  type Ev = Perf & { t: number; manual: boolean; order: number; uuid: string; date: number; workout: string | null; set: string | null }
  const events: Ev[] = [
    ...manual.map((m): Ev => ({ t: floorSec(m.date), manual: true, order: 0, uuid: m.uuid, weight: m.weight, reps: m.reps, date: m.date, workout: null, set: null })),
    ...valid.map((s): Ev => ({ t: floorSec(s.createdAt), manual: false, order: s.order, uuid: s.uuid, weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance, date: s.createdAt, workout: s.workout, set: s.uuid })),
  ].sort((a, b) => a.t - b.t || Number(!a.manual) - Number(!b.manual) || a.order - b.order || (a.uuid < b.uuid ? -1 : a.uuid > b.uuid ? 1 : 0))
  let best: Ev | null = null
  for (const e of events) if (beatsFor(measure, e, best)) best = e
  if (best) {
    const kind = bestKind(measure)
    const value = kind === 'maxSeconds' ? best.seconds ?? 0 : kind === 'maxDistance' ? best.distance ?? 0 : kind === 'maxReps' ? best.reps : best.weight
    out.push({ kind: 'best', value, date: best.date, set: best.set, workout: best.workout, weight: best.weight, reps: best.reps, ...(best.seconds !== undefined ? { seconds: best.seconds } : {}), ...(best.distance !== undefined ? { distance: best.distance } : {}) })
  }

  for (const metric of EXTRAS[key(measure)]) {
    if (SESSION.has(metric)) {
      const top = metricSeries(valid, metric, measure).reduce<WorkoutPoint | null>((a, p) => (!a || p.value > a.value ? p : a), null)
      if (top) out.push({ kind: metric, value: top.value, date: top.date, set: null, workout: top.workout, weight: 0, reps: 0 })
      continue
    }
    let win: { s: ExSet; v: number } | null = null
    for (const s of valid) {
      const v = setScore(metric, s)
      if (v !== null && (!win || v > win.v)) win = { s, v }
    }
    if (win) out.push({ kind: metric, value: win.v, date: win.s.createdAt, set: win.s.uuid, workout: win.s.workout, weight: win.s.weight, reps: win.s.reps, ...(win.s.seconds !== undefined ? { seconds: win.s.seconds } : {}), ...(win.s.distance !== undefined ? { distance: win.s.distance } : {}) })
  }
  return out
}

// ---- peso migliore per ripetizioni -------------------------------------------------------------------

export interface RepsRow { reps: number; weight: number; set: string; workout: string; date: number }

/** Per ogni numero di ripetizioni fatte davvero (esattamente quelle), il peso più alto sollevato. Solo per i tipi con peso x ripetizioni. A parità, la serie più vecchia. */
export function repsTable(sets: readonly ExSet[], measure?: Measure): RepsRow[] {
  if (!hasOneRm(measure)) return []
  const rows = new Map<number, RepsRow>()
  for (const s of sets.filter((x) => usable(measure, x)).sort(byTime)) {
    const cur = rows.get(s.reps)
    if (!cur || s.weight > cur.weight + EPSILON) rows.set(s.reps, { reps: s.reps, weight: s.weight, set: s.uuid, workout: s.workout, date: s.createdAt })
  }
  return [...rows.values()].sort((a, b) => a.reps - b.reps)
}

/** Il miglior 1RM stimato fra le serie valide e i massimali scritti a mano; 0 se non c'è (o il tipo non ha 1RM). */
export function bestOneRm(sets: readonly ExSet[], measure?: Measure, manual: readonly ManualMax[] = []): number {
  if (!hasOneRm(measure)) return 0
  let top = 0
  for (const s of sets) if (usable(measure, s)) top = Math.max(top, oneRepMax(s.weight, s.reps))
  for (const m of manual) top = Math.max(top, oneRepMax(m.weight, m.reps))
  return top
}

// ---- livello di forza --------------------------------------------------------------------------------

export type Sex = 'm' | 'f'
/**
 * `strength.json`: soglie NOSTRE e approssimative, in multipli del peso corporeo, per l'1RM. Per ogni alzata e sesso, una
 * riga per fascia d'età (`ageBands` = età minima di ogni fascia): [intermedio, avanzato, élite] = il rapporto minimo per
 * arrivarci; sotto il primo si è principianti. Sono indicative: la UI lo dice.
 */
export interface StrengthTable { ageBands: number[]; lifts: Record<string, Record<Sex, number[][]>> }
export const LEVELS = ['beginner', 'intermediate', 'advanced', 'elite'] as const
export type Level = (typeof LEVELS)[number]

export interface StrengthResult {
  level: Level
  /** 1RM diviso il peso corporeo. */
  ratio: number
  /** Il livello dopo e quanti kg di 1RM servono per arrivarci; null se si è già élite. */
  next: { level: Level; kg: number } | null
}

const round2 = (x: number) => Math.round(x * 100) / 100

/** null se manca qualcosa (alzata non prevista, sesso o anno di nascita non scelti, peso corporeo, nessuna serie). `year` = l'anno di oggi. */
export function strengthLevel(
  table: StrengthTable, lift: string, sex: '' | Sex, birthYear: number, year: number, bodyKg: number, oneRmKg: number,
): StrengthResult | null {
  const rows = (sex === 'm' || sex === 'f') ? table.lifts[lift]?.[sex] : undefined
  if (!rows || !(birthYear >= 1900) || !(bodyKg > 0) || !(oneRmKg > 0)) return null
  const age = year - birthYear
  let band = 0
  table.ageBands.forEach((from, i) => { if (age >= from) band = i })
  const need = rows[band]
  if (!need) return null
  const ratio = oneRmKg / bodyKg
  const idx = need.filter((r) => ratio >= r).length
  return { level: LEVELS[idx], ratio: round2(ratio), next: idx < need.length ? { level: LEVELS[idx + 1], kg: round2(need[idx] * bodyKg) } : null }
}
