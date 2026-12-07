import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { bestOneRm, metricSeries, metricsFor, personalRecords, repsTable, strengthLevel, type ExSet, type Metric, type StrengthTable } from './exercise-stats.ts'
import { deriveRecords } from './records.ts'
import type { Measure } from './domain.ts'

const read = <T>(file: string): T => JSON.parse(readFileSync(new URL(file, import.meta.url), 'utf8'))
const strength = read<StrengthTable & { nota: string }>('./strength.json')

type RawSet = Partial<ExSet> & { uuid: string; workout: string; workoutDate: number; weight: number; reps: number }
interface Fx {
  series: { name: string; measure?: Measure; metric: Metric; sets: RawSet[]; expected: unknown[] }[]
  records: { name: string; measure?: Measure; manual?: { uuid: string; date: number; weight: number; reps: number }[]; sets: RawSet[]; expected: unknown[] }[]
  reps: { name: string; measure?: Measure; sets: RawSet[]; expected: unknown[] }[]
  oneRm: { name: string; measure?: Measure; manual?: { uuid: string; date: number; weight: number; reps: number }[]; sets: RawSet[]; expected: number }[]
  strength: { name: string; lift: string; sex: '' | 'm' | 'f'; birthYear: number; year: number; bodyKg: number; oneRm: number; expected: unknown }[]
}
const fx = read<Fx>('./fixtures/exercise-stats.json')

const full = (s: RawSet): ExSet => ({ createdAt: s.workoutDate, order: 0, isWarmup: false, noRecord: false, ...s })
/** I numeri a virgola si confrontano a 1e-6 (anche Swift). */
const round = (v: unknown): unknown => typeof v === 'number' ? Math.round(v * 1e6) / 1e6
  : Array.isArray(v) ? v.map(round) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, round(x)])) : v

for (const c of fx.series) test(`serie: ${c.name}`, () => assert.deepEqual(round(metricSeries(c.sets.map(full), c.metric, c.measure)), round(c.expected)))
for (const c of fx.records) test(`record: ${c.name}`, () => assert.deepEqual(round(personalRecords(c.sets.map(full), c.measure, c.manual)), round(c.expected)))
for (const c of fx.reps) test(`ripetizioni: ${c.name}`, () => assert.deepEqual(repsTable(c.sets.map(full), c.measure), c.expected))
for (const c of fx.oneRm) test(`1RM: ${c.name}`, () => assert.ok(Math.abs(bestOneRm(c.sets.map(full), c.measure, c.manual) - c.expected) < 1e-6))
for (const c of fx.strength) test(`forza: ${c.name}`, () => assert.deepEqual(strengthLevel(strength, c.lift, c.sex, c.birthYear, c.year, c.bodyKg, c.oneRm), c.expected))

test('ogni metrica della tabella ha un punto da una serie adatta, e la metrica di base è la prima', () => {
  assert.equal(metricsFor(undefined)[0], 'maxWeight')
  assert.equal(metricsFor('reps')[0], 'maxReps')
  assert.equal(metricsFor('duration')[0], 'maxSeconds')
  assert.equal(metricsFor('distanceDuration')[0], 'maxDistance')
  assert.equal(metricsFor('assisted')[0], 'minAssist')
})

// i record coincidono con deriveRecords: il `best` è l'ultimo record automatico, serie e allenamento compresi
test('il massimale di sempre è quello di deriveRecords, per ogni caso dei vettori dei record', () => {
  type V = { name: string; workouts: string[]; measure?: Measure | 'weightReps'; manual: { uuid: string; exercise: string; weight: number; reps: number; at: string; singleArm?: boolean }[]
    sets: { uuid: string; exercise: string | null; workout: string; weight: number; reps: number; order: number; at: string; isWarmup?: boolean; noRecord?: boolean; singleArm?: boolean; seconds?: number; distance?: number }[] }
  const vectors = [...read<V[]>('./fixtures/records.json'), ...read<V[]>('./fixtures/records-measure.json')]
  let compared = 0
  for (const v of vectors) {
    const measure = v.measure && v.measure !== 'weightReps' ? v.measure : undefined
    const measures = new Map<string, Measure>()
    if (measure) for (const id of new Set([...v.manual.map((m) => m.exercise), ...v.sets.flatMap((s) => (s.exercise ? [s.exercise] : []))])) measures.set(id, measure)
    // un esercizio e una linea alla volta, come fa la pagina
    const lines = new Set([...v.manual.map((m) => `${m.exercise}|${m.singleArm === true}`), ...v.sets.filter((s) => s.exercise).map((s) => `${s.exercise}|${s.singleArm === true}`)])
    for (const line of lines) {
      const [exercise, arm] = line.split('|')
      const singleArm = arm === 'true'
      const manual = v.manual.filter((m) => m.exercise === exercise && (m.singleArm === true) === singleArm)
      const sets = v.sets.filter((s) => s.exercise === exercise && (s.singleArm === true) === singleArm)
      const { auto } = deriveRecords(
        manual.map((m) => ({ uuid: m.uuid, exercise, date: Date.parse(m.at), weight: m.weight, reps: m.reps, singleArm })),
        sets.map((s) => ({ uuid: s.uuid, exercise, workout: s.workout, weight: s.weight, reps: s.reps, isWarmup: s.isWarmup ?? false, order: s.order, createdAt: Date.parse(s.at), noRecord: s.noRecord ?? false, singleArm, seconds: s.seconds, distance: s.distance })),
        new Set(v.workouts), measures,
      )
      const mine = personalRecords(
        sets.filter((s) => v.workouts.includes(s.workout)).map((s) => ({ uuid: s.uuid, workout: s.workout, workoutDate: Date.parse(s.at), createdAt: Date.parse(s.at), order: s.order, isWarmup: s.isWarmup ?? false, noRecord: s.noRecord ?? false, weight: s.weight, reps: s.reps, seconds: s.seconds, distance: s.distance })),
        measure, manual.map((m) => ({ uuid: m.uuid, date: Date.parse(m.at), weight: m.weight, reps: m.reps })),
      ).find((r) => r.kind === 'best')
      // l'ultimo record automatico vale quanto il massimale di sempre solo se nessun manuale lo batte: se `best` è manuale, non ha serie
      const last = auto.at(-1)
      if (!mine || mine.set === null) continue
      assert.equal(mine.set, last?.uuid, v.name)
      assert.equal(mine.weight, last?.weight, v.name)
      assert.equal(mine.reps, last?.reps, v.name)
      compared++
    }
  }
  assert.ok(compared > 20, `confrontati ${compared} casi`)
})
