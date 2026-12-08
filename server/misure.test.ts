// Misure e foto dei progressi (HEVY 5.1, 5.3): il tipo nuovo `measurement`, la compatibilità coi client rilasciati,
// la privacy delle foto e il backup.
import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import type { AddressInfo } from 'node:net'
import { createApp } from './index.ts'
import { exportBackup, parseBackup, planImport, serializeBackup } from './backup.ts'
import { activityOf, sharedView } from './social.ts'
import { summarize } from './summary.ts'
import { parseDoc, split, upgradeDoc, SETTING_DEFAULTS, type LiveDoc } from '../common/docs.ts'

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xdb, 7, 7, 7, 7])
const SHA = createHash('sha256').update(JPEG).digest('hex')
const DAY = 86_400_000

let dir: string, base: string
let app: ReturnType<typeof createApp>
before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'peak-misure-'))
  mkdirSync(join(dir, 'dist'))
  writeFileSync(join(dir, 'dist/index.html'), '<!doctype html><title>Peak</title>')
  app = createApp({ dataDir: join(dir, 'data'), staticDir: join(dir, 'dist'), env: { BASE_URL: 'http://x.test' } as never })
  await new Promise<void>((ok) => app.server.listen(0, '127.0.0.1', ok))
  base = `http://127.0.0.1:${(app.server.address() as AddressInfo).port}`
})
after(() => { app.server.close(); app.store.close(); rmSync(dir, { recursive: true, force: true }) })

const login = (name: string) => {
  const user = app.store.upsertUser(name, `${name}@x.it`, name, name.toUpperCase())
  return { user, h: { cookie: `peak=${app.store.createSession(user.id, 1)}`, 'sec-fetch-site': 'same-origin' } as Record<string, string> }
}
const call = (path: string, h: Record<string, string>, init: { method?: string; body?: unknown; raw?: BodyInit } = {}) =>
  fetch(base + path, {
    method: init.method ?? (init.body !== undefined || init.raw ? 'POST' : 'GET'), redirect: 'manual',
    headers: { ...(init.body !== undefined ? { 'content-type': 'application/json' } : {}), ...h },
    body: init.raw ?? (init.body !== undefined ? JSON.stringify(init.body) : undefined),
  })
type Wire = { kind: string; uuid: string; data: unknown; m: number; deleted: boolean }
const meas = (n: number, data: object | null, m: number, deleted = false): Wire => ({ kind: 'measurement', uuid: U(n), data: deleted ? null : data, m, deleted })

test('parseDoc misura: almeno un valore, una foto o una nota; intervalli; campi vuoti assenti', () => {
  const day = '2026-11-01T08:00:00Z'
  assert.deepEqual(parseDoc('measurement', U(1), { date: day, waist: 82.5, bicepsL: 35, bicepsR: 36, bodyFat: 18.2, leanMass: 61 }),
    { data: { date: day, bodyFat: 18.2, leanMass: 61, waist: 82.5, bicepsL: 35, bicepsR: 36 } })
  assert.deepEqual(parseDoc('measurement', U(1), { date: day, note: 'dopo il bulk' }), { data: { date: day, note: 'dopo il bulk' } })
  assert.deepEqual(parseDoc('measurement', U(1), { date: day, photo: SHA }), { data: { date: day, photo: SHA } })
  assert.deepEqual(parseDoc('measurement', U(1), { date: day, waist: null, note: '', photo: '' }), { error: 'empty' }, 'solo la data: da scartare')
  assert.deepEqual(parseDoc('measurement', U(1), { date: day }), { error: 'empty' })
  assert.deepEqual(parseDoc('measurement', U(1), { waist: 80 }), { error: 'date' })
  for (const [k, v] of [['bodyFat', 81], ['bodyFat', -1], ['leanMass', 0], ['waist', 4.9], ['waist', 301], ['thighL', 'x'], ['calfR', NaN], ['note', 'x'.repeat(501)], ['photo', 'abc'], ['photo', SHA.toUpperCase()]] as const) {
    assert.ok('error' in parseDoc('measurement', U(1), { date: day, waist: 80, [k]: v }), `${k}=${String(v)}`)
  }
  assert.deepEqual(parseDoc('measurement', U(1), { date: day, bodyFat: 0, hips: 5, neck: 300, extra: 1 }), { data: { date: day, bodyFat: 0, neck: 300, hips: 5 } }, 'campo sconosciuto: ignorato')
  assert.deepEqual(upgradeDoc('measurement', { date: day, waist: 80 }), { date: day, waist: 80 })
})

test('impostazioni nuove: photosOnAccount (falso) e lengthUnit (cm)', () => {
  assert.equal(SETTING_DEFAULTS.photosOnAccount, false)
  assert.equal(SETTING_DEFAULTS.lengthUnit, 'cm')
  assert.deepEqual(parseDoc('setting', 'photosOnAccount', { value: true }), { data: { value: true } })
  assert.deepEqual(parseDoc('setting', 'lengthUnit', { value: 'in' }), { data: { value: 'in' } })
  for (const bad of ['mm', 1, null]) assert.deepEqual(parseDoc('setting', 'lengthUnit', { value: bad }), { error: 'value' })
  assert.deepEqual(parseDoc('setting', 'photosOnAccount', { value: 'si' }), { error: 'value' })
})

test('split: un tipo sconosciuto non finisce più fra le impostazioni', () => {
  const out = split([{ kind: 'measurement', uuid: U(1), data: { date: 'x' } as never }, { kind: 'zzz' as never, uuid: U(2), data: {} as never }])
  assert.equal(out.measurements.length, 1)
  assert.equal(out.settings.length, 0)
})

test('sync: i client senza formato 2 non ricevono le misure, nemmeno nel rifiutato; quelli col formato sì', async () => {
  const { h } = login('m-sync')
  const t = Date.now()
  const day = '2026-11-01T08:00:00Z'
  const push = async (docs: Wire[], formato?: number) =>
    (await (await call('/api/sync', h, { body: { docs, ...(formato ? { formato } : {}) } })).json()) as { rifiutati: Wire[]; scartati: unknown[] }
  const bw = { kind: 'bodyweight', uuid: U(5), data: { date: day, weight: 80 }, m: t, deleted: false }
  const out = await push([meas(1, { date: day, waist: 80 }, t), meas(2, { date: day }, t), bw], 2)
  assert.equal(out.scartati.length, 1, 'la voce vuota è scartata')

  const pull = async (q: string) => ((await (await call(`/api/sync?dopo=${q}`, h)).json()) as { rev: number; docs: Wire[] })
  const old = await pull('0')
  assert.deepEqual(old.docs.map((d) => d.kind), ['bodyweight'], 'vecchio: solo il peso')
  const nuovo = await pull('0&formato=2')
  assert.deepEqual(nuovo.docs.map((d) => d.kind).sort(), ['bodyweight', 'measurement'])
  assert.equal((await pull('0&formato=1')).docs.length, 1, 'formato 1 vale come mancante')
  assert.equal((await pull('0&formato=x')).docs.length, 1)
  // il cursore del vecchio ha già saltato la misura: dopo l'aggiornamento una lettura da 0 con formato 2 la porta
  assert.equal((await pull(`${old.rev}&formato=2`)).docs.length, 0)
  assert.equal((await pull('0&formato=2')).docs.find((d) => d.kind === 'measurement')!.uuid, U(1))

  // una cancellazione è una misura come le altre
  await push([meas(1, null, t + 5, true)], 2)
  assert.deepEqual((await pull('0')).docs.map((d) => d.kind), ['bodyweight'])
  assert.equal((await pull('0&formato=2')).docs.find((d) => d.kind === 'measurement')!.deleted, true)

  // il rifiutato (m più vecchia) torna solo a chi conosce il tipo
  await push([meas(3, { date: day, hips: 90 }, t + 100)], 2)
  const stale = (formato?: number) => push([meas(3, { date: day, hips: 91 }, t + 50)], formato)
  assert.equal((await stale()).rifiutati.length, 0, 'vecchio: nulla')
  assert.equal((await stale(2)).rifiutati.length, 1)
  // un documento di un altro tipo lo riceve anche il vecchio
  await push([{ ...bw, data: { ...bw.data, weight: 81 }, m: t + 100 }], 2)
  const lost = await push([{ ...bw, data: { ...bw.data, weight: 82 }, m: t + 50 }])
  assert.equal(lost.rifiutati.length, 1)
})

test('sync: una misura riscritta perde i campi che non manda (nessun KEEP_IF_ABSENT)', async () => {
  const { h } = login('m-live')
  const t = Date.now()
  const day = '2026-11-01T08:00:00Z'
  const send = async (d: Wire) => (await call('/api/sync', h, { body: { docs: [d], formato: 2 } })).json()
  await send(meas(1, { date: day, waist: 80, note: 'a' }, t))
  await send(meas(1, { date: day, waist: 81 }, t + 1))
  const got = ((await (await call('/api/sync?dopo=0&formato=2', h)).json()) as { docs: Wire[] }).docs[0]
  assert.deepEqual(got.data, { date: day, waist: 81 })
})

test('foto dei progressi: un amico riceve 404 anche conoscendo lo sha; il profilo non contiene misure', async () => {
  const me = login('m-priv'), amico = login('m-amico'), estraneo = login('m-estraneo')
  app.store.requestFriend(me.user.id, amico.user.id)
  app.store.acceptFriend(amico.user.id, me.user.id)
  assert.equal((await call(`/api/foto/${SHA}`, me.h, { method: 'PUT', raw: JPEG })).status, 200)
  const day = '2026-11-01T08:00:00Z'
  const out = await (await call('/api/sync', me.h, { body: { docs: [meas(1, { date: day, waist: 80, photo: SHA }, Date.now())], formato: 2 } })).json() as { scartati: unknown[] }
  assert.deepEqual(out.scartati, [])
  assert.equal((await call(`/api/foto/${SHA}`, me.h)).status, 200)
  assert.equal((await call(`/api/foto/${SHA}`, amico.h)).status, 404, 'amico')
  assert.equal((await call(`/api/foto/${SHA}`, estraneo.h)).status, 404, 'estraneo')
  assert.equal((await call(`/api/foto/${SHA}`, {})).status, 401)
  const prof = await call(`/api/amici/${me.user.id}`, amico.h)
  assert.equal(prof.status, 200)
  const text = await prof.text()
  assert.ok(!text.includes(SHA) && !text.includes('waist') && !text.includes('measurement'), text)
  assert.deepEqual(Object.keys(sharedView(app.store.live(me.user.id))).sort(), ['maxes', 'templates'])
  // la pull dell'amico è la sua, non la mia
  assert.equal(((await (await call('/api/sync?dopo=0&formato=2', amico.h)).json()) as { docs: unknown[] }).docs.length, 0)
})

test('sweepPhotos: la foto di una misura viva resta, quella di una misura cancellata va via dopo 24 ore', () => {
  const { user } = login('m-sweep')
  const t = Date.now()
  const other = Buffer.from([0xff, 0xd8, 9, 9, 9, 9]), shaOther = createHash('sha256').update(other).digest('hex')
  app.store.savePhoto(user.id, SHA, JPEG, t - 3 * DAY)
  app.store.savePhoto(user.id, shaOther, other, t - 3 * DAY)
  app.store.push(user.id, [meas(1, { date: '2026-11-01T08:00:00Z', photo: SHA }, t) as never, meas(2, { date: '2026-11-02T08:00:00Z', photo: shaOther }, t) as never], t, 2)
  app.store.sweepPhotos(t)
  assert.ok(app.store.getPhoto(user.id, SHA) && app.store.getPhoto(user.id, shaOther))
  app.store.push(user.id, [meas(2, null, t + 1, true) as never], t + 1, 2)
  app.store.sweepPhotos(t + 2)
  assert.ok(app.store.getPhoto(user.id, SHA), 'viva: protetta')
  assert.equal(app.store.getPhoto(user.id, shaOther), null, 'cancellata: spazzata')
})

test('foto: oltre il limite per utente il server risponde 409 «troppe foto»', async () => {
  const { user, h } = login('m-limite')
  for (let i = 0; i < 500; i++) app.store.savePhoto(user.id, createHash('sha256').update(`f${i}`).digest('hex'), Buffer.from([0xff, 0xd8, 1, 2]))
  assert.equal(app.store.photoCount(user.id), 500)
  const res = await call(`/api/foto/${SHA}`, h, { method: 'PUT', raw: JPEG })
  assert.equal(res.status, 409)
  assert.match(await res.text(), /troppe foto/)
})

test('backup: le misure fanno il giro esporta → importa, con la foto; un file vecchio senza misure si importa com\'è', () => {
  const day = '2026-11-01T08:00:00Z'
  const docs = [
    { kind: 'measurement' as const, uuid: U(1), data: { date: day, bodyFat: 18, leanMass: 62.5, neck: 38, shoulders: 120, chest: 100, waist: 82, abdomen: 85, hips: 96, bicepsL: 35, bicepsR: 36, forearmL: 28, forearmR: 29, thighL: 58, thighR: 59, calfL: 38, calfR: 38.5, note: 'ok', photo: SHA } },
    { kind: 'measurement' as const, uuid: U(2), data: { date: '2026-11-08T08:00:00Z', waist: 81 } },
  ]
  const file = exportBackup(docs, (sha) => (sha === SHA ? JPEG : null), Date.parse(day))
  assert.equal(file.measurements!.length, 2)
  assert.equal(file.measurements![0].photo, JPEG.toString('base64'))
  assert.equal(file.measurements![0].uuid, U(1))
  assert.ok(!('photo' in file.measurements![1]))
  const parsed = parseBackup(JSON.parse(serializeBackup(file)))
  assert.ok('file' in parsed)
  const plan = planImport(parsed.file, [], 'sostituisci')
  assert.equal(plan.conteggi.misure, 2)
  assert.equal(plan.scartati, 0)
  assert.deepEqual(plan.put.map((p) => [p.kind, p.uuid, p.data]), docs.map((d) => [d.kind, d.uuid, d.data]))
  assert.deepEqual([...plan.photos.keys()], [SHA])
  // unisci: la misura già presente non si duplica; sostituisci: quella che non è nel file sparisce
  assert.equal(planImport(parsed.file, docs, 'unisci').conteggi.misure, 0)
  const only = { ...parsed.file, measurements: [parsed.file.measurements![1]] }
  assert.deepEqual(planImport(only, docs, 'sostituisci').del, [{ kind: 'measurement', uuid: U(1) }])
  // la foto di una misura non c'è più sul server: l'esportazione la omette, il resto resta
  assert.ok(!('photo' in exportBackup(docs, () => null).measurements![0]))
  // un backup senza misure (app e server di prima) si importa come sempre
  const old = { version: 1, exportedAt: day, exercises: [], workouts: [] }
  const r = parseBackup(old)
  assert.ok('file' in r && r.file.measurements === undefined)
  assert.equal(planImport((r as { file: never }).file, [], 'sostituisci').conteggi.misure, 0)
  assert.deepEqual(parseBackup({ ...old, measurements: 'no' }), { error: 'invalido' })
  // valori fuori scala: portati nei limiti, non scartati
  const wild = parseBackup({ ...old, measurements: [{ uuid: U(9), date: day, waist: 9999, bodyFat: 120 }] })
  const plan2 = planImport((wild as { file: never }).file, [], 'sostituisci')
  assert.deepEqual(plan2.put[0].data, { date: day, bodyFat: 80, waist: 300 })
})

test('importa: la voce senza valori, foto né nota non entra', () => {
  const day = '2026-11-01T08:00:00Z'
  const r = parseBackup({ version: 1, exportedAt: day, exercises: [], workouts: [], measurements: [{ uuid: U(1), date: day }] })
  const plan = planImport((r as { file: never }).file, [], 'unisci')
  assert.equal(plan.scartati, 1)
  assert.equal(plan.put.length, 0)
})

test('volume (5.4): senza tipo di misura i numeri sono quelli di sempre, con reps/weighted/assisted entra il peso corporeo del giorno', () => {
  const day = Date.parse('2026-11-10T09:00:00Z')
  const now = day + DAY
  const iso = (ms: number) => new Date(ms).toISOString().replace('.000Z', 'Z')
  const ex = (n: number, extra: object = {}) => ({ kind: 'exercise' as const, uuid: U(n), data: { name: `E${n}`, muscleGroup: 'schiena', notes: '', incrementStep: 5, sortIndex: n, isArchived: false, createdAt: '2026-01-01T00:00:00Z', glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 0, catalog: '', muscles: [], view: '', hidden: false, custom: false, barWeight: 0, weightDisplay: 'absolute', plateLoaded: false, perSide: false, ...extra } as never })
  const set = (n: number, exercise: number, weight: number, reps: number) => ({ kind: 'set' as const, uuid: U(n), data: { workout: U(50), exercise: U(exercise), weight, reps, rpe: null, isWarmup: false, order: n, createdAt: iso(day), noRecord: false, singleArm: false } })
  const docs = (measure?: string, bw = true): LiveDoc[] => [
    ex(1, measure ? { measure } : {}),
    { kind: 'workout' as const, uuid: U(50), data: { date: iso(day), endedAt: iso(day + 3600_000), note: '', name: 'A', focus: '', template: '', plan: [] } },
    set(60, 1, 10, 5), set(61, 1, 10, 5),
    ...(bw ? [{ kind: 'bodyweight' as const, uuid: U(70), data: { date: iso(day - 2 * DAY), weight: 80, fromHealth: false } }] : []),
  ]
  const vol = (measure?: string, bw = true) => [summarize(docs(measure, bw), now).ultimo!.volumeKg, activityOf(docs(measure, bw), now).volume30]
  assert.deepEqual(vol(undefined), [100, 100], 'senza misura: peso x rip, anche con le pesate')
  assert.deepEqual(vol('weighted'), [900, 900])
  assert.deepEqual(vol('assisted'), [700, 700])
  assert.deepEqual(vol('reps'), [800, 800], 'reps: corpo x rip (zavorra ignorata)')
  assert.deepEqual(vol('weighted', false), [100, 100], 'nessuna pesata: come prima')
  assert.deepEqual(vol('duration'), [100, 100], 'i tipi a durata non usano il corpo')
})
