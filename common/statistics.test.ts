// Il fuso va fissato prima di qualsiasi Date: giorni e settimane sono locali (vedi statistics.ts) e i vettori sono scritti per Roma.
process.env.TZ = 'Europe/Rome'

import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import type { MuscleGroup } from './docs.ts'
import { round2, type Measure } from './domain.ts'
import {
  addDays, bucketStart, comparePeriods, daysBetween, dayKey, digestWorkout, exerciseProgress, lastDays, monthGrid, muscleIntensity, nextBucket, progressMetric,
  recommendedBand, restDays, setsOverTime, startOfWeek, topExercises, weekMuscles, weeklyActivity, workoutsByDay, yearOverview,
  type Bucket, type StatsWorkoutIn, type WeekStart, type WorkoutDigest,
} from './statistics.ts'
import { weeklyGoal, weeklyStreak, weekStart } from './stats.ts'

interface Fx {
  timeZone: string; now: string
  exercises: Record<string, { muscles: string[]; group: MuscleGroup; measure?: Measure }>
  workouts: { id: string; at: string; seconds: number; sets: { exercise: string; weight: number; reps: number; isWarmup?: boolean; seconds?: number; distance?: number }[] }[]
  digests: Omit<WorkoutDigest, 'date'>[]
  weeklyActivity: { weeks: number; expected: unknown }[]
  setsOverTime: { bucket: Bucket; from: string | null; expected: unknown }[]
  recommendedBand: { start: string; bucket: Bucket; expected: number[] }[]
  comparePeriods: { days: number; expected: unknown }[]
  lastDays: { n: number; expected: unknown }[]
  weekMuscles: { week: string; expected: unknown }[]
  muscleIntensity: { sets: number; expected: number }[]
  topExercises: { days: number | null; limit: number; expected: unknown }[]
  progressMetric: { measure?: Measure; set: { weight: number; reps: number; seconds?: number; distance?: number }; expected: number }[]
  exerciseProgress: { expected: unknown }[]
  restDays: { now: string; noWorkouts?: boolean; expected: number | null }[]
  workoutsByDay: { expected: unknown }[]
  yearOverview: { expected: unknown }[]
  monthGrid: { first: WeekStart; year: number; month: number; expected: { rows: number; firstDay: string; lastDay: string; inMonth: number; firstInMonth: string } }[]
  days: {
    startOfWeek: { day: string; first: WeekStart; expected: string }[]
    addDays: { day: string; n: number; expected: string }[]
    daysBetween: { a: string; b: string; expected: number }[]
    bucketStart: { day: string; bucket: Bucket; expected: string }[]
    nextBucket: { start: string; bucket: Bucket; expected: string }[]
  }
}
const fx: Fx = JSON.parse(readFileSync(new URL('./fixtures/statistics.json', import.meta.url), 'utf8'))
const now = Date.parse(fx.now)
const lookup = {
  musclesOf: (e: string) => fx.exercises[e]?.muscles ?? [],
  groupOf: (e: string) => fx.exercises[e]?.group,
  measureOf: (e: string) => fx.exercises[e]?.measure,
}
const inputs: StatsWorkoutIn[] = fx.workouts.map((w) => ({ id: w.id, date: Date.parse(w.at), seconds: w.seconds, sets: w.sets.map((s) => ({ isWarmup: false, ...s })) }))
const ds = inputs.map((w) => digestWorkout(w, lookup))
const items = inputs.map((w) => ({ id: w.id, date: w.date }))

test('statistiche: il fuso dei vettori è quello di Roma', () => {
  assert.equal(fx.timeZone, 'Europe/Rome')
  assert.equal(new Date(2026, 2, 29, 12).getTimezoneOffset(), -120)
})

test('statistiche: il riassunto di ogni allenamento (riscaldamento escluso, primo muscolo intero, gli altri a metà)', () => {
  assert.deepEqual(ds.map(({ date: _d, ...rest }) => rest), fx.digests)
})

test('statistiche: un allenamento a ridosso della mezzanotte sta nel suo giorno locale, non in quello UTC', () => {
  const day = (id: string) => ds.find((d) => d.id === id)!.day
  assert.equal(day('w2'), '2026-03-22') // 23:59 di domenica
  assert.equal(day('w1'), '2026-03-23') // 00:30 di lunedì (22:59 e 23:30 UTC: 31 minuti, due settimane diverse)
  assert.equal(day('w4'), '2026-03-29') // l'ultima ora prima del cambio all'ora legale
  assert.equal(day('w5'), '2026-03-30') // 00:30 di lunedì dopo il cambio
  assert.equal(startOfWeek(day('w2')), '2026-03-16')
  assert.equal(startOfWeek(day('w1')), '2026-03-23')
})

test('statistiche: la settimana di Peak coincide con weekStart di stats.ts (e con la serie di settimane)', () => {
  for (const w of inputs) assert.equal(dayKey(weekStart(w.date)), startOfWeek(dayKey(w.date)), w.id)
  // la serie conta settimane di lunedì: 23/3 e 30/3 sono consecutive, nonostante il cambio dell'ora nel mezzo
  assert.equal(weeklyStreak(items.filter((i) => i.id !== 'w9'), now), 3) // 30/3, 23/3, 16/3 (w2 è di domenica 22)
  assert.equal(weeklyGoal(items, now), 2) // (1 + 3 allenamenti) / 8 settimane, portato al minimo di 2
})

test('statistiche: giorni, settimane e gruppi', () => {
  for (const c of fx.days.startOfWeek) assert.equal(startOfWeek(c.day, c.first), c.expected, `${c.day} ${c.first}`)
  for (const c of fx.days.addDays) assert.equal(addDays(c.day, c.n), c.expected, `${c.day} ${c.n}`)
  for (const c of fx.days.daysBetween) assert.equal(daysBetween(c.a, c.b), c.expected, `${c.a} ${c.b}`)
  for (const c of fx.days.bucketStart) assert.equal(bucketStart(c.day, c.bucket), c.expected, `${c.day} ${c.bucket}`)
  for (const c of fx.days.nextBucket) assert.equal(nextBucket(c.start, c.bucket), c.expected, `${c.start} ${c.bucket}`)
})

test('statistiche: il giorno del cambio dell\'ora dura 23 ore e il conteggio dei giorni non se ne accorge', () => {
  assert.equal(new Date(2026, 2, 30).getTime() - new Date(2026, 2, 29).getTime(), 23 * 3_600_000)
  assert.equal(new Date(2026, 9, 26).getTime() - new Date(2026, 9, 25).getTime(), 25 * 3_600_000)
  assert.equal(daysBetween('2026-03-29', '2026-03-30'), 1)
  assert.equal(daysBetween('2026-10-25', '2026-10-26'), 1)
  assert.equal(addDays('2026-03-28', 1), '2026-03-29')
  assert.equal(addDays('2026-03-29', 1), '2026-03-30')
})

test('statistiche: attività per settimana', () => {
  for (const c of fx.weeklyActivity) assert.deepEqual(weeklyActivity(ds, c.weeks, now), c.expected, `${c.weeks} settimane`)
})

test('statistiche: serie per muscolo nel tempo, a settimane, mesi e anni', () => {
  for (const c of fx.setsOverTime) assert.deepEqual(setsOverTime(ds, c.bucket, c.from, now), c.expected, `${c.bucket} da ${c.from}`)
})

test('statistiche: la fascia consigliata (10-20 serie a settimana) scala coi giorni del gruppo', () => {
  for (const c of fx.recommendedBand) assert.deepEqual(recommendedBand(c.start, c.bucket).map(round2), c.expected, `${c.start} ${c.bucket}`)
})

test('statistiche: periodo attuale contro precedente (radar e differenze)', () => {
  for (const c of fx.comparePeriods) assert.deepEqual(comparePeriods(ds, c.days, now), c.expected, `${c.days} giorni`)
})

test('statistiche: ultimi giorni e mappa del corpo per settimana', () => {
  for (const c of fx.lastDays) assert.deepEqual(lastDays(ds, c.n, now), c.expected, `${c.n} giorni`)
  for (const c of fx.weekMuscles) assert.deepEqual(weekMuscles(ds, c.week), c.expected, c.week)
  for (const c of fx.muscleIntensity) assert.equal(muscleIntensity(c.sets), c.expected, `${c.sets} serie`)
})

test('statistiche: esercizi principali', () => {
  for (const c of fx.topExercises) assert.deepEqual(topExercises(ds, c.days, c.limit, now), c.expected, `${c.days} giorni`)
})

test('statistiche: valore di progresso per tipo di misura', () => {
  for (const c of fx.progressMetric) assert.equal(round2(progressMetric(c.measure, c.set)), c.expected, `${c.measure ?? 'peso x rip'} ${JSON.stringify(c.set)}`)
})

test('statistiche: progressi per esercizio («in crescita» da +2 % sulle 8 settimane prima, altrimenti «stabile»)', () => {
  for (const c of fx.exerciseProgress) assert.deepEqual(exerciseProgress(ds, now), c.expected)
  const by = new Map(exerciseProgress(ds, now).map((p) => [p.exercise, p]))
  assert.equal(by.get('press')!.label, 'steady') // +1 %
  assert.equal(by.get('curl')!.label, 'steady') // sceso: resta «stabile»
  assert.equal(by.get('deadlift')!.label, null) // nuovo: niente confronto
  assert.equal(by.get('bench')!.label, 'growing')
})

test('statistiche: calendario (giorni di riposo, allenamenti per giorno, anno, mesi)', () => {
  for (const c of fx.restDays) assert.equal(restDays(c.noWorkouts ? [] : items, Date.parse(c.now)), c.expected, c.now)
  for (const c of fx.workoutsByDay) assert.deepEqual([...workoutsByDay(items)].map(([d, v]) => [d, v.map((x) => x.id)]), c.expected)
  for (const c of fx.yearOverview) assert.deepEqual(yearOverview(items, now), c.expected)
  for (const c of fx.monthGrid) {
    const g = monthGrid(c.year, c.month, c.first)
    const flat = g.flat()
    const got = { rows: g.length, firstDay: g[0]![0]!.day, lastDay: g.at(-1)!.at(-1)!.day, inMonth: flat.filter((x) => x.inMonth).length, firstInMonth: flat.find((x) => x.inMonth)!.day }
    assert.deepEqual(got, c.expected, `${c.first} ${c.year}-${c.month}`)
    assert.ok(g.every((r) => r.length === 7))
    // i giorni sono consecutivi, anche attraverso il cambio dell'ora
    flat.slice(1).forEach((x, i) => assert.equal(x.day, addDays(flat[i]!.day, 1)))
  }
})

test('statistiche: due allenamenti nello stesso giorno stanno insieme, in ordine di orario', () => {
  const two = [{ id: 'b', date: Date.parse('2026-03-24T17:00:00Z') }, { id: 'a', date: Date.parse('2026-03-24T07:00:00Z') }]
  assert.deepEqual([...workoutsByDay(two)].map(([d, v]) => [d, v.map((x) => x.id)]), [['2026-03-24', ['a', 'b']]])
})

test('statistiche: nessun allenamento e un solo allenamento non rompono nulla', () => {
  assert.equal(setsOverTime([], 'week', null, now).buckets.length, 1)
  assert.deepEqual(setsOverTime([], 'month', null, now).series, {})
  assert.equal(weeklyActivity([], 12, now).length, 12)
  assert.deepEqual(exerciseProgress([], now), [])
  assert.deepEqual(topExercises([], 30, 5, now), [])
  assert.equal(comparePeriods([], 30, now).delta.workouts, 0)
  assert.deepEqual(yearOverview([], now), [])
  const one = ds.filter((d) => d.id === 'w5')
  assert.equal(setsOverTime(one, 'week', null, now).buckets.length, 1)
  assert.equal(exerciseProgress(one, now).every((p) => p.label === null), true)
})

test('statistiche: 2000 allenamenti si digeriscono e si aggregano in un attimo', () => {
  const big: StatsWorkoutIn[] = Array.from({ length: 2000 }, (_, i) => ({
    id: `x${i}`, date: now - i * 86_400_000 / 2, seconds: 3000,
    sets: Array.from({ length: 20 }, (_, k) => ({ exercise: ['bench', 'squat', 'row', 'press', 'curl'][k % 5]!, weight: 50 + k, reps: 8, isWarmup: k === 0 })),
  }))
  const t0 = performance.now()
  const all = big.map((w) => digestWorkout(w, lookup))
  setsOverTime(all, 'week', null, now); comparePeriods(all, 30, now); exerciseProgress(all, now); topExercises(all, 30, 5, now); weeklyActivity(all, 12, now); yearOverview(all, now)
  assert.ok(performance.now() - t0 < 1500, `${Math.round(performance.now() - t0)} ms`)
})
