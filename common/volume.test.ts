import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { bodyWeightOn, sessionVolume, volumeOf } from './volume.ts'
import { setVolume, workoutVolume } from './stats.ts'
import { MEASURES, type Measure } from './domain.ts'

const fx = JSON.parse(readFileSync(new URL('./fixtures/volume.json', import.meta.url), 'utf8'))
const ms = (local: string) => new Date(local).getTime()
const weighIns = (xs: { date: string; weight: number }[]) => xs.map((w) => ({ date: ms(w.date), weight: w.weight }))

test('peso corporeo del giorno (fixture condivisa)', () => {
  for (const c of fx.bodyWeightOn) assert.equal(bodyWeightOn(weighIns(c.weighIns), ms(c.at)), c.expected, c.name)
})

test('volume della sessione con il peso corporeo (fixture condivisa)', () => {
  for (const c of fx.sessions) {
    const measures = c.measures as Record<string, Measure>
    const sets = c.sets.map((s: { exercise: string | null; weight: number; reps: number; isWarmup?: boolean }) => ({ ...s, isWarmup: s.isWarmup === true }))
    assert.equal(sessionVolume({ date: ms(c.date), sets }, (e) => measures[e], weighIns(c.weighIns)), c.expected, c.name)
  }
})

test('senza tipo di misura (o peso x ripetizioni) i numeri sono identici a quelli di stats.ts, con o senza pesate', () => {
  const sets = [[60, 10], [100, 3], [0, 20], [22.5, 7], [0, 0], [1999, 1]].map(([weight, reps], i) => ({ exercise: i % 2 ? 'a' : null, weight, reps, isWarmup: i === 4 }))
  const old = workoutVolume({ date: 0, sets })
  for (const w of [[], [{ date: -1, weight: 80 }], [{ date: 5, weight: 55 }]]) {
    assert.equal(sessionVolume({ date: 0, sets }, () => undefined, w), old)
  }
  for (const s of sets) {
    assert.equal(volumeOf(s, undefined, 80), setVolume(s))
    // i tipi che non usano il corpo restano come prima; senza pesate nessun tipo cambia
    for (const m of MEASURES) {
      if (!['reps', 'weighted', 'assisted'].includes(m)) assert.equal(volumeOf(s, m, 80), setVolume(s), m)
      assert.equal(volumeOf(s, m, null), setVolume(s), m)
    }
  }
})
