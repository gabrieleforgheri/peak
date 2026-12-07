import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { deriveRecords, recordsByExercise, currentBest } from './records.ts'
import type { Measure } from './domain.ts'

interface Vector {
  name: string; workouts: string[]; pr: string[]
  /** Solo in records-measure.json: il tipo di misura degli esercizi del caso (assente o 'weightReps' = peso x ripetizioni). */
  measure?: Measure | 'weightReps'
  manual: { uuid: string; exercise: string; weight: number; reps: number; at: string; singleArm?: boolean }[]
  sets: { uuid: string; exercise: string | null; workout: string; weight: number; reps: number; order: number; at: string; isWarmup?: boolean; noRecord?: boolean; singleArm?: boolean; type?: string; seconds?: number; distance?: number }[]
}
const read = (file: string): Vector[] => JSON.parse(readFileSync(new URL(`./fixtures/${file}`, import.meta.url), 'utf8'))
// records.json: i casi di peso x ripetizioni, mai cambiati; records-measure.json: gli altri tipi di misura (stessa forma, più measure/seconds/distance)
const vectors = [...read('records.json'), ...read('records-measure.json')]

for (const v of vectors) {
  test(`records: ${v.name}`, () => {
    const measures = new Map<string, Measure>()
    if (v.measure && v.measure !== 'weightReps') for (const id of new Set([...v.manual.map((m) => m.exercise), ...v.sets.flatMap((s) => (s.exercise ? [s.exercise] : []))])) measures.set(id, v.measure)
    const { prSets, auto } = deriveRecords(
      v.manual.map((m) => ({ uuid: m.uuid, exercise: m.exercise, date: Date.parse(m.at), weight: m.weight, reps: m.reps, singleArm: m.singleArm })),
      v.sets.map((s) => ({ uuid: s.uuid, exercise: s.exercise, workout: s.workout, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup ?? false, order: s.order, createdAt: Date.parse(s.at), noRecord: s.noRecord ?? false, singleArm: s.singleArm, seconds: s.seconds, distance: s.distance })),
      new Set(v.workouts), measures,
    )
    assert.deepEqual([...prSets].sort(), [...v.pr].sort())
    assert.deepEqual(auto.map((a) => a.uuid).sort(), [...v.pr].sort(), 'un record automatico per ogni serie PR, con il suo uuid')
  })
}

test('il massimale è il carico vero; a parità esatta vince il più recente', () => {
  const { auto } = deriveRecords([], [
    { uuid: 'S1', exercise: 'E', workout: 'W', weight: 100, reps: 5, isWarmup: false, order: 0, createdAt: 1_000_000, noRecord: false },
  ], new Set(['W']))
  const manual = [{ uuid: 'M', exercise: 'E', date: 2_000_000, weight: 100, reps: 5 }]
  const best = currentBest(recordsByExercise(manual, auto).get('E'))
  assert.equal(best?.uuid, 'M')
})

test('modifica di una serie esistente che diventa PR', () => {
  const sets = [
    { uuid: 'S1', exercise: 'E', workout: 'W', weight: 100, reps: 5, isWarmup: false, order: 0, createdAt: 1_000_000, noRecord: false },
    { uuid: 'S2', exercise: 'E', workout: 'W', weight: 90, reps: 5, isWarmup: false, order: 1, createdAt: 1_060_000, noRecord: false },
  ]
  const initial = deriveRecords([], sets, new Set(['W']))
  assert.deepEqual([...initial.prSets], ['S1'])

  // Modifica di S2 che supera S1: diventa PR
  const editedSets = [
    sets[0],
    { ...sets[1], weight: 110 },
  ]
  const updated = deriveRecords([], editedSets, new Set(['W']))
  assert.deepEqual([...updated.prSets].sort(), ['S1', 'S2'].sort())
  assert.equal(updated.auto.find((r) => r.uuid === 'S2')?.weight, 110)
})

test('intervalli andamento disponibili in base alla storia', () => {
  function getRanges(spanDays: number): ('1m' | '3m' | '1y' | 'all')[] {
    const out: ('1m' | '3m' | '1y' | 'all')[] = []
    if (spanDays >= 30 && spanDays < 365) out.push('1m')
    if (spanDays >= 90) out.push('3m')
    if (spanDays >= 365) out.push('1y')
    out.push('all')
    return out
  }

  assert.deepEqual(getRanges(10), ['all'])
  assert.deepEqual(getRanges(45), ['1m', 'all'])
  assert.deepEqual(getRanges(120), ['1m', '3m', 'all'])
  assert.deepEqual(getRanges(400), ['3m', '1y', 'all'])
})

test('serie precedenti escludono riscaldamento e prendono il workout precedente più recente', () => {
  interface SetItem { uuid: string; exercise: string; workout: string; weight: number; reps: number; isWarmup: boolean }
  interface WorkoutItem { uuid: string; date: number }

  const workouts: WorkoutItem[] = [
    { uuid: 'W_TODAY', date: 3_000_000 },
    { uuid: 'W_PAST_2', date: 2_000_000 },
    { uuid: 'W_PAST_1', date: 1_000_000 },
  ]

  const sets: SetItem[] = [
    // W_PAST_1
    { uuid: 'S1', exercise: 'E1', workout: 'W_PAST_1', weight: 50, reps: 10, isWarmup: false },
    // W_PAST_2 (riscaldamento + 2 serie allenanti)
    { uuid: 'S2_WARM', exercise: 'E1', workout: 'W_PAST_2', weight: 40, reps: 10, isWarmup: true },
    { uuid: 'S2_1', exercise: 'E1', workout: 'W_PAST_2', weight: 60, reps: 8, isWarmup: false },
    { uuid: 'S2_2', exercise: 'E1', workout: 'W_PAST_2', weight: 65, reps: 6, isWarmup: false },
    // W_TODAY
    { uuid: 'S3', exercise: 'E1', workout: 'W_TODAY', weight: 70, reps: 5, isWarmup: false },
  ]

  function previousWorkingSets(exerciseId: string, currentWorkoutId: string): SetItem[] {
    const cur = workouts.find((w) => w.uuid === currentWorkoutId)
    if (!cur) return []
    const past = workouts.filter((w) => w.uuid !== cur.uuid && w.date < cur.date).sort((a, b) => b.date - a.date)
    for (const w of past) {
      const working = sets.filter((s) => s.workout === w.uuid && s.exercise === exerciseId && !s.isWarmup)
      if (working.length > 0) return working
    }
    return []
  }

  const prev = previousWorkingSets('E1', 'W_TODAY')
  assert.equal(prev.length, 2)
  assert.deepEqual(prev.map((s) => s.uuid), ['S2_1', 'S2_2'])
})

test('a un braccio: "il" massimale resta quello a due braccia, l\'altra linea è separata', () => {
  const sets = [
    { uuid: 'S1', exercise: 'E', workout: 'W', weight: 100, reps: 5, isWarmup: false, order: 0, createdAt: 1_000_000, noRecord: false },
    { uuid: 'S2', exercise: 'E', workout: 'W', weight: 40, reps: 8, isWarmup: false, order: 1, createdAt: 1_060_000, noRecord: false, singleArm: true },
  ]
  const manual = [{ uuid: 'M', exercise: 'E', date: 500_000, weight: 35, reps: 5, singleArm: true }]
  const { auto } = deriveRecords(manual, sets, new Set(['W']))
  assert.deepEqual(auto.map((a) => [a.uuid, a.singleArm]).sort(), [['S1', false], ['S2', true]])
  assert.equal(currentBest(recordsByExercise(manual, auto).get('E'))?.uuid, 'S1')
  assert.deepEqual(recordsByExercise(manual, auto, true).get('E')?.map((r) => r.uuid).sort(), ['M', 'S2'])
})
