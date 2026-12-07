// La tabella delle serie: i vettori di fixtures/session.json sono gli stessi che esegue la gemella Swift.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import type { RowType, TemplateItem } from './docs.ts'
import type { Measure } from './domain.ts'
import { summarizeRows } from './plan.ts'
import {
  columnsOf, convertRows, nextRow, prefillRows, previousRows, previousSets, previousWorkout, restFor, restStarts, rowLabels, rowOrder, rowType,
  tableRows, tickValues, type OrderItem, type PrevSet, type PrevWorkout, type TRow, type TSet,
} from './session.ts'

const F = JSON.parse(readFileSync(new URL('./fixtures/session.json', import.meta.url), 'utf8'))
const cases = <T = any>(k: string): T[] => F[k]

test('tableRows', () => {
  for (const c of cases('tableRows')) {
    const got = tableRows(c.item as TemplateItem, c.sets as TSet[]).map((r) => ({ id: r.id, kind: r.kind, set: r.set?.uuid ?? null }))
    assert.deepEqual(got, c.expected, c.name)
  }
})

test('rowType: il tipo della serie fatta vince su quello della riga', () => {
  for (const c of cases('rowTypes')) {
    const rows: TRow[] = c.rows.map((x: { row: RowType; set: string | null }) => ({
      id: 'x', kind: 'plan', row: { id: 'x', type: x.row, weight: null, repsMin: 0, repsMax: 0 },
      set: x.set === null ? null : { uuid: 'x', weight: 1, reps: 1, order: 0, isWarmup: x.set === 'warmup', ...(x.set === 'failure' || x.set === 'drop' ? { type: x.set } : {}) },
    }))
    assert.deepEqual(rows.map(rowType), c.expected, c.name)
  }
})

test('rowLabels', () => { for (const c of cases('labels')) assert.deepEqual(rowLabels(c.types), c.expected, c.name) })

test('convertRows', () => { for (const c of cases('convert')) assert.deepEqual(convertRows(c.item, c.sets, c.ids), c.expected, c.name) })

test('previousWorkout e previousSets', () => {
  for (const c of cases('previousWorkout')) assert.equal(previousWorkout(c.exercise, c.current, c.workouts as PrevWorkout[], c.sets as PrevSet[], c.from), c.expected, c.name)
  for (const c of cases('previousSets')) assert.deepEqual(previousSets(c.exercise, c.workout, c.sets as PrevSet[]).map((s) => s.uuid), c.expected, c.name)
})

test('previousRows: per posizione, senza mescolare riscaldamento e lavoro né uno e due arti', () => {
  for (const c of cases('previousRows')) assert.deepEqual(previousRows(c.prev, c.lines).map((s) => s?.uuid ?? null), c.expected, c.name)
})

test('prefillRows', () => { for (const c of cases('prefill')) assert.deepEqual(prefillRows(c.prev, c.ids), c.expected, c.name) })

test('restFor: scheda, macchinario spento, macchinario, generale, poi il riscaldamento', () => {
  for (const c of cases('restFor')) assert.equal(restFor(c.in, c.warmup, c.percent), c.expected, c.name)
})

test('rowOrder, nextRow, restStarts', () => {
  for (const c of cases('rowOrder')) {
    assert.deepEqual(rowOrder(c.items as OrderItem[]).map((e) => ({ rowId: e.rowId, group: e.group, round: e.round })), c.expected, c.name)
  }
  for (const c of cases('nextRow')) assert.equal(nextRow(rowOrder(c.items), c.after ?? undefined)?.rowId ?? null, c.expected, c.name)
  for (const c of cases('restStarts')) assert.equal(restStarts(rowOrder(c.items), c.row), c.expected, c.name)
})

test('tickValues: il grigio, il peso 0 solo dove vale, mai uno 0 al posto di un campo vuoto', () => {
  for (const c of cases('tickValues')) assert.deepEqual(tickValues(c.measure as Measure | undefined, c.row, c.prev, c.hint), c.expected, c.name)
})

test('columnsOf', () => { for (const c of cases('columns')) assert.deepEqual(columnsOf(c.measure), c.expected, String(c.measure)) })

test('la tabella e i vecchi campi: convertRows poi summarizeRows non perde le serie fatte', () => {
  const item: TemplateItem = { exercise: 'E', sets: 3, repsMin: 8, repsMax: 10, weight: 60 }
  const done: TSet[] = [{ uuid: 's1', weight: 60, reps: 9, isWarmup: false, order: 0 }]
  const rows = convertRows(item, done, ['n1', 'n2'])
  assert.equal(rows.length, 3)
  assert.deepEqual(summarizeRows(rows), { sets: 3, repsMin: 8, repsMax: 10, weight: 60 })
})
