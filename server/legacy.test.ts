// The old Italian routes, exactly as the installed clients call them: iPhone 3.x (AltStore), the previous web version, the yG site.
// Keys here are written out on purpose: if an old client breaks, it breaks here first.
import { after, before, test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import type { AddressInfo } from 'node:net'
import { createApp } from './index.ts'

const TOKEN = 'x'.repeat(40)
let dir: string, base: string, portal: string, app: ReturnType<typeof createApp>
before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'peak-legacy-'))
  app = createApp({ dataDir: dir, env: { YG_PORTAL_TOKEN: TOKEN }, send: async () => 201 })
  await new Promise<void>((r) => app.server.listen(0, '127.0.0.1', r))
  await new Promise<void>((r) => app.portal!.listen(0, '127.0.0.1', r))
  base = `http://127.0.0.1:${(app.server.address() as AddressInfo).port}`
  portal = `http://127.0.0.1:${(app.portal!.address() as AddressInfo).port}`
})
after(() => { app.push.stop(); app.server.close(); app.portal!.close(); app.store.close(); rmSync(dir, { recursive: true, force: true }) })

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const person = (name: string) => {
  const user = app.store.upsertUser(name, `${name}@x.it`, name, name.toUpperCase())
  return { user, h: { authorization: `Bearer ${app.store.createDevice(user.id, 'iPhone')}` } }
}
const call = (path: string, h: Record<string, string>, body?: unknown, method = body === undefined ? 'GET' : 'POST') =>
  fetch(base + path, { method, headers: { ...h, ...(body === undefined ? {} : { 'content-type': 'application/json' }) }, body: body === undefined ? undefined : JSON.stringify(body) })
const json = async (...a: Parameters<typeof call>): Promise<any> => (await call(...a)).json()
const exercise = (name: string, extra: object = {}) => ({ name, muscleGroup: 'petto', notes: '', incrementStep: 5, sortIndex: 0, isArchived: false, createdAt: '2026-01-01T00:00:00Z', ...extra })

test('sync: an old client still sees what was rejected and dropped, with or without `formato`', async () => {
  const { user, h } = person('ann')
  const now = Date.now()
  const doc = (m: number, name: string) => ({ kind: 'exercise', uuid: U(1), data: exercise(name), m, deleted: false })
  await call('/api/sync', h, { docs: [doc(now, 'New')], format: 3 })
  for (const extra of [{}, { formato: 2 }]) {
    const out = await json('/api/sync', h, { docs: [doc(now - 1000, 'Old'), { ...doc(now, 'x'), kind: 'nope' }], ...extra })
    assert.deepEqual(Object.keys(out).sort(), ['rev', 'rifiutati', 'scartati'])
    assert.equal(out.rifiutati[0].data.name, 'New', 'user documents are never renamed')
    assert.deepEqual(out.scartati, [{ kind: 'nope', uuid: U(1), errore: 'kind' }])
  }
  const modern = await json('/api/sync', h, { docs: [doc(now - 1000, 'Old')], format: 3 })
  assert.deepEqual([modern.rejected.length, modern.dropped, 'rifiutati' in modern], [1, [], false])
  // `dopo` is the cursor and `formato` decides which kinds arrive
  const { rev } = await json('/api/sync?dopo=0', h)
  assert.equal((await json(`/api/sync?dopo=${rev}&formato=2`, h)).docs.length, 0)
  app.store.push(user.id, [{ kind: 'measurement', uuid: U(2), data: { date: '2026-01-01T00:00:00Z', waist: 80 }, m: now, deleted: false }], now, 3)
  assert.equal((await json(`/api/sync?dopo=${rev}`, h)).docs.length, 0)
  assert.equal((await json(`/api/sync?dopo=${rev}&formato=2`, h)).docs.length, 1)
})

test('account, devices, import and rest timer', async () => {
  const { h } = person('bob')
  const me = await json('/api/io', h)
  assert.deepEqual([me.sub, me.nome, me.username], ['bob', 'BOB', 'bob'])
  const { dispositivi } = await json('/api/dispositivi', h)
  assert.equal(dispositivi[0].name, 'iPhone')
  assert.equal((await call('/api/errore', h, { msg: 'x' })).status, 204)

  const file = { version: 1, exportedAt: '2026-01-01T00:00:00Z', exercises: [{ uuid: U(10), ...exercise('Panca'), records: [] }], workouts: [] }
  const done = await json('/api/importa?modo=sostituisci&primo=1', h, file)
  assert.deepEqual(done.conteggi, { esercizi: 1, allenamenti: 0, serie: 0, record: 0, pesate: 0, schede: 0, misure: 0 })
  assert.deepEqual([done.orfani, done.scartati], [0, 0])
  assert.equal((await call('/api/importa?modo=unisci&primo=1', h, file)).status, 409)
  assert.deepEqual(await json('/api/importa?modo=unisci', h, { ...file, version: 9 }), { error: 'versione', version: 9 })

  const endpoint = 'https://web.push.apple.com/legacy'
  await call('/api/push', h, { endpoint })
  assert.equal((await call('/api/recupero', h, { endpoint, fine: Date.now() + 60_000 })).status, 200)
  assert.equal((await call('/api/recupero', h, { endpoint }, 'DELETE')).status, 200)
  assert.equal((await call(`/api/dispositivi/${dispositivi[0].id}`, h, undefined, 'DELETE')).status, 200)

  const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xd9])
  const sha = (await import('node:crypto')).createHash('sha256').update(jpeg).digest('hex')
  const cam = person('cam')
  assert.equal((await fetch(`${base}/api/foto/${sha}`, { method: 'PUT', headers: cam.h, body: jpeg })).status, 200)
  assert.deepEqual(Buffer.from(await (await call(`/api/foto/${sha}`, cam.h)).arrayBuffer()), jpeg)
})

test('friends: lists, search, status values, invites, league, leaderboard and news', async () => {
  const dan = person('dan'), eve = person('eve'), fay = person('fay')
  const status = async () => (await json('/api/amici/cerca?q=eve', dan.h)).utenti[0].stato
  assert.equal(await status(), 'nessuno')
  assert.deepEqual(await json('/api/amici', dan.h, { id: eve.user.id }), { stato: 'inviata' })
  assert.equal(await status(), 'inviata')
  assert.equal((await json('/api/amici/cerca?q=dan', eve.h)).utenti[0].stato, 'ricevuta')
  assert.deepEqual((await json('/api/amici', dan.h)).inviate.map((p: any) => p.username), ['eve'])
  assert.deepEqual((await json('/api/amici', eve.h)).ricevute.map((p: any) => [p.username, p.name]), [['dan', 'DAN']])
  assert.equal((await call(`/api/amici/${dan.user.id}/accetta`, eve.h, {})).status, 200)
  assert.equal(await status(), 'amici')
  assert.deepEqual((await json('/api/amici', dan.h)).amici.map((p: any) => p.username), ['eve'])

  const { codice, scade } = await json('/api/inviti', fay.h, {})
  assert.ok(codice.length >= 20 && scade > Date.now())
  assert.equal((await json(`/api/inviti/${codice}`, dan.h, {})).amico.username, 'fay')

  const now = Date.now()
  const lift = (who: typeof dan, n: number, weight: number) => app.store.push(who.user.id, [
    { kind: 'exercise', uuid: U(n), data: exercise('Panca', { catalog: 'bench-press-barbell' }), m: now, deleted: false },
    { kind: 'record', uuid: U(n + 1), data: { exercise: U(n), date: new Date(now - 86_400_000).toISOString().slice(0, 19) + 'Z', weight, reps: 5, note: '' }, m: now, deleted: false },
  ])
  assert.deepEqual([lift(dan, 20, 60).dropped, lift(eve, 30, 80).dropped], [[], []])
  const { righe } = await json('/api/classifica/bench-press-barbell', dan.h)
  assert.deepEqual(righe.map((r: any) => [r.username, r.tu]), [['eve', false], ['dan', true]])
  assert.equal((await json('/api/lega', dan.h)).righe.find((r: any) => r.tu).username, 'dan')
  assert.deepEqual((await json('/api/novita', dan.h)).eventi.map((e: any) => [e.username, e.sorpasso]), [['eve', true]])
  assert.equal((await json(`/api/amici/${eve.user.id}`, dan.h)).maxes[0].name, 'Panca')
  assert.equal((await call(`/api/amici/${eve.user.id}`, dan.h, undefined, 'DELETE')).status, 200)
})

test('pages and links: the catalog, the invite link, and an invite held by the previous version', async () => {
  assert.equal((await fetch(`${base}/catalogo.json`)).status, 200)
  const code = 'c'.repeat(30)
  const session = app.store.createSession(person('gus').user.id, 1)
  const go = async (path: string, cookie: string) => { const r = await fetch(base + path, { redirect: 'manual', headers: { cookie } }); return [r.headers.get('location'), r.headers.get('set-cookie')] as const }
  assert.deepEqual(await go(`/invito/${code}`, `peak=${session}`), [`/#/invite/${code}`, null])
  assert.equal((await go(`/invito/${code}`, ''))[0], '/welcome.html')
  const [to, cleared] = await go('/', `peak=${session}; peak_invito=${code}`)
  assert.equal(to, `/#/invite/${code}`)
  assert.match(cleared!, /^peak_invito=;.*Max-Age=0/)
})

test('the yG site: /portale/* with the summary it reads today (yG/lib/peak.js)', async () => {
  const hal = person('hal')
  const at = (ms: number) => new Date(Date.now() - ms).toISOString().slice(0, 19) + 'Z'
  const put = app.store.push(hal.user.id, [
    { kind: 'exercise', uuid: U(40), data: exercise('Panca'), m: 1, deleted: false },
    { kind: 'workout', uuid: U(41), data: { date: at(7_200_000), endedAt: at(3_600_000), note: '', name: 'Push', focus: '' }, m: 1, deleted: false },
    { kind: 'set', uuid: U(42), data: { workout: U(41), exercise: U(40), weight: 50, reps: 10, rpe: null, isWarmup: false, order: 0, createdAt: at(7_000_000) }, m: 1, deleted: false },
  ])
  assert.deepEqual(put.dropped, [])
  const get = (path: string, init: RequestInit = {}) => fetch(portal + path, { ...init, headers: { authorization: `Bearer ${TOKEN}`, 'content-type': 'application/json' } })
  const s: any = await (await get('/portale/riepilogo?sub=hal')).json()
  assert.deepEqual(Object.keys(s).sort(), ['dispositivi', 'nome', 'trentaGiorni', 'ultimiRecord', 'ultimo', 'unita'])
  assert.deepEqual([s.unita, s.nome, s.dispositivi[0].name], ['kg', 'HAL', 'iPhone'])
  assert.deepEqual([s.ultimo.nome, s.ultimo.durataSec, s.ultimo.volumeKg, s.ultimo.record, typeof s.ultimo.data], ['Push', 3600, 500, 1, 'string'])
  assert.deepEqual(s.trentaGiorni, { sessioni: 1, volumeKg: 500, record: 1, settimane: 1 })
  assert.deepEqual([s.ultimiRecord[0].esercizio, s.ultimiRecord[0].pesoKg, s.ultimiRecord[0].rip, s.ultimiRecord[0].auto], ['Panca', 50, 10, true])
  // someone with no workouts yet, and someone Peak does not know
  person('ida')
  assert.equal(((await (await get('/portale/riepilogo?sub=ida')).json()) as any).ultimo, null)
  assert.equal((await get('/portale/riepilogo?sub=nobody')).status, 404)
  assert.equal((await get('/portale/backup?sub=hal')).status, 200)
  assert.equal((await get(`/portale/dispositivi/${s.dispositivi[0].id}?sub=hal`, { method: 'DELETE' })).status, 200)
  const left: any = await (await get('/portale/sincronizza', { method: 'POST', body: JSON.stringify({ emails: ['ida@x.it'] }) })).json()
  assert.ok(left.utenti >= 1)
})
