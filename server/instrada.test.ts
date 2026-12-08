import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { parseRilascio, parseUtenti, percentualeOk, secchio, slotPer, vaAlNuovo, type Rilascio, type Slot } from './instrada.ts'

interface Caso {
  nome: string; stato: Partial<Rilascio>; utente: { id: number; username: string } | null; su?: Record<Slot, boolean>; atteso: Slot | null
}
const { casi } = JSON.parse(readFileSync(join(import.meta.dirname, 'fixtures/instrada.json'), 'utf8')) as { casi: Caso[] }

for (const c of casi) {
  test(`instrada: ${c.nome}`, () => {
    const stato: Rilascio = { commit: { blu: '', verde: '' }, ...c.stato } as Rilascio
    assert.equal(slotPer(stato, c.utente, c.su ?? { blu: true, verde: true }), c.atteso)
  })
}

test('instrada: chi e dentro al 10% resta dentro a ogni percentuale più alta, e la quota è circa quella', () => {
  const base: Rilascio = { attivo: 'blu', utenti: [], percentuale: 0, commit: { blu: '', verde: '' } }
  const steps = [0, 5, 10, 25, 50, 100]
  let before = new Set<number>()
  for (const p of steps) {
    const now = new Set<number>()
    for (let id = 1; id <= 5000; id++) if (vaAlNuovo({ ...base, percentuale: p }, { id, username: `u${id}` })) now.add(id)
    for (const id of before) assert.ok(now.has(id), `l'utente ${id} esce salendo a ${p}%`)
    assert.ok(Math.abs(now.size / 50 - p) < 3, `a ${p}% sono dentro ${now.size / 50}%`)
    before = now
  }
  assert.equal(before.size, 5000)
})

test('instrada: il secchio non cambia da una chiamata all\'altra', () => {
  assert.equal(secchio(42), secchio(42))
  assert.ok(secchio(42) >= 0 && secchio(42) < 100)
})

test('instrada: un file rotto o strano vale «tutti sull\'attivo»', () => {
  const vuoto = { attivo: 'blu', utenti: [], percentuale: 0, commit: { blu: '', verde: '' } }
  for (const bad of [null, 5, 'x', [], {}, { attivo: 'rosso', utenti: [], percentuale: 0 }, { attivo: 'verde', utenti: 'gab', percentuale: 0 },
    { attivo: 'verde', utenti: [], percentuale: 101 }, { attivo: 'verde', utenti: [], percentuale: 1.5 }, { attivo: 'verde', utenti: [3], percentuale: 0 }])
    assert.deepEqual(parseRilascio(bad), vuoto, JSON.stringify(bad))
  const ok = parseRilascio({ attivo: 'verde', utenti: ['Gab', 'gab', ' anna'], percentuale: 25, commit: { blu: 'abc1234', verde: 'zzz' } })
  assert.deepEqual(ok, { attivo: 'verde', utenti: ['gab', 'anna'], percentuale: 25, commit: { blu: 'abc1234', verde: '' } })
})

test('instrada: validazione di elenco e percentuale', () => {
  assert.deepEqual(parseUtenti([' Gab ', 'gab', 'Anna']), ['gab', 'anna'])
  assert.equal(parseUtenti(['']), null)
  assert.equal(parseUtenti('gab'), null)
  assert.equal(parseUtenti(Array(101).fill('a')), null)
  assert.ok(percentualeOk(0) && percentualeOk(100) && !percentualeOk(-1) && !percentualeOk('5') && !percentualeOk(2.5))
})
