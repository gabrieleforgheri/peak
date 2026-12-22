import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { addItem, blankItem, differsFromTemplate, expandItem, planChanges, updatedTemplateItems, itemFromSets, joinSuperset, leaveSuperset, moveItem, nextRow, placeDays, removeItem, replaceItem, sessionItems, summarizeRows, withNewRowIds, withRows, withTargets } from './plan.ts'
import { cleanItems } from './docs.ts'

const item = (exercise: string, sets = 4) => ({ exercise, sets, repsMin: 8, repsMax: 10, weight: 60 })
const set = (exercise: string | null, weight: number, reps: number, isWarmup = false) => ({ exercise, weight, reps, isWarmup })
const all = () => true

test('itemFromSets: serie di lavoro, rip min–max, peso massimo; il riscaldamento non conta', () => {
  const sets = [set('a', 20, 12, true), set('a', 60, 10), set('a', 70, 8), set('b', 5, 5)]
  assert.deepEqual(itemFromSets('a', sets), { exercise: 'a', sets: 2, repsMin: 8, repsMax: 10, weight: 70 })
  assert.deepEqual(itemFromSets('c', sets), blankItem('c'))
})

test('sessionItems: piano, poi gli esercizi fuori piano; i macchinari spariti si saltano', () => {
  const plan = [item('a'), item('gone'), item('b')]
  const sets = [set('c', 30, 10), set('a', 60, 8)]
  const ex = (id: string) => id !== 'gone'
  assert.deepEqual(sessionItems(plan, sets, ex).map((i) => i.exercise), ['a', 'b', 'c'])
  assert.deepEqual(sessionItems(plan, sets, ex)[2], blankItem('c'))
  assert.deepEqual(sessionItems(plan, sets, ex, 'targets')[2], itemFromSets('c', sets))
  assert.deepEqual(sessionItems(plan, sets, ex, 'targets')[0], item('a'), 'gli obiettivi scritti restano')
  assert.deepEqual(sessionItems(plan, sets, ex, 'done')[0], itemFromSets('a', sets), 'fatto vince sull\'obiettivo')
  assert.deepEqual(sessionItems(plan, sets, ex, 'done')[1], item('b'), 'senza serie resta l\'obiettivo')
})

test('la nota di oggi (today): resta nella lista di oggi, non va in una scheda né in un allenamento nuovo', () => {
  const plan = [{ ...item('a'), note: 'scheda', today: 'solo oggi' }]
  assert.equal(sessionItems(plan, [], all)[0].today, 'solo oggi')
  for (const mode of ['targets', 'done'] as const) assert.ok(!('today' in sessionItems(plan, [set('a', 60, 8)], all, mode)[0]), mode)
  assert.deepEqual(withNewRowIds(plan, () => 'x')[0], { ...item('a'), note: 'scheda' })
})

test('superset: raggruppare e togliere (fixture plan.json)', () => {
  const F = JSON.parse(readFileSync(new URL('./fixtures/plan.json', import.meta.url), 'utf8'))
  const mk = (l: [string, number | null][]) => l.map(([e, s]) => ({ ...item(e), ...(s === null ? {} : { superset: s }) }))
  const pairs = (l: { exercise: string; superset?: number }[]) => l.map((i) => [i.exercise, i.superset ?? null])
  for (const c of F.superset) {
    const out = 'join' in c ? joinSuperset(mk(c.items), c.join) : 'remove' in c ? removeItem(mk(c.items), c.remove) : leaveSuperset(mk(c.items), c.leave)
    assert.deepEqual(pairs(out), c.expected, c.name)
  }
})

test('aggiungi, togli, sostituisci, sposta', () => {
  const l = [item('a'), item('b'), item('c')]
  assert.deepEqual(addItem(l, 'd').map((i) => i.exercise), ['a', 'b', 'c', 'd'])
  assert.equal(addItem(l, 'a'), l, 'già in lista: nulla')
  assert.deepEqual(removeItem(l, 'b').map((i) => i.exercise), ['a', 'c'])
  const r = replaceItem(l, 'b', 'x')
  assert.deepEqual(r[1], { exercise: 'x', sets: 4, repsMin: 8, repsMax: 10, weight: null })
  assert.equal(replaceItem(l, 'b', 'c'), l, 'l\'altro è già in lista: nulla')
  assert.deepEqual(moveItem(l, 'c', -1).map((i) => i.exercise), ['a', 'c', 'b'])
  assert.equal(moveItem(l, 'a', -1), l)
  assert.equal(moveItem(l, 'c', 1), l)
})

test('differsFromTemplate: conta esercizi e ordine, non gli obiettivi', () => {
  const tpl = [item('a'), item('b'), item('gone')]
  const ex = (id: string) => id !== 'gone'
  assert.equal(differsFromTemplate([item('a', 1), item('b', 9)], tpl, ex), false)
  assert.equal(differsFromTemplate([item('b'), item('a')], tpl, ex), true)
  assert.equal(differsFromTemplate([item('a')], tpl, ex), true)
  assert.equal(differsFromTemplate([item('a'), item('b'), item('c')], tpl, all), true)
})

import { suggestTemplateIcon } from './template-icon.ts'
test('icona suggerita dal nome della scheda', () => {
  assert.equal(suggestTemplateIcon('Push 1'), 'muscle:petto')
  assert.equal(suggestTemplateIcon('Pull 2'), 'muscle:schiena')
  assert.equal(suggestTemplateIcon('Legs'), 'muscle:gambe')
  assert.equal(suggestTemplateIcon('Giorno B – Gambe'), 'muscle:gambe')
  assert.equal(suggestTemplateIcon('Spalle e braccia'), 'muscle:spalle')
  assert.equal(suggestTemplateIcon('Mattina'), '')
})

// ---- serie previste (fixture condivisa con Swift: common/fixtures/plan.json) ----------------------------------------------
const fx = JSON.parse(readFileSync(new URL('./fixtures/plan.json', import.meta.url), 'utf8'))

for (const c of fx.summary) test(`plan.json, campi vecchi dalle righe: ${c.name}`, () => assert.deepEqual(summarizeRows(c.rows), c.expected))
for (const c of fx.expand) test(`plan.json, riga espansa: ${c.name}`, () => assert.deepEqual(expandItem(c.item, c.ids), c.expected))
for (const c of fx.copy) test(`plan.json, copia con id nuovi: ${c.name}`, () => {
  let k = 0
  assert.deepEqual(withNewRowIds(c.items, () => c.ids[k++]), c.expected)
})
for (const c of fx.targets) test(`plan.json, obiettivo cambiato: ${c.name}`, () => assert.deepEqual(withTargets(c.item, c.targets), c.expected))

test('plan.json: le righe, gli espansi e le copie passano il validatore', () => {
  assert.ok(fx.summary.filter((c: { rows: unknown[] }) => c.rows.length <= 30).every((c: { rows: unknown[] }) => cleanItems([{ exercise: fx.expand[0].item.exercise, rows: c.rows }]) !== null))
  for (const c of fx.copy) assert.deepEqual(cleanItems(c.expected), c.expected)
  for (const c of fx.expand) assert.deepEqual(cleanItems([{ ...c.item, rows: c.expected }])?.[0]?.rows ?? [], c.expected)
})

test('withNewRowIds: due allenamenti dalla stessa scheda non hanno mai una serie prevista con lo stesso id', () => {
  const tpl = [{ ...item('a'), rows: expandItem(item('a', 3)) }]
  const ids = (l: typeof tpl) => l.flatMap((i) => i.rows.map((r) => r.id))
  const a = ids(withNewRowIds(tpl) as typeof tpl), b = ids(withNewRowIds(tpl) as typeof tpl)
  assert.equal(new Set([...ids(tpl), ...a, ...b]).size, 9)
})

test('replaceItem: le serie previste restano ma senza il peso dell\'altro macchinario; nota e superset restano', () => {
  const from = { ...item('a'), rows: expandItem(item('a', 2)), note: 'n', superset: 1, rest: 60 }
  const [out] = replaceItem([from], 'a', 'b')
  assert.equal(out.exercise, 'b')
  assert.deepEqual(out.rows?.map((r) => r.weight), [null, null])
  assert.deepEqual([out.note, out.superset, out.rest], ['n', 1, 60])
})

test('sessionItems "done": serie fatte vincono sull\'obiettivo ma recupero, nota e superset restano', () => {
  const p = { ...item('a'), rest: 0, note: 'n', superset: 2, rows: expandItem(item('a', 4)) }
  const [out] = sessionItems([p], [set('a', 70, 6)], all, 'done')
  assert.deepEqual(out, { exercise: 'a', sets: 1, repsMin: 6, repsMax: 6, weight: 70, rest: 0, note: 'n', superset: 2 })
})

test('serie previste e giorni spostati (fixture program-days.json)', () => {
  const F = JSON.parse(readFileSync(new URL('./fixtures/program-days.json', import.meta.url), 'utf8'))
  for (const c of F.withRows) assert.deepEqual(withRows(c.item, c.rows), c.expected, c.name)
  for (const c of F.nextRow) assert.deepEqual(nextRow(c.rows, c.id), c.expected, c.name)
  for (const c of F.place) {
    const out = placeDays(c.order, c.days.map(([id, program, weekday]: [string, string, number]) => ({ id, program, weekday })), c.programs.map(([id, useDays]: [string, boolean]) => ({ id, useDays })))
    assert.deepEqual(out.map((d) => [d.id, d.program, d.weekday, d.sortIndex]), c.expected, c.name)
  }
})

test('cosa è cambiato rispetto alla scheda e la scheda aggiornata (fixture plan.json: changes, update)', () => {
  for (const c of fx.changes) assert.deepEqual(planChanges(c.today, c.template, (id) => !c.gone?.includes(id), c.done), c.expected, c.name)
  for (const c of fx.update) assert.deepEqual(updatedTemplateItems(c.today, c.template, c.done), c.expected, c.name)
})
