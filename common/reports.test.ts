// Il fuso va fissato prima di qualsiasi Date: mesi e settimane sono locali e i vettori sono scritti per Roma.
process.env.TZ = 'Europe/Rome'

import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
import { test } from 'node:test'
import type { MuscleGroup } from './docs.ts'
import type { Measure } from './domain.ts'
import {
  addMonths, longestWeekStreak, monthReport, reportMonths, reportNotices, yearReport, yearReportAvailable, yearReportYears,
  type ReportRecord,
} from './reports.ts'
import { digestWorkout, type StatsWorkoutIn } from './statistics.ts'

const FIXTURE = new URL('./fixtures/reports.json', import.meta.url)

interface Fx {
  timeZone: string
  exercises: Record<string, { muscles: string[]; group: MuscleGroup; measure?: Measure }>
  workouts: { id: string; at: string; seconds: number; sets: { exercise: string; weight: number; reps: number; isWarmup?: boolean; seconds?: number }[] }[]
  records: { uuid: string; exercise: string; at: string; weight: number; reps: number; seconds?: number }[]
  monthReport: { name: string; now: string; month: string; expected?: unknown }[]
  yearReport: { name: string; now: string; year: number; expected?: unknown }[]
  yearAvailable: { now: string; year: number; expected?: boolean }[]
  yearReportYears: { now: string; expected?: number[] }[]
  streak: { days: string[]; expected: unknown }[]
  notices: { name: string; now: string; seen: string[]; expected?: unknown }[]
  months: { month: string; n: number; expected: string }[]
}

const read = (): Fx => JSON.parse(readFileSync(FIXTURE, 'utf8'))
const raw = read()
const lookup = {
  musclesOf: (e: string) => raw.exercises[e]?.muscles ?? [],
  groupOf: (e: string) => raw.exercises[e]?.group,
  measureOf: (e: string) => raw.exercises[e]?.measure,
}
const inputs: StatsWorkoutIn[] = raw.workouts.map((w) => ({ id: w.id, date: Date.parse(w.at), seconds: w.seconds, sets: w.sets.map((s) => ({ isWarmup: false, ...s })) }))
const ds = inputs.map((w) => digestWorkout(w, lookup))
const records: ReportRecord[] = raw.records.map(({ at, ...r }) => ({ ...r, date: Date.parse(at) }))
const at = (iso: string) => Date.parse(iso)

const compute = {
  monthReport: (c: { now: string; month: string }) => monthReport(ds, records, c.month, at(c.now)),
  yearReport: (c: { now: string; year: number }) => yearReport(ds, records, c.year, at(c.now)),
  yearAvailable: (c: { now: string; year: number }) => yearReportAvailable(ds, c.year, at(c.now)),
  yearReportYears: (c: { now: string }) => yearReportYears(ds, at(c.now)),
  notices: (c: { now: string; seen: string[] }) => reportNotices(ds, c.seen, at(c.now)),
}

// REPORTS_FIXTURE_WRITE=1 riscrive i risultati attesi dagli ingressi: poi si rilegge il diff a occhio (e il test sotto ne controlla i numeri chiave a mano).
if (process.env.REPORTS_FIXTURE_WRITE) {
  const fx = read()
  for (const k of ['monthReport', 'yearReport', 'yearAvailable', 'yearReportYears', 'notices'] as const) {
    for (const c of fx[k] as { expected?: unknown }[]) c.expected = compute[k](c as never)
  }
  const lines = Object.entries(fx).map(([k, v]) => (Array.isArray(v) ? `  ${JSON.stringify(k)}: [\n${v.map((x) => `    ${JSON.stringify(x)}`).join(',\n')}\n  ]` : `  ${JSON.stringify(k)}: ${JSON.stringify(v)}`))
  writeFileSync(FIXTURE, `{\n${lines.join(',\n')}\n}\n`)
}
const fx = read()

test('report: il fuso dei vettori è quello di Roma', () => {
  assert.equal(fx.timeZone, 'Europe/Rome')
  assert.equal(new Date(2026, 2, 29, 12).getTimezoneOffset(), -120)
})

test('report: addMonths', () => {
  for (const c of fx.months) assert.equal(addMonths(c.month, c.n), c.expected)
})

test('report: i vettori del mese', () => {
  for (const c of fx.monthReport) assert.deepEqual(compute.monthReport(c), c.expected, c.name)
})

test('report: i vettori dell\'anno', () => {
  for (const c of fx.yearReport) assert.deepEqual(compute.yearReport(c), c.expected, c.name)
})

test('report: quando esiste il riepilogo dell\'anno', () => {
  for (const c of fx.yearAvailable) assert.equal(compute.yearAvailable(c), c.expected, `${c.now} ${c.year}`)
  for (const c of fx.yearReportYears) assert.deepEqual(compute.yearReportYears(c), c.expected, c.now)
})

test('report: gli avvisi', () => {
  for (const c of fx.notices) assert.deepEqual(compute.notices(c), c.expected, c.name)
})

test('report: la serie di settimane più lunga', () => {
  for (const c of fx.streak) assert.deepEqual(longestWeekStreak(c.days), c.expected, c.days.join(' '))
})

// ---- numeri chiave letti a mano, per non fidarsi solo di ciò che la funzione ha scritto nella fixture ----------------

test('report: marzo 2026 (a mano)', () => {
  const r = monthReport(ds, records, '2026-03', at('2026-12-08T10:00:00Z'))
  // w09 (1 marzo a Roma), w10, w11, w12: quattro allenamenti in tre giorni; febbraio ne aveva tre (w06, w07, w08)
  assert.deepEqual(r.days, ['2026-03-01', '2026-03-05', '2026-03-12'])
  assert.equal(r.compare.current.workouts, 4)
  assert.equal(r.compare.previous.workouts, 3)
  assert.equal(r.compare.delta.workouts, 1)
  // serie: w09 2 + w10 1 + w11 2 + w12 1; durata: 3000 + 3000 + 3000 + 1200
  assert.equal(r.compare.current.sets, 6)
  assert.equal(r.compare.current.seconds, 10_200)
  // volume: 60*8*2 + 110*5 + 77*5 + 45*8 + 24*10
  assert.equal(r.compare.current.volume, 960 + 550 + 385 + 360 + 240)
  assert.equal(r.partial, false)
  assert.equal(r.bars.length, 12)
  assert.equal(r.bars[11]!.month, '2026-03')
  assert.equal(r.bars[0]!.month, '2025-04')
  // il record di mezzanotte (22:59 UTC del 28 febbraio... qui 23:10) è del 1 marzo
  assert.deepEqual(r.records.map((x) => x.uuid), ['r5'])
})

test('report: dicembre in corso non conta i giorni futuri', () => {
  const r = monthReport(ds, records, '2026-12', at('2026-12-08T10:00:00Z'))
  assert.equal(r.partial, true)
  assert.deepEqual(r.days, ['2026-12-01', '2026-12-03', '2026-12-07'])
  assert.deepEqual(r.records.map((x) => x.uuid), ['r7', 'r8'])
  assert.equal(r.compare.previous.workouts, 2) // novembre: w13, w14 (w15 è del 1 dicembre a Roma)
})

test('report: mese senza allenamenti e mese futuro', () => {
  for (const [m, delta] of [['2026-04', -4], ['2027-02', 0]] as const) { // aprile: marzo ne aveva 4
    const r = monthReport(ds, records, m, at('2026-12-08T10:00:00Z'))
    assert.deepEqual([r.compare.current.workouts, r.compare.delta.workouts, r.days.length, r.records.length, r.exercises.length], [0, delta, 0, 0, 0], m)
  }
})

test('report: 2026 (a mano)', () => {
  const r = yearReport(ds, records, 2026, at('2026-12-08T10:00:00Z'))
  assert.equal(r.totals.workouts, 17) // w01...w17: w00 è del 2025, w18 è nel futuro
  assert.equal(r.first?.id, 'w01')
  assert.equal(r.first?.day, '2026-01-01')
  assert.equal(r.last?.id, 'w17')
  // settimane da lunedì: 29 dic (w01), 5 gen, 12 gen, 19 gen, 26 gen, 2 feb, 9 feb = 7 di fila
  assert.deepEqual(r.streak, { weeks: 7, from: '2025-12-29', to: '2026-02-09' })
  assert.equal(r.bestMonth, '2026-01') // gennaio 5 allenamenti (w01...w05), febbraio 3, marzo 4
  assert.equal(r.trainedDays, 16) // w11 e w12 sono dello stesso giorno
  assert.equal(r.records.length, 8) // r1...r8, r9 è nel futuro
})

test('report: gli anni con il riepilogo', () => {
  assert.deepEqual(yearReportYears(ds, at('2026-12-08T10:00:00Z')), [2026])
  assert.deepEqual(yearReportYears(ds, at('2026-10-08T10:00:00Z')), [])
  // meno di 12 allenamenti: niente riepilogo, anche a dicembre
  assert.equal(yearReportAvailable(ds.filter((d) => d.id !== 'w02'), 2026, at('2026-12-08T10:00:00Z')), true) // 16
  assert.equal(yearReportAvailable(ds.filter((d) => !['w02', 'w03', 'w04', 'w05', 'w06', 'w07'].includes(d.id)), 2026, at('2026-12-08T10:00:00Z')), false) // 11
})

test('report: i mesi che si possono aprire', () => {
  assert.deepEqual(reportMonths(ds, at('2026-12-08T10:00:00Z')), { first: '2025-12', last: '2026-12' })
  assert.equal(reportMonths([], at('2026-12-08T10:00:00Z')), null)
})
