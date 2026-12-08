// Calcoli della pagina Statistiche, di «Me» e del Calendario (fase 3 e 4.1/4.5 di HEVY.md). Funzioni pure, senza store.
//
// Giorni e settimane sono quelli del calendario locale (come il resto dell'app): un giorno è una stringa 'AAAA-MM-GG' del fuso del
// runtime, quindi un allenamento alle 23:59 resta di quel giorno e il cambio dell'ora legale non sposta nulla (le differenze fra
// giorni si fanno su Date.UTC). Le settimane partono da lunedì; solo il Calendario può partire da domenica o sabato (`WeekStart`).
// Vettori di prova condivisi con Swift: fixtures/statistics.json (fuso Europe/Rome, istanti in ISO).
//
// Si digerisce una volta ogni allenamento (`digestWorkout`) e tutto il resto lavora sui riassunti: con 2000 allenamenti le
// pagine non rifanno il giro delle serie a ogni ridisegno.

import { MUSCLE_GROUPS, type MuscleGroup } from './docs.ts'
import { oneRepMax, round2, type Measure } from './domain.ts'
import { isMuscle, MUSCLE_INFO } from './muscle-info.ts'
import { setVolume, setsByMuscle, workoutVolume } from './stats.ts'

export const DAY_MS = 86_400_000

// ---- giorni locali -----------------------------------------------------------------------------

const pad = (n: number): string => String(n).padStart(2, '0')

/** Il giorno locale di un istante: 'AAAA-MM-GG'. */
export function dayKey(ms: number): string {
  const d = new Date(ms)
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
}

/** La mezzanotte locale di un giorno 'AAAA-MM-GG'. */
export function localDate(day: string): Date {
  const [y, m, d] = day.split('-').map(Number)
  return new Date(y!, m! - 1, d!)
}

/** Il giorno `n` giorni dopo (prima, se negativo): sul calendario, non a multipli di 24 ore. */
export function addDays(day: string, n: number): string {
  const d = localDate(day)
  d.setDate(d.getDate() + n)
  return dayKey(d.getTime())
}

/** Giorni di calendario da `a` a `b` (negativo se `b` viene prima). Su Date.UTC: l'ora legale non lo cambia. */
export function daysBetween(a: string, b: string): number {
  const [ya, ma, da] = a.split('-').map(Number)
  const [yb, mb, db] = b.split('-').map(Number)
  return Math.round((Date.UTC(yb!, mb! - 1, db!) - Date.UTC(ya!, ma! - 1, da!)) / DAY_MS)
}

/** Da che giorno della settimana parte il calendario. Solo il Calendario lo usa: serie di settimane, obiettivo e statistiche restano da lunedì. */
export type WeekStart = 'mon' | 'sun' | 'sat'
export const WEEK_STARTS: readonly WeekStart[] = ['mon', 'sun', 'sat']
const FIRST_DOW: Record<WeekStart, number> = { mon: 1, sun: 0, sat: 6 }

/** Il primo giorno della settimana che contiene `day`. */
export function startOfWeek(day: string, first: WeekStart = 'mon'): string {
  const back = (localDate(day).getDay() - FIRST_DOW[first] + 7) % 7
  return addDays(day, -back)
}

export type Bucket = 'week' | 'month' | 'year'
export const BUCKETS: readonly Bucket[] = ['week', 'month', 'year']

/** Il primo giorno della settimana (lunedì), del mese o dell'anno di `day`. */
export function bucketStart(day: string, bucket: Bucket): string {
  return bucket === 'week' ? startOfWeek(day) : bucket === 'month' ? `${day.slice(0, 7)}-01` : `${day.slice(0, 4)}-01-01`
}

/** L'inizio del gruppo dopo quello che comincia in `start`. */
export function nextBucket(start: string, bucket: Bucket): string {
  if (bucket === 'week') return addDays(start, 7)
  const y = Number(start.slice(0, 4)), m = Number(start.slice(5, 7))
  if (bucket === 'year') return `${y + 1}-01-01`
  return m === 12 ? `${y + 1}-01-01` : `${y}-${pad(m + 1)}-01`
}

// ---- il riassunto di un allenamento -------------------------------------------------------------

export interface StatsSetIn { exercise: string | null; weight: number; reps: number; isWarmup: boolean; seconds?: number; distance?: number }
/** `seconds`: la durata dell'allenamento (0 se non è finito o non si sa). */
/** `volume`: se chi chiama ce l'ha già (col peso corporeo, `volume.ts`); assente = peso x ripetizioni. */
export interface StatsWorkoutIn { id: string; date: number; seconds: number; volume?: number; sets: StatsSetIn[] }
export interface StatsLookup {
  /** I muscoli dell'esercizio, il principale per primo (vuoto = non si sa). */
  musclesOf(exercise: string): readonly string[]
  groupOf(exercise: string): MuscleGroup | undefined
  /** Assente = peso e ripetizioni. */
  measureOf(exercise: string): Measure | undefined
}

export interface WorkoutDigest {
  id: string
  date: number
  day: string
  seconds: number
  volume: number
  /** Ripetizioni delle serie vere (riscaldamento escluso). */
  reps: number
  /** Serie vere, una per una. */
  sets: number
  /** Serie per muscolo: 1 al principale, mezza ai secondari (`setsByMuscle`). Solo i muscoli toccati. */
  muscles: Record<string, number>
  /** Serie per gruppo, con la stessa regola; un esercizio senza muscoli dà 1 al suo gruppo. */
  groups: Record<string, number>
  /** Per esercizio: le serie vere e il valore migliore (`progressMetric`, a due decimali). */
  exercises: Record<string, { sets: number; best: number }>
}

/**
 * Il valore con cui si confrontano due allenamenti dello stesso esercizio, più alto = meglio.
 * Peso x ripetizioni e zavorra: il massimale stimato (Epley). Con aiuto: 200 meno il peso dell'aiuto. Ripetizioni: le ripetizioni.
 * Durata: i secondi. Durata con peso: peso x secondi (senza peso, i secondi). Distanza e tempo: la velocità in m/s (senza tempo, la distanza).
 * Peso e distanza: peso x metri (senza peso, i metri). 0 = serie senza valore.
 */
export function progressMetric(measure: Measure | undefined, s: { weight: number; reps: number; seconds?: number; distance?: number }): number {
  const sec = s.seconds ?? 0, dist = s.distance ?? 0
  switch (measure) {
    case undefined: case 'weighted': return oneRepMax(s.weight, s.reps)
    case 'assisted': return s.reps > 0 ? Math.max(0, 200 - s.weight) : 0
    case 'reps': return s.reps
    case 'duration': return sec
    case 'durationWeight': return s.weight > 0 ? s.weight * sec : sec
    case 'distanceDuration': return sec > 0 && dist > 0 ? dist / sec : dist
    case 'weightDistance': return s.weight > 0 ? s.weight * dist : dist
  }
}

/**
 * `warmupCounts` (impostazione `warmupInStats`): il riscaldamento entra nel volume, nelle ripetizioni e nel numero di serie (per muscolo, per gruppo
 * e per esercizio) dei grafici. Mai nel «miglior valore» (`best`): i record, le medaglie, la serie di settimane e le classifiche non passano da qui.
 * Il volume del riscaldamento e' peso x ripetizioni; `volume` dato da chi chiama e' solo quello delle serie vere.
 */
export function digestWorkout(w: StatsWorkoutIn, lk: StatsLookup, warmupCounts = false): WorkoutDigest {
  const working = w.sets.filter((s) => !s.isWarmup)
  const counted = warmupCounts ? w.sets : working
  const muscles = setsByMuscle(counted.flatMap((s) => (s.exercise ? [{ muscles: lk.musclesOf(s.exercise), isWarmup: false }] : [])))
  const groups: Record<string, number> = {}
  const exercises: Record<string, { sets: number; best: number }> = {}
  for (const s of counted) {
    if (!s.exercise) continue
    const ms = lk.musclesOf(s.exercise)
    const known = [...new Set(ms)].filter(isMuscle)
    if (known.length) for (const m of known) groups[MUSCLE_INFO[m].group] = (groups[MUSCLE_INFO[m].group] ?? 0) + (m === ms[0] ? 1 : 0.5)
    else { const g = lk.groupOf(s.exercise); if (g) groups[g] = (groups[g] ?? 0) + 1 }
    if (s.isWarmup) continue
    const e = exercises[s.exercise] ?? (exercises[s.exercise] = { sets: 0, best: 0 })
    e.sets++
    e.best = Math.max(e.best, round2(progressMetric(lk.measureOf(s.exercise), s)))
  }
  // il riscaldamento di un esercizio fatto conta nelle sue serie; un esercizio con solo riscaldamento non compare
  if (warmupCounts) for (const s of w.sets) if (s.isWarmup && s.exercise && exercises[s.exercise]) exercises[s.exercise]!.sets++
  const warmupVolume = warmupCounts ? w.sets.reduce((v, s) => v + (s.isWarmup ? setVolume(s) : 0), 0) : 0
  return {
    id: w.id, date: w.date, day: dayKey(w.date), seconds: Math.max(0, w.seconds), volume: (w.volume ?? workoutVolume(w)) + warmupVolume,
    reps: counted.reduce((n, s) => n + s.reps, 0), sets: counted.length, muscles, groups, exercises,
  }
}

// ---- 3.1 attività per settimana -----------------------------------------------------------------

export interface ActivityWeek { week: string; workouts: number; seconds: number; volume: number; reps: number }

/** Le ultime `weeks` settimane (lunedì), dalla più vecchia a questa, anche vuote. `week` è il lunedì. */
export function weeklyActivity(ds: readonly WorkoutDigest[], weeks = 12, now = Date.now()): ActivityWeek[] {
  const last = startOfWeek(dayKey(now))
  const out: ActivityWeek[] = Array.from({ length: weeks }, (_, i) => ({ week: addDays(last, -7 * (weeks - 1 - i)), workouts: 0, seconds: 0, volume: 0, reps: 0 }))
  const at = new Map(out.map((w, i) => [w.week, i]))
  for (const d of ds) {
    const i = at.get(startOfWeek(d.day))
    if (i === undefined) continue
    const w = out[i]!
    w.workouts++; w.seconds += d.seconds; w.volume += d.volume; w.reps += d.reps
  }
  return out
}

// ---- 3.3 serie per muscolo nel tempo ------------------------------------------------------------

/**
 * La fascia di serie consigliate per muscolo a settimana (verde nel grafico). Per mese e anno si moltiplica per i giorni / 7.
 * È una indicazione di massima: 10-20 serie a settimana per muscolo è l'intervallo che le linee guida di allenamento citano
 * di solito per chi cerca ipertrofia. Una sola costante, qui; l'iPhone la prende dalla fixture.
 */
export const RECOMMENDED_WEEKLY_SETS: readonly [number, number] = [10, 20]

export function recommendedBand(start: string, bucket: Bucket): [number, number] {
  const days = daysBetween(start, nextBucket(start, bucket))
  return [(RECOMMENDED_WEEKLY_SETS[0] * days) / 7, (RECOMMENDED_WEEKLY_SETS[1] * days) / 7]
}

export interface SetsOverTime {
  /** L'inizio di ogni gruppo (lunedì, primo del mese, primo dell'anno), dal più vecchio a quello di oggi. */
  buckets: string[]
  /** Per ogni muscolo toccato, le serie in ogni gruppo (stessa lunghezza di `buckets`). */
  series: Record<string, number[]>
  totals: Record<string, number>
}

/**
 * Serie per muscolo per settimana, mese o anno. `from` null = dal primo allenamento; il primo gruppo è quello che contiene `from`
 * (i suoi allenamenti contano tutti). Gli allenamenti in giorni futuri non contano.
 */
export function setsOverTime(ds: readonly WorkoutDigest[], bucket: Bucket, from: string | null, now = Date.now()): SetsOverTime {
  const today = dayKey(now)
  let first = from
  if (first === null) for (const d of ds) if (d.day <= today && (first === null || d.day < first)) first = d.day
  const buckets: string[] = []
  for (let b = bucketStart(first ?? today, bucket); b <= today; b = nextBucket(b, bucket)) buckets.push(b)
  const at = new Map(buckets.map((b, i) => [b, i]))
  const series: Record<string, number[]> = {}
  const totals: Record<string, number> = {}
  for (const d of ds) {
    const i = at.get(bucketStart(d.day, bucket))
    if (i === undefined) continue
    for (const [m, n] of Object.entries(d.muscles)) {
      (series[m] ??= buckets.map(() => 0))[i]! += n
      totals[m] = (totals[m] ?? 0) + n
    }
  }
  return { buckets, series, totals }
}

// ---- 3.4 radar: periodo contro periodo precedente --------------------------------------------------

export interface PeriodTotals { workouts: number; seconds: number; volume: number; sets: number; groups: Record<MuscleGroup, number> }
export interface PeriodComparison {
  current: PeriodTotals
  previous: PeriodTotals
  /** Attuale meno precedente, per allenamenti, durata, volume e serie. */
  delta: { workouts: number; seconds: number; volume: number; sets: number }
}

/** Gli ultimi `days` giorni, oggi compreso, e i `days` giorni prima: estremi inclusi. */
export function periodRanges(days: number, now = Date.now()): { current: [string, string]; previous: [string, string] } {
  const today = dayKey(now)
  const from = addDays(today, -(days - 1))
  return { current: [from, today], previous: [addDays(from, -days), addDays(from, -1)] }
}

/** I totali e le serie per gruppo di un intervallo di giorni (estremi inclusi); un intervallo al contrario è vuoto. */
export function totalsIn(ds: readonly WorkoutDigest[], [from, to]: [string, string]): PeriodTotals {
  const out: PeriodTotals = { workouts: 0, seconds: 0, volume: 0, sets: 0, groups: Object.fromEntries(MUSCLE_GROUPS.map((g) => [g, 0])) as Record<MuscleGroup, number> }
  for (const d of ds) {
    if (d.day < from || d.day > to) continue
    out.workouts++; out.seconds += d.seconds; out.volume += d.volume; out.sets += d.sets
    for (const [g, n] of Object.entries(d.groups)) out.groups[g as MuscleGroup] += n
  }
  return out
}

/** Due intervalli di giorni a confronto: l'attuale e il precedente (il radar e i quattro riquadri). */
export function compareRanges(ds: readonly WorkoutDigest[], currentRange: [string, string], previousRange: [string, string]): PeriodComparison {
  const current = totalsIn(ds, currentRange), previous = totalsIn(ds, previousRange)
  return {
    current, previous,
    delta: { workouts: current.workouts - previous.workouts, seconds: current.seconds - previous.seconds, volume: current.volume - previous.volume, sets: current.sets - previous.sets },
  }
}

export function comparePeriods(ds: readonly WorkoutDigest[], days: number, now = Date.now()): PeriodComparison {
  const r = periodRanges(days, now)
  return compareRanges(ds, r.current, r.previous)
}

// ---- 3.2 e 3.5 mappa del corpo ---------------------------------------------------------------------

/** Serie per muscolo in un intervallo di giorni (estremi inclusi). */
export function musclesIn(ds: readonly WorkoutDigest[], from: string, to: string): Record<string, number> {
  const out: Record<string, number> = {}
  for (const d of ds) {
    if (d.day < from || d.day > to) continue
    for (const [m, n] of Object.entries(d.muscles)) out[m] = (out[m] ?? 0) + n
  }
  return out
}

/** Serie per muscolo nella settimana che comincia il lunedì `week`. */
export const weekMuscles = (ds: readonly WorkoutDigest[], week: string): Record<string, number> => musclesIn(ds, week, addDays(week, 6))

/** Quanto scurire un muscolo sulla figura, 0...1: 0 senza serie, da 0,25 con una serie fino a 1 alla fine della fascia consigliata. */
export const muscleIntensity = (sets: number): number => (sets > 0 ? 0.25 + 0.75 * Math.min(1, sets / RECOMMENDED_WEEKLY_SETS[1]) : 0)

export interface DaySummary { day: string; workouts: number; sets: number }

/** Gli ultimi `n` giorni, oggi per ultimo, con allenamenti e serie di ciascuno, e i muscoli lavorati in tutto. */
export function lastDays(ds: readonly WorkoutDigest[], n = 7, now = Date.now()): { days: DaySummary[]; muscles: Record<string, number> } {
  const today = dayKey(now)
  const days: DaySummary[] = Array.from({ length: n }, (_, i) => ({ day: addDays(today, -(n - 1 - i)), workouts: 0, sets: 0 }))
  const at = new Map(days.map((d, i) => [d.day, i]))
  for (const d of ds) {
    const i = at.get(d.day)
    if (i !== undefined) { days[i]!.workouts++; days[i]!.sets += d.sets }
  }
  return { days, muscles: musclesIn(ds, days[0]!.day, today) }
}

// ---- 3.6 esercizi principali -----------------------------------------------------------------------

export interface TopExercise { exercise: string; workouts: number; sets: number }

const byId = (a: string, b: string): number => (a < b ? -1 : a > b ? 1 : 0)

/** Gli esercizi con più allenamenti negli ultimi `days` giorni (null = sempre), a parità più serie, poi per id. */
export function topExercises(ds: readonly WorkoutDigest[], days: number | null, limit = 5, now = Date.now()): TopExercise[] {
  const today = dayKey(now)
  const from = days === null ? '' : addDays(today, -(days - 1))
  const by = new Map<string, TopExercise>()
  for (const d of ds) {
    if (d.day < from || d.day > today) continue
    for (const [ex, e] of Object.entries(d.exercises)) {
      const t = by.get(ex) ?? by.set(ex, { exercise: ex, workouts: 0, sets: 0 }).get(ex)!
      t.workouts++; t.sets += e.sets
    }
  }
  return [...by.values()].sort((a, b) => b.workouts - a.workouts || b.sets - a.sets || byId(a.exercise, b.exercise)).slice(0, limit)
}

// ---- 3.7 progressi per esercizio --------------------------------------------------------------------

/** Quanto deve salire il valore migliore delle ultime 4 settimane rispetto alle 8 prima per dire «in crescita»: 2 %. */
export const PROGRESS_THRESHOLD = 0.02
export const PROGRESS_RECENT_DAYS = 28
export const PROGRESS_PREVIOUS_DAYS = 56

export interface ExerciseProgress {
  exercise: string
  /** null = manca il confronto (nessun dato nelle ultime 4 settimane o nelle 8 prima, o valori a zero). */
  label: 'growing' | 'steady' | null
  /** Il valore migliore delle ultime 4 settimane e delle 8 prima (0 = nessuno). */
  recent: number
  previous: number
  /** Il valore migliore di ogni allenamento delle 12 settimane, dal più vecchio (per il mini grafico). */
  points: number[]
}

/**
 * Regola: «in crescita» se il valore migliore (`progressMetric`: il massimale stimato, o la misura propria dell'esercizio) delle
 * ultime 4 settimane (28 giorni, oggi compreso) è almeno il 2 % sopra il migliore delle 8 settimane prima (56 giorni); altrimenti
 * «stabile» (anche se è sceso). Senza dati in tutte e due le finestre, nessuna etichetta. Ordine: prima chi cresce di più, poi gli
 * stabili con più allenamenti recenti, poi quelli senza etichetta; a parità per id. Solo gli esercizi fatti nelle 12 settimane.
 */
export function exerciseProgress(ds: readonly WorkoutDigest[], now = Date.now()): ExerciseProgress[] {
  const today = dayKey(now)
  const recentFrom = addDays(today, -(PROGRESS_RECENT_DAYS - 1))
  const prevFrom = addDays(recentFrom, -PROGRESS_PREVIOUS_DAYS)
  const by = new Map<string, { recent: number; previous: number; recentWorkouts: number; pts: { date: number; v: number }[] }>()
  for (const d of ds) {
    if (d.day < prevFrom || d.day > today) continue
    for (const [ex, e] of Object.entries(d.exercises)) {
      const x = by.get(ex) ?? by.set(ex, { recent: 0, previous: 0, recentWorkouts: 0, pts: [] }).get(ex)!
      if (d.day >= recentFrom) { x.recent = Math.max(x.recent, e.best); x.recentWorkouts++ } else x.previous = Math.max(x.previous, e.best)
      x.pts.push({ date: d.date, v: e.best })
    }
  }
  const out = [...by].map(([exercise, x]) => {
    const g = x.recent > 0 && x.previous > 0 ? x.recent / x.previous - 1 : null
    const label = g === null ? null : g >= PROGRESS_THRESHOLD ? 'growing' as const : 'steady' as const
    const p: ExerciseProgress = { exercise, label, recent: x.recent, previous: x.previous, points: x.pts.sort((a, b) => a.date - b.date).map((q) => q.v) }
    return { p, rank: label === 'growing' ? 0 : label === 'steady' ? 1 : 2, g: g ?? 0, n: x.recentWorkouts }
  })
  return out.sort((a, b) => a.rank - b.rank || (a.rank === 0 ? b.g - a.g : 0) || b.n - a.n || byId(a.p.exercise, b.p.exercise)).map((x) => x.p)
}

// ---- 4.1 calendario ----------------------------------------------------------------------------------

/** Gli allenamenti raggruppati per giorno, in ordine di orario. */
export function workoutsByDay<T extends { date: number }>(items: readonly T[]): Map<string, T[]> {
  const out = new Map<string, T[]>()
  for (const w of [...items].sort((a, b) => a.date - b.date)) {
    const k = dayKey(w.date)
    ;(out.get(k) ?? out.set(k, []).get(k)!).push(w)
  }
  return out
}

/** I giorni di riposo dall'ultimo allenamento: 0 se ti sei allenato oggi, null se non ti sei mai allenato. Gli allenamenti futuri non contano. */
export function restDays(items: readonly { date: number }[], now = Date.now()): number | null {
  const today = dayKey(now)
  let last: string | null = null
  for (const w of items) { const k = dayKey(w.date); if (k <= today && (last === null || k > last)) last = k }
  return last === null ? null : daysBetween(last, today)
}

export interface CalendarCell { day: string; inMonth: boolean }

/** Il mese (1-12) a settimane intere, `first` il primo giorno di ogni riga: da 4 a 6 righe di 7 giorni. */
export function monthGrid(year: number, month: number, first: WeekStart = 'mon'): CalendarCell[][] {
  const start = `${year}-${pad(month)}-01`
  const end = addDays(nextBucket(start, 'month'), -1)
  const rows: CalendarCell[][] = []
  for (let d = startOfWeek(start, first); d <= end; d = addDays(d, 7)) {
    rows.push(Array.from({ length: 7 }, (_, i) => { const day = addDays(d, i); return { day, inMonth: day >= start && day <= end } }))
  }
  return rows
}

export interface YearOverview { year: number; workouts: number; trainedDays: number; months: number[] }

/** Per ogni anno con allenamenti (dal più recente): allenamenti, giorni con almeno un allenamento e allenamenti per mese. */
export function yearOverview(items: readonly { date: number }[], now = Date.now()): YearOverview[] {
  const today = dayKey(now)
  const by = new Map<number, { workouts: number; days: Set<string>; months: number[] }>()
  for (const w of items) {
    const k = dayKey(w.date)
    if (k > today) continue
    const y = Number(k.slice(0, 4))
    const x = by.get(y) ?? by.set(y, { workouts: 0, days: new Set(), months: Array(12).fill(0) }).get(y)!
    x.workouts++; x.days.add(k); x.months[Number(k.slice(5, 7)) - 1]!++
  }
  return [...by].map(([year, x]) => ({ year, workouts: x.workouts, trainedDays: x.days.size, months: x.months })).sort((a, b) => b.year - a.year)
}
