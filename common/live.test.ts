// Le regole dell'allenamento in corso della fase 1 (HEVY 1.10-1.18): i vettori di fixtures/*.json sono gli stessi della gemella Swift.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { liveRecords } from './live-records.ts'
import { nearestLoadable, warmupPlanFor, type Measure, type Perf, type WarmupSetting } from './domain.ts'
import { digestWorkout } from './statistics.ts'
import { soundGain, type VolumeKind } from './sound.ts'
import { editTimes, endPause, startPause, workoutSeconds, type TimeSpan } from './stats.ts'

const load = (name: string) => JSON.parse(readFileSync(new URL(`./fixtures/${name}.json`, import.meta.url), 'utf8'))
const ms = (iso: string | undefined | null): number | undefined => (iso ? Date.parse(iso) : undefined)
const span = (w: { date: string; endedAt?: string; paused?: number; pausedAt?: string }): TimeSpan => ({ date: ms(w.date)!, endedAt: ms(w.endedAt) ?? null, paused: w.paused ?? 0, pausedAt: ms(w.pausedAt) ?? null })
const iso = (n: number | null | undefined) => (n == null ? null : new Date(n).toISOString().replace('.000Z', 'Z'))

// ---- 1.14 durata e pausa ----
const D = load('duration')
test('durata: una sola funzione per ogni posto', () => {
  for (const c of D.seconds) assert.equal(workoutSeconds(span(c.w), Date.parse(c.now)), c.expected, c.name)
})
test('pausa: avvio, ripresa e fine in pausa', () => {
  for (const c of D.pause) {
    const s = { paused: c.state.paused, pausedAt: ms(c.state.pausedAt) ?? null }
    const out = (c.op === 'start' ? startPause : endPause)(s, Date.parse(c.now))
    assert.deepEqual({ paused: out.paused, ...(out.pausedAt != null ? { pausedAt: iso(out.pausedAt) } : {}) }, c.expected, c.name)
  }
})
test('modifica di inizio e durata', () => {
  for (const c of D.edit) {
    const out = editTimes(span(c.w), { date: ms(c.edit.date), seconds: c.edit.seconds }, Date.parse(c.now))
    assert.deepEqual({ date: iso(out.date), endedAt: iso(out.endedAt) }, { date: c.expected.date, endedAt: c.expected.endedAt }, c.name)
  }
})

// ---- 1.15 record in diretta ----
test('record in diretta: i tipi battuti, nessuno la prima volta', () => {
  for (const c of load('live-records').kinds) assert.deepEqual(liveRecords(c.measure, c.p as Perf, c.prior as Perf[]), c.expected, c.name)
})

// ---- 1.10 riscaldamento ----
test('riscaldamento: i passi, la griglia del macchinario, la sbarra e il tipo di misura', () => {
  for (const c of load('warmup').plans) {
    const got = warmupPlanFor(c.measure as Measure | undefined, c.base, c.step, c.steps as WarmupSetting[] | undefined, c.bar ?? 0).map((s) => ({ percent: Math.round(s.percent * 100), reps: s.reps, weight: s.weight }))
    assert.deepEqual(got, c.expected, c.name)
  }
})

// ---- 1.11 dischi ----
test('dischi: il peso montabile piu\' vicino quando quello esatto non si puo\' fare', () => {
  for (const c of load('plates').nearest) assert.deepEqual(nearestLoadable(c.total, c.bar, c.plates), c.expected, c.name)
})

// ---- 1.17 impostazioni dall'allenamento ----
test('suoni: i volumi di base danno i guadagni di prima', () => {
  for (const c of load('sound').gains) assert.equal(soundGain(c.kind as VolumeKind, c.volume as number), c.expected, c.name)
})
test('riscaldamento nelle statistiche: solo volume e serie dei grafici, mai il miglior valore', () => {
  const fx = load('warmup-stats')
  const lk = { musclesOf: (e: string) => fx.exercises[e].muscles, groupOf: (e: string) => fx.exercises[e].group, measureOf: () => undefined }
  const w = { id: fx.workout.id, date: Date.parse(fx.workout.at), seconds: fx.workout.seconds, sets: fx.workout.sets.map((s: object) => ({ isWarmup: false, ...s })) }
  for (const c of fx.cases) {
    const { id: _i, date: _d, day: _y, seconds: _s, ...got } = digestWorkout(w, lk, c.warmupInStats)
    assert.deepEqual(got, c.expected, c.name)
  }
})
