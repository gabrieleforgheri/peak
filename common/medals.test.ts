import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { medals, medalTotals, tierDates, type MedalInput } from './medals.ts'

const none: MedalInput = { sessions: 0, records: 0, streak: 0, volumeKg: 0, bestOneRm: 0, machines: 0, friends: 0, sets: 0, heaviestKg: 0 }
const byId = (i: MedalInput, id: string) => medals(i).find((m) => m.id === id)!

test('medaglie: livelli alle soglie, mai prima', () => {
  assert.equal(byId(none, 'sessions').tier, 0)
  assert.equal(byId({ ...none, sessions: 9 }, 'sessions').tier, 0)
  assert.equal(byId({ ...none, sessions: 10 }, 'sessions').tier, 1)
  assert.equal(byId({ ...none, sessions: 100 }, 'sessions').tier, 2)
  assert.equal(byId({ ...none, sessions: 365 }, 'sessions').tier, 3)
  assert.equal(byId({ ...none, friends: 3 }, 'friends').tier, 1)
})

test('medaglie: avanzamento verso il livello dopo, oro = completo', () => {
  const a = byId({ ...none, sessions: 55 }, 'sessions') // fra 10 e 100: metà strada
  assert.equal(a.next, 100)
  assert.ok(Math.abs(a.progress - 0.5) < 1e-9)
  assert.equal(byId({ ...none, sessions: 0 }, 'sessions').progress, 0)
  const gold = byId({ ...none, sessions: 400 }, 'sessions')
  assert.deepEqual([gold.next, gold.progress], [null, 1])
})

test('medaglie: totali', () => {
  assert.deepEqual(medalTotals(medals(none)), { earned: 0, total: 27 })
  assert.deepEqual(medalTotals(medals({ ...none, sessions: 100, records: 10, streak: 4 })), { earned: 4, total: 27 })
})

test('date dei livelli: il primo istante in cui il livello c\'era, solo per quelli presi', () => {
  // sessioni = quanti istanti sono passati (1 per istante): bronzo a 10, argento a 100
  const times = Array.from({ length: 120 }, (_, i) => (i + 1) * 1000)
  const at = (ms: number) => medals({ ...none, sessions: ms / 1000 })
  const current = at(120_000)
  const d = tierDates([...times].reverse(), at, current) // l'ordine in ingresso non conta
  assert.deepEqual(d.sessions, [10_000, 100_000, null]) // oro non preso: niente data
  assert.deepEqual(d.records, [null, null, null])
  assert.deepEqual(tierDates([], at, current).sessions, [null, null, null])
})

test('date dei livelli: una serie persa e riconquistata vale dal primo momento', () => {
  const vals = new Map([[1, 5], [2, 0], [3, 5]]) // settimane di fila nei tre istanti
  const at = (ms: number) => medals({ ...none, streak: vals.get(ms)! })
  assert.deepEqual(tierDates([1, 2, 3], at, at(3)).streak, [1, null, null])
})

test('medaglie: la fixture condivisa con Swift (soglie, livello, prossima soglia, avanzamento)', () => {
  const fx = JSON.parse(readFileSync(new URL('./fixtures/medals.json', import.meta.url), 'utf8')) as {
    cases: { name: string; input: MedalInput; expect: Record<string, { tier: number; next: number | null; progress: number }> }[]
  }
  for (const c of fx.cases) {
    const list = medals(c.input)
    assert.equal(list.length, Object.keys(c.expect).length, c.name)
    for (const m of list) {
      const e = c.expect[m.id]!
      assert.equal(m.tier, e.tier, `${c.name}: ${m.id} livello`)
      assert.equal(m.next, e.next, `${c.name}: ${m.id} prossima`)
      assert.ok(Math.abs(m.progress - e.progress) < 1e-5, `${c.name}: ${m.id} avanzamento`)
    }
  }
})
