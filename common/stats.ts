// Aggregati per la scheda Progressi (Utils/Stats.swift). Le settimane partono da lunedì, nel fuso del runtime.

import type { MuscleGroup } from './docs.ts'
import { MUSCLE_GROUPS } from './docs.ts'

export interface StatWorkout { date: number; sets: { exercise: string | null; weight: number; reps: number; isWarmup: boolean; singleArm?: boolean }[] }

const DAY = 86_400_000

export function weekStart(ms: number): number {
  const d = new Date(ms)
  d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
  d.setHours(0, 0, 0, 0)
  return d.getTime()
}
const weeksBefore = (ms: number, n: number): number => { const d = new Date(ms); d.setDate(d.getDate() - 7 * n); return d.getTime() }

/** Carico sollevato da una serie: a un braccio il peso è quello del singolo manico e le ripetizioni sono per lato, quindi conta il doppio. */
/** Peso × ripetizioni, come l'attrezzo: un arto o due non cambia il conto (volume e medaglie restano confrontabili nel tempo). */
export const setVolume = (s: { weight: number; reps: number }): number => s.weight * s.reps

export const workoutVolume = (w: StatWorkout): number =>
  w.sets.reduce((sum, s) => sum + (s.isWarmup ? 0 : setVolume(s)), 0)

/** Volume per settimana nelle ultime `weeks`, solo le settimane in cui ti sei allenato. */
export function weeklyVolume(workouts: StatWorkout[], weeks = 12, now = Date.now()): { weekStart: number; volume: number }[] {
  const thisWeek = weekStart(now)
  const oldest = weeksBefore(thisWeek, weeks - 1)
  const buckets = new Map<number, number>()
  for (const w of workouts) {
    const start = weekStart(w.date)
    if (start >= oldest && start <= thisWeek) buckets.set(start, (buckets.get(start) ?? 0) + workoutVolume(w))
  }
  return [...buckets].map(([ws, volume]) => ({ weekStart: ws, volume })).sort((a, b) => a.weekStart - b.weekStart)
}

/** Ripartizione del volume per gruppo nell'intervallo di giorni, riscaldamento escluso, dal più alto. */
export function volumeByGroup(
  workouts: StatWorkout[], groupOf: (exercise: string) => MuscleGroup | undefined, days = 30, now = Date.now(),
): { group: MuscleGroup; volume: number }[] {
  const cutoff = now - days * DAY
  const totals = new Map<MuscleGroup, number>()
  for (const w of workouts) {
    if (w.date < cutoff) continue
    for (const s of w.sets) {
      if (s.isWarmup || !s.exercise) continue
      const g = groupOf(s.exercise)
      if (g) totals.set(g, (totals.get(g) ?? 0) + setVolume(s))
    }
  }
  return MUSCLE_GROUPS.filter((g) => (totals.get(g) ?? 0) > 0).map((g) => ({ group: g, volume: totals.get(g)! })).sort((a, b) => b.volume - a.volume)
}

/**
 * Serie per muscolo: il primo muscolo dell'esercizio è il principale e prende 1 per serie, gli altri mezza ciascuno
 * (un muscolo scritto due volte conta una volta, come principale). Il riscaldamento non conta, come nel volume.
 * Fixture condivisa con Swift: fixtures/stats.json (Peak/Model/MuscleSets.swift).
 */
export function setsByMuscle(sets: { muscles: readonly string[]; isWarmup: boolean }[]): Record<string, number> {
  const totals: Record<string, number> = {}
  for (const s of sets) {
    if (s.isWarmup) continue
    for (const m of new Set(s.muscles)) totals[m] = (totals[m] ?? 0) + (m === s.muscles[0] ? 1 : 0.5)
  }
  return totals
}

export interface Mover { exercise: string; previous: number; current: number; deltaPercent: number }

/** Migliore carico negli ultimi `days` contro il migliore precedente (0 = nuovo → +100%). */
export function topMovers(
  exercises: { id: string; records: { weight: number; date: number }[] }[], days = 90, limit = 5, now = Date.now(),
): Mover[] {
  const cutoff = now - days * DAY
  const movers: Mover[] = []
  for (const e of exercises) {
    const recent = Math.max(0, ...e.records.filter((r) => r.date >= cutoff).map((r) => r.weight))
    if (!e.records.some((r) => r.date >= cutoff)) continue
    const previous = Math.max(0, ...e.records.filter((r) => r.date < cutoff).map((r) => r.weight))
    if (!(recent > previous)) continue
    movers.push({ exercise: e.id, previous, current: recent, deltaPercent: previous > 0 ? ((recent - previous) / previous) * 100 : 100 })
  }
  return movers.sort((a, b) => b.deltaPercent - a.deltaPercent).slice(0, limit)
}

/** Fino a `max` indici equidistanti fra 0 e count−1, primo e ultimo inclusi. */
export function tickIndices(count: number, max = 4): number[] {
  if (count <= 0 || max <= 0) return []
  if (count <= max) return Array.from({ length: count }, (_, i) => i)
  const step = (count - 1) / (max - 1)
  return Array.from({ length: max }, (_, i) => Math.round(i * step))
}

export const sessionCount = (workouts: StatWorkout[], days: number, now = Date.now()): number =>
  workouts.filter((w) => w.date >= now - days * DAY).length

/** Settimane consecutive con almeno un allenamento, fino a questa. Finché in questa settimana non ti sei allenato la serie
 *  è ancora viva: si conta da quella scorsa (si spegne solo a fine settimana). */
export function weeklyStreak(workouts: { date: number }[], now = Date.now()): number {
  const trained = new Set(workouts.map((w) => weekStart(w.date)))
  let streak = 0
  let cursor = weekStart(now)
  if (!trained.has(cursor)) cursor = weeksBefore(cursor, 1)
  for (; trained.has(cursor); cursor = weeksBefore(cursor, 1)) streak++
  return streak
}

/**
 * L'obiettivo della settimana: quanti allenamenti fai di solito. La media delle ultime otto settimane (questa esclusa),
 * arrotondata, fra 2 e 5; con meno di due settimane di storia, 3. Se la storia è più corta di otto settimane si divide per quelle che ci sono.
 */
export function weeklyGoal(workouts: { date: number }[], now = Date.now()): number {
  const thisWeek = weekStart(now)
  const perWeek = new Map<number, number>()
  for (const w of workouts) {
    const ws = weekStart(w.date)
    if (ws < thisWeek && ws >= weeksBefore(thisWeek, 8)) perWeek.set(ws, (perWeek.get(ws) ?? 0) + 1)
  }
  if (perWeek.size < 2) return 3
  const first = workouts.reduce((a, w) => Math.min(a, w.date), Infinity)
  const weeks = Math.max(1, Math.min(8, Math.round((thisWeek - weekStart(first)) / (7 * DAY))))
  const avg = [...perWeek.values()].reduce((a, b) => a + b, 0) / weeks
  return Math.min(5, Math.max(2, Math.round(avg)))
}

// ---- durata e pausa (HEVY 1.14) -------------------------------------------------------------------
// L'unica funzione di durata: la usano la sessione, il riepilogo, lo storico, le statistiche, il server e il backup. Fixture condivisa
// con Swift: fixtures/duration.json (Peak/Utils/Stats.swift).

/** Istanti in ms; `paused` secondi di pausa già chiusi; `pausedAt` solo mentre l'allenamento è in pausa adesso. */
export interface TimeSpan { date: number; endedAt?: number | null; paused?: number; pausedAt?: number | null }

/**
 * Durata in secondi: (fine, o adesso) - inizio - pause chiuse - pausa ancora aperta (fino alla fine, o adesso); mai sotto zero.
 * Una pausa rimasta aperta su un allenamento concluso (lo ha chiuso un client che non la conosce) conta fino alla sua fine.
 */
export function workoutSeconds(w: TimeSpan, now: number): number {
  const end = w.endedAt ?? now
  const open = w.pausedAt != null ? Math.max(0, end - w.pausedAt) : 0
  return Math.max(0, Math.round((end - w.date - open) / 1000 - (w.paused ?? 0)))
}

/** Le pause di un allenamento: totale chiuso (secondi) e, se è in pausa adesso, da quando (ms). */
export interface PauseState { paused: number; pausedAt: number | null }
export const MAX_PAUSED = 172_800

/** Mette in pausa (se già lo è non cambia nulla). `now` si porta ai secondi interi, come i documenti. */
export const startPause = (s: PauseState, now: number): PauseState => (s.pausedAt != null ? s : { paused: s.paused, pausedAt: Math.floor(now / 1000) * 1000 })

/** Riprende, o chiude la pausa aperta quando si termina: il tempo passato entra nel totale delle pause. */
export function endPause(s: PauseState, now: number): PauseState {
  if (s.pausedAt == null) return s
  const secs = Math.max(0, Math.floor((Math.floor(now / 1000) * 1000 - s.pausedAt) / 1000))
  return { paused: Math.min(MAX_PAUSED, s.paused + secs), pausedAt: null }
}

/**
 * Cambia a mano l'inizio e/o la durata. Prima l'inizio, poi la durata: in un allenamento concluso la durata sposta la fine,
 * in uno in corso sposta l'inizio (la fine è adesso). Le pause restano com'erano. Un inizio dopo la fine sposta anche la fine
 * (stessa durata), e la fine non va mai nel futuro.
 */
export function editTimes(w: TimeSpan, edit: { date?: number; seconds?: number }, now: number): { date: number; endedAt: number | null } {
  let date = edit.date ?? w.date
  const ended = w.endedAt != null
  const extra = (w.paused ?? 0) * 1000 + (!ended && w.pausedAt != null ? Math.max(0, now - w.pausedAt) : 0)
  if (edit.seconds !== undefined) {
    if (ended) return { date, endedAt: Math.max(date, Math.min(now, date + edit.seconds * 1000 + (w.paused ?? 0) * 1000)) }
    date = now - edit.seconds * 1000 - extra
  }
  if (ended && date >= w.endedAt!) return { date, endedAt: Math.max(date, Math.min(now, date + w.endedAt! - w.date)) }
  return { date, endedAt: ended ? w.endedAt! : null }
}

// ---- paragone del peso sollevato (7.2) -----------------------------------------------------------------------------
// Fixture condivisa con Swift: fixtures/lift.json. I nomi si traducono nelle viste; qui solo l'id e quanti kg pesa.

/** Dal più leggero al più pesante. */
export const LIFT_OBJECTS = [
  { id: 'cat', kg: 4 }, { id: 'bicycle', kg: 15 }, { id: 'washer', kg: 70 }, { id: 'motorbike', kg: 200 }, { id: 'piano', kg: 300 },
  { id: 'car', kg: 1000 }, { id: 'van', kg: 3000 }, { id: 'elephant', kg: 5000 }, { id: 'bus', kg: 12000 }, { id: 'whale', kg: 100000 },
] as const
export type LiftObject = (typeof LIFT_OBJECTS)[number]['id']

/** L'oggetto più pesante che sta nel volume (almeno uno) e quanti ne servirebbero; sotto il più leggero, niente. */
export function liftComparison(volumeKg: number): { object: LiftObject; count: number } | null {
  const o = [...LIFT_OBJECTS].reverse().find((x) => x.kg <= volumeKg)
  return o ? { object: o.id, count: Math.round(volumeKg / o.kg) } : null
}
