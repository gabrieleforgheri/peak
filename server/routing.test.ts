import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { parseRelease, parseUsers, percentOk, bucket, slotFor, goesToNew, type Release, type Slot } from './routing.ts'

interface Case {
  name: string; state: Partial<Release>; user: { id: number; username: string } | null; up?: Record<Slot, boolean>; expected: Slot | null
}
const { cases } = JSON.parse(readFileSync(join(import.meta.dirname, 'fixtures/routing.json'), 'utf8')) as { cases: Case[] }

for (const c of cases) {
  test(`instrada: ${c.name}`, () => {
    const state: Release = { commit: { blue: '', green: '' }, ...c.state } as Release
    assert.equal(slotFor(state, c.user, c.up ?? { blue: true, green: true }), c.expected)
  })
}

test('instrada: chi e dentro al 10% resta dentro a ogni percentuale più alta, e la quota è circa quella', () => {
  const base: Release = { active: 'blue', users: [], percent: 0, commit: { blue: '', green: '' } }
  const steps = [0, 5, 10, 25, 50, 100]
  let before = new Set<number>()
  for (const p of steps) {
    const now = new Set<number>()
    for (let id = 1; id <= 5000; id++) if (goesToNew({ ...base, percent: p }, { id, username: `u${id}` })) now.add(id)
    for (const id of before) assert.ok(now.has(id), `l'utente ${id} esce salendo a ${p}%`)
    assert.ok(Math.abs(now.size / 50 - p) < 3, `a ${p}% sono dentro ${now.size / 50}%`)
    before = now
  }
  assert.equal(before.size, 5000)
})

test('instrada: il secchio non cambia da una chiamata all\'altra', () => {
  assert.equal(bucket(42), bucket(42))
  assert.ok(bucket(42) >= 0 && bucket(42) < 100)
})

test('instrada: un file rotto o strano vale «tutti sull\'attivo»', () => {
  const empty = { active: 'blue', users: [], percent: 0, commit: { blue: '', green: '' } }
  for (const bad of [null, 5, 'x', [], {}, { active: 'rosso', users: [], percent: 0 }, { active: 'green', users: 'gab', percent: 0 },
    { active: 'green', users: [], percent: 101 }, { active: 'green', users: [], percent: 1.5 }, { active: 'green', users: [3], percent: 0 }])
    assert.deepEqual(parseRelease(bad), empty, JSON.stringify(bad))
  const ok = parseRelease({ active: 'green', users: ['Gab', 'gab', ' anna'], percent: 25, commit: { blue: 'abc1234', green: 'zzz' } })
  assert.deepEqual(ok, { active: 'green', users: ['gab', 'anna'], percent: 25, commit: { blue: 'abc1234', green: '' } })
})

test('instrada: validazione di elenco e percentuale', () => {
  assert.deepEqual(parseUsers([' Gab ', 'gab', 'Anna']), ['gab', 'anna'])
  assert.equal(parseUsers(['']), null)
  assert.equal(parseUsers('gab'), null)
  assert.equal(parseUsers(Array(101).fill('a')), null)
  assert.ok(percentOk(0) && percentOk(100) && !percentOk(-1) && !percentOk('5') && !percentOk(2.5))
})
