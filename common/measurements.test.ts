import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { forWire, hasContent, keepLocalPhoto, lastValues, lengthShown, lengthToCm, seriesOf, weeklyAverages, weeklyTrend, type MeasurementEntry } from './measurements.ts'
import { weekStart } from './stats.ts'
import type { MeasurementDoc } from './docs.ts'

const fx = JSON.parse(readFileSync(new URL('./fixtures/measurements.json', import.meta.url), 'utf8'))
const ms = (local: string) => new Date(local).getTime()
const dayOf = (t: number) => { const d = new Date(t); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}` }

test('media settimanale del peso (fixture condivisa)', () => {
  for (const c of fx.weeks) {
    const entries = c.entries.map((e: { date: string; weight: number }) => ({ date: ms(e.date), weight: e.weight }))
    const weeks = weeklyAverages(entries).map((w) => ({ weekStart: dayOf(w.weekStart), average: w.average, count: w.count }))
    assert.deepEqual(weeks, c.weeks, c.name)
    assert.deepEqual(weeklyTrend(entries), c.trend, c.name)
  }
})

test('la media non cambia l\'ordine né i dati di partenza', () => {
  const entries = [{ date: ms('2026-11-04T08:00'), weight: 80 }, { date: ms('2026-11-03T08:00'), weight: 82 }]
  const copy = structuredClone(entries)
  weeklyAverages(entries)
  weeklyTrend(entries)
  assert.deepEqual(entries, copy)
  assert.equal(weekStart(entries[0].date), ms('2026-11-02T00:00'))
})

test('ultimo valore di ogni campo (i campi vuoti lo mostrano in grigio)', () => {
  for (const c of fx.last) {
    const entries: MeasurementEntry[] = c.entries.map((e: Record<string, unknown>) => ({ ...e, date: ms(e.date as string) }))
    assert.deepEqual(lastValues(entries), c.expected, c.name)
  }
  assert.deepEqual(seriesOf([{ date: 2, waist: 80 }, { date: 1, waist: 81 }, { date: 3, hips: 90 }], 'waist'), [{ date: 1, value: 81 }, { date: 2, value: 80 }])
})

test('centimetri e pollici', () => {
  for (const c of fx.lengths) {
    if ('shown' in c) assert.equal(lengthShown(c.cm, c.unit), c.shown)
    else assert.equal(lengthToCm(c.typed, c.unit), c.cm)
  }
})

test('foto che resta sul dispositivo: non parte, e non si perde quando la voce torna dal server', () => {
  for (const c of fx.photo) assert.deepEqual(forWire(c.doc as MeasurementDoc, (s) => c.onAccount.includes(s)), c.wire, c.name)
  for (const c of fx.pull) assert.deepEqual(keepLocalPhoto(c.incoming, c.local, (s) => c.onAccount.includes(s)), c.result, c.name)
})

test('una voce ha contenuto se ha un valore, una foto o una nota non vuota', () => {
  assert.equal(hasContent({}), false)
  assert.equal(hasContent({ note: '  ' }), false)
  assert.equal(hasContent({ note: 'x' }), true)
  assert.equal(hasContent({ bodyFat: 0 }), true, 'zero e\' un valore')
  assert.equal(hasContent({ photo: 'a' }), true)
})
