import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import { createServer, type Server } from 'node:http'
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import type { AddressInfo } from 'node:net'
import { createApp } from './index.ts'

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const NOW = () => Date.now()

let dir: string, base: string, idp: Server, idpUrl: string
let app: ReturnType<typeof createApp>
// ciò che il finto authentik risponde al prossimo scambio del code
const next: { nonce: string; challenge: string; groups: string[]; sub: string; email: string } = { nonce: '', challenge: '', groups: ['svc-peak'], sub: 'sub-1', email: 'a@b.it' }

const listen = (s: Server) => new Promise<string>((ok) => s.listen(0, '127.0.0.1', () => ok(`http://127.0.0.1:${(s.address() as AddressInfo).port}`)))

before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'peak-api-'))
  mkdirSync(join(dir, 'dist'))
  writeFileSync(join(dir, 'dist/index.html'), '<!doctype html><title>Peak</title>')
  writeFileSync(join(dir, 'dist/sw.js'), '// sw')
  writeFileSync(join(dir, 'dist/welcome.mp4'), '0123456789')
  writeFileSync(join(dir, 'dist/welcome.js'), '// js')
  writeFileSync(join(dir, 'dist/welcome.html'), '<link href="/welcome.css"><script src="/welcome.js"></script><video src="/welcome.mp4"></video><script src="/assets/index-abc.js"></script>')
  idp = createServer((req, res) => {
    const url = new URL(req.url!, idpUrl)
    if (url.pathname.endsWith('/.well-known/openid-configuration')) {
      res.setHeader('content-type', 'application/json')
      return void res.end(JSON.stringify({ issuer: `${idpUrl}/application/o/peak/`, authorization_endpoint: `${idpUrl}/authorize`, token_endpoint: `${idpUrl}/token` }))
    }
    if (url.pathname === '/token') {
      let body = ''
      req.on('data', (c) => (body += c))
      req.on('end', () => {
        const p = new URLSearchParams(body)
        const ok = createHash('sha256').update(p.get('code_verifier') ?? '').digest('base64url') === next.challenge
        res.setHeader('content-type', 'application/json')
        if (!ok || req.headers.authorization !== `Basic ${Buffer.from('cid:secret').toString('base64')}`) { res.statusCode = 400; return void res.end('{"error":"invalid_grant"}') }
        const claims = { iss: `${idpUrl}/application/o/peak/`, aud: 'cid', exp: Math.floor(Date.now() / 1000) + 600, nonce: next.nonce, sub: next.sub, name: 'Anna', preferred_username: 'anna', email: next.email, groups: next.groups }
        res.end(JSON.stringify({ id_token: `x.${Buffer.from(JSON.stringify(claims)).toString('base64url')}.y` }))
      })
      return
    }
    res.statusCode = 404; res.end()
  })
  idpUrl = await listen(idp)
  app = createApp({
    dataDir: join(dir, 'data'), staticDir: join(dir, 'dist'),
    env: { BASE_URL: 'http://peak.test', OIDC_ISSUER: `${idpUrl}/application/o/peak/`, OIDC_CLIENT_ID: 'cid', OIDC_CLIENT_SECRET: 'secret' },
  })
  base = await listen(app.server)
})
after(() => { app.server.close(); idp.close(); app.store.close(); rmSync(dir, { recursive: true }) })

/** Un utente con sessione web: restituisce gli header per chiamare l'API da «browser». */
const login = (sub: string) => {
  const u = app.store.upsertUser(sub, `${sub}@x.it`, sub, sub)
  app.store.setConsent(u.id, 'test')
  return { user: u, h: { cookie: `peak=${app.store.createSession(u.id, 1)}`, 'sec-fetch-site': 'same-origin' } as Record<string, string> }
}
const call = (path: string, init: { method?: string; h?: Record<string, string>; body?: unknown; raw?: BodyInit } = {}) =>
  fetch(base + path, {
    method: init.method ?? (init.body !== undefined || init.raw ? 'POST' : 'GET'), redirect: 'manual',
    headers: { ...(init.body !== undefined ? { 'content-type': 'application/json' } : {}), ...init.h },
    body: init.raw ?? (init.body !== undefined ? JSON.stringify(init.body) : undefined),
  })

const exDoc = (name: string, sortIndex = 0) => ({ name, muscleGroup: 'petto', notes: '', incrementStep: 5, sortIndex, isArchived: false, createdAt: '2026-01-01T00:00:00Z' })

test('senza credenziali 401; il cookie vale solo same-origin; il Bearer vale ovunque', async () => {
  assert.equal((await call('/api/me')).status, 401)
  const { user, h } = login('s1')
  assert.equal((await call('/api/me', { h })).status, 200)
  assert.equal((await call('/api/me', { h: { cookie: h.cookie } })).status, 401, 'un link di un altro sito non deve usare la sessione')
  assert.equal((await call('/api/me', { h: { cookie: h.cookie, 'sec-fetch-site': 'cross-site' } })).status, 401)
  assert.equal((await (await call('/api/me', { h })).json()).since, app.store.userById(user.id)!.created_at, 'lets a browser notice a deleted and recreated account')
  const token = app.store.createDevice(user.id, 'Peak · test')
  assert.equal((await call('/api/me', { h: { authorization: `Bearer ${token}` } })).status, 200)
  assert.equal((await call('/api/me', { h: { authorization: 'Bearer sbagliato' } })).status, 401)
  assert.equal((await call('/api/health')).status, 200)
})

test('sync: push, pull, tombstone, uuid in maiuscolo, ultimo scrittore vince', async () => {
  const { h } = login('s2')
  const t = NOW()
  const lower = U(1).replace(/0/g, 'a').toLowerCase()
  let r = await (await call('/api/sync', { h, body: { format: 1, docs: [
    { kind: 'exercise', uuid: lower, data: exDoc('Chest Press'), m: t, deleted: false },
    { kind: 'setting', uuid: 'unit', data: { value: 'lb' }, m: t, deleted: false },
  ] } })).json() as { rev: number; rejected: unknown[]; dropped: unknown[] }
  assert.equal(r.dropped.length, 0)
  const pulled = await (await call('/api/sync?after=0', { h })).json() as { rev: number; docs: { kind: string; uuid: string; m: number }[] }
  assert.equal(pulled.docs.length, 2)
  assert.equal(pulled.docs.find((d) => d.kind === 'exercise')!.uuid, lower.toUpperCase())
  const up = lower.toUpperCase()
  // un client in ritardo (m più vecchia) perde, e riceve la versione del server
  r = await (await call('/api/sync', { h, body: { format: 1, docs: [{ kind: 'exercise', uuid: up, data: exDoc('Vecchio'), m: t - 1000, deleted: false }] } })).json() as typeof r
  assert.equal(r.rejected.length, 1)
  assert.equal((r.rejected[0] as { data: { name: string } }).data.name, 'Chest Press')
  // a parità di m vince chi arriva dopo
  await call('/api/sync', { h, body: { format: 1, docs: [{ kind: 'exercise', uuid: up, data: exDoc('Pari'), m: t, deleted: false }] } })
  // cancellazione con m più nuova → tombstone, e il pull incrementale la porta
  const before = (await (await call('/api/sync?after=0', { h })).json() as { rev: number }).rev
  await call('/api/sync', { h, body: { format: 1, docs: [{ kind: 'exercise', uuid: up, data: null, m: t + 5, deleted: true }] } })
  const inc = await (await call(`/api/sync?after=${before}`, { h })).json() as { docs: { deleted: boolean; data: unknown }[] }
  assert.equal(inc.docs.length, 1)
  assert.equal(inc.docs[0].deleted, true)
  assert.equal(inc.docs[0].data, null)
})

test('sync: il campo formato del corpo decide se l\'assenza dei campi nuovi li cancella', async () => {
  const { h } = login('s-formato')
  const t = NOW()
  const set = { workout: U(1), exercise: U(2), weight: 10, reps: 8, order: 0, createdAt: '2026-01-01T10:00:00Z' }
  const push = (data: object, m: number, format?: unknown) =>
    call('/api/sync', { h, body: { docs: [{ kind: 'set', uuid: U(300), data, m, deleted: false }], ...(format === undefined ? {} : { format }) } })
  const stored = async () => ((await (await call('/api/sync?after=0', { h })).json()) as { docs: { data: { type?: string } }[] }).docs[0].data
  await push({ ...set, type: 'drop' }, t, 2)
  await push(set, t + 1)
  assert.equal((await stored()).type, 'drop', 'senza format: client vecchio, il tipo resta')
  await push(set, t + 2, '2')
  assert.equal((await stored()).type, 'drop', 'formato non intero: non conta')
  await push(set, t + 3, 2)
  assert.equal((await stored()).type, undefined, 'formato 2: l\'assenza cancella')
})

test('sync: documenti non validi scartati uno per uno, m dal futuro portata a adesso, limiti', async () => {
  const { h } = login('s3')
  const r = await (await call('/api/sync', { h, body: { format: 1, docs: [
    { kind: 'exercise', uuid: U(2), data: { ...exDoc(''), name: '' }, m: NOW(), deleted: false },
    { kind: 'exercise', uuid: 'non-uuid', data: exDoc('x'), m: NOW(), deleted: false },
    { kind: 'boh', uuid: U(3), data: {}, m: NOW(), deleted: false },
    { kind: 'exercise', uuid: U(4), data: exDoc('Futuro'), m: NOW() + 10 * 86_400_000, deleted: false },
    { kind: 'setting', uuid: 'watchEnabled', data: { value: true }, m: NOW(), deleted: false },
    { kind: 'setting', uuid: 'unit', data: { value: 'stone' }, m: NOW(), deleted: false },
    { kind: 'set', uuid: U(5), data: { workout: U(6), exercise: null, weight: 99999, reps: 5, createdAt: '2026-01-01T00:00:00Z' }, m: NOW(), deleted: false },
    { kind: 'exercise', uuid: U(7), data: { ...exDoc('Ok'), extra: 'ignorato' }, m: NOW(), deleted: false },
  ] } })).json() as { dropped: { error: string }[] }
  assert.deepEqual(r.dropped.map((s) => s.error), ['name', 'uuid', 'kind', 'uuid', 'value', 'weight'])
  const pulled = await (await call('/api/sync?after=0', { h })).json() as { docs: { data: Record<string, unknown>; m: number }[] }
  assert.equal(pulled.docs.length, 2, 'la m nel futuro non fa perdere il documento')
  assert.ok(pulled.docs[0].m <= NOW() + 1000, 'la m è portata a adesso')
  assert.ok(!('extra' in pulled.docs[1].data), 'solo i campi noti')
  // `deleted` non booleano e chiavi di Object.prototype come impostazioni
  const bad = await (await call('/api/sync', { h, body: { format: 1, docs: [
    { kind: 'exercise', uuid: U(8), data: exDoc('x'), m: NOW(), deleted: 'no' },
    { kind: 'setting', uuid: 'constructor', data: { value: 1 }, m: NOW(), deleted: false },
    { kind: 'exercise', uuid: U(9), data: exDoc('y'), m: NOW() },
  ] } })).json() as { dropped: { error: string }[] }
  assert.deepEqual(bad.dropped.map((s) => s.error), ['deleted', 'uuid', 'deleted'])
  // un corpo `null` è un 400, non un 500
  assert.equal((await call('/api/sync', { h, raw: 'null' })).status, 400)
  assert.equal((await call('/api/friends', { h, raw: 'null' })).status, 400)
  // cursore oltre la revisione del server (database ripristinato): si rilegge tutto
  const again = await (await call(`/api/sync?after=${app.store.rev + 1000}`, { h })).json() as { docs: unknown[] }
  assert.equal(again.docs.length, 2)
  assert.equal((await call('/api/sync', { h, body: { format: 1, docs: 'no' } })).status, 400)
  assert.equal((await call('/api/sync', { h, body: { format: 1, docs: Array(1001).fill({}) } })).status, 400)
  assert.equal((await call('/api/sync?after=-1', { h })).status, 400)
})

test('ogni utente vede solo i propri dati', async () => {
  const a = login('iso-a'), b = login('iso-b')
  await call('/api/sync', { h: a.h, body: { format: 1, docs: [{ kind: 'exercise', uuid: U(20), data: exDoc('Mio'), m: NOW(), deleted: false }] } })
  const seen = await (await call('/api/sync?after=0', { h: b.h })).json() as { docs: unknown[] }
  assert.equal(seen.docs.length, 0)
  // b scrive lo stesso uuid: è un documento suo, non tocca quello di a
  await call('/api/sync', { h: b.h, body: { format: 1, docs: [{ kind: 'exercise', uuid: U(20), data: exDoc('Suo'), m: NOW() - 99999, deleted: false }] } })
  const mine = await (await call('/api/sync?after=0', { h: a.h })).json() as { docs: { data: { name: string } }[] }
  assert.equal(mine.docs[0].data.name, 'Mio')
  assert.equal((await call('/api/photos/' + 'a'.repeat(64), { h: b.h })).status, 404)
})

test('un client vecchio che manda impostazioni tolte non ottiene scarti, e non si salvano', async () => {
  const { h } = login('legacy')
  const docs = ['formula', 'templateSets', 'lastExportDate'].map((k) => ({ kind: 'setting', uuid: k, data: { value: k === 'formula' ? 'brzycki' : true }, m: NOW(), deleted: false }))
  const out = await (await call('/api/sync', { h, body: { format: 1, docs } })).json() as { dropped: unknown[] }
  assert.deepEqual(out.dropped, [])
  const pulled = await (await call('/api/sync?after=0', { h })).json() as { docs: unknown[] }
  assert.equal(pulled.docs.length, 0)
})

test('importa: primo=1 su account non vuoto 409, file non valido 422, unisci e sostituisci', async () => {
  const { h } = login('imp')
  const file = {
    version: 1, exportedAt: '2026-10-07T16:54:28Z',
    exercises: [{ uuid: U(30), name: 'Lat Machine', muscleGroup: 'schiena', notes: '', incrementStep: 5, sortIndex: 0, isArchived: false, createdAt: '2026-09-01T08:00:00Z', records: [] }],
    workouts: [],
  }
  assert.equal((await call('/api/import', { h, body: file })).status, 400, 'senza modo')
  assert.equal((await call('/api/import?mode=merge', { h, body: { version: 9, exercises: [], workouts: [] } })).status, 422)
  const first = await call('/api/import?mode=merge&first=1', { h, body: file })
  assert.equal(first.status, 200)
  assert.equal((await call('/api/import?mode=merge&first=1', { h, body: file })).status, 409)
  const merged = await (await call('/api/import?mode=merge', { h, body: file })).json() as { counts: { exercises: number } }
  assert.equal(merged.counts.exercises, 0)
  await call('/api/import?mode=replace', { h, body: { ...file, exercises: [] } })
  const pulled = await (await call('/api/sync?after=0', { h })).json() as { docs: { deleted: boolean }[] }
  assert.deepEqual(pulled.docs.map((d) => d.deleted), [true])
  // dopo aver cancellato tutto l'account è di nuovo «vuoto» per la prima scelta
  assert.equal((await call('/api/import?mode=merge&first=1', { h, body: file })).status, 200)
})

test('foto: solo JPEG, lo sha256 deve coincidere, si legge con cache immutabile', async () => {
  const { h } = login('foto')
  const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xdb, 9, 9, 9, 9])
  const sha = createHash('sha256').update(jpeg).digest('hex')
  assert.equal((await call(`/api/photos/${sha}`, { h, method: 'PUT', raw: jpeg })).status, 200)
  assert.equal((await call(`/api/photos/${'0'.repeat(64)}`, { h, method: 'PUT', raw: jpeg })).status, 400)
  const png = Buffer.from([0x89, 0x50, 0x4e, 0x47, 1, 2, 3, 4])
  assert.equal((await call(`/api/photos/${createHash('sha256').update(png).digest('hex')}`, { h, method: 'PUT', raw: png })).status, 400)
  assert.equal((await call(`/api/photos/${sha}`, { h, method: 'PUT', raw: Buffer.alloc(1_100_000, 0xff) })).status, 413)
  const got = await call(`/api/photos/${sha}`, { h })
  assert.equal(got.headers.get('content-type'), 'image/jpeg')
  assert.match(got.headers.get('cache-control')!, /immutable/)
  assert.deepEqual(Buffer.from(await got.arrayBuffer()), jpeg)
})

test('backup: JSON scaricabile nel formato dell\'app', async () => {
  const { h } = login('bk')
  await call('/api/sync', { h, body: { format: 1, docs: [1, 2, 3].map((n) => ({ kind: 'exercise', uuid: U(60 + n), data: exDoc('Es ' + n), m: NOW(), deleted: false })) } })
  const r = await call('/api/backup', { h })
  assert.match(r.headers.get('content-disposition')!, /^attachment; filename="Peak-\d{4}-\d\d-\d\d\.json"$/)
  const file = await r.json() as { version: number; exercises: unknown[] }
  assert.equal(file.version, 1)
  assert.equal(file.exercises.length, 3)
})

test('devices: si elencano e si revocano solo i propri', async () => {
  const a = login('dv-a'), b = login('dv-b')
  const tokA = app.store.createDevice(a.user.id, 'Peak · iPhone di A')
  const list = await (await call('/api/devices', { h: a.h })).json() as { devices: { id: number; name: string }[] }
  assert.equal(list.devices.length, 1)
  const id = list.devices[0].id
  assert.equal((await call(`/api/devices/${id}`, { h: b.h, method: 'DELETE' })).status, 404)
  assert.equal((await call(`/api/devices/${id}`, { h: a.h, method: 'DELETE' })).status, 200)
  assert.equal((await call('/api/me', { h: { authorization: `Bearer ${tokA}` } })).status, 401, 'il token revocato non vale più')
})

test('revokeAccessExcept: toglie sessioni e dispositivi a chi non è nell\'elenco, mai i dati', async () => {
  const keep = login('rv-keep'), drop = login('rv-drop')
  app.store.createDevice(drop.user.id, 'Peak · x')
  await call('/api/sync', { h: drop.h, body: { format: 1, docs: [{ kind: 'exercise', uuid: U(40), data: exDoc('Resta'), m: NOW(), deleted: false }] } })
  app.store.revokeAccessExcept([`${keep.user.sub}@x.it`.toUpperCase()])
  assert.equal((await call('/api/me', { h: keep.h })).status, 200)
  assert.equal((await call('/api/me', { h: drop.h })).status, 401)
  assert.equal(app.store.live(drop.user.id).length, 1, 'i dati restano')
})

test('pagina e statici: senza sessione si va al benvenuto; gli asset sono pubblici', async () => {
  const r = await call('/')
  assert.equal(r.status, 302)
  assert.equal(r.headers.get('location'), '/welcome.html')
  const { h } = login('pg')
  const page = await call('/', { h: { cookie: h.cookie } })
  assert.equal(page.status, 200)
  assert.match(page.headers.get('content-security-policy')!, /default-src 'self'/)
  const sw = await call('/sw.js')
  assert.equal(sw.status, 200)
  assert.equal(sw.headers.get('cache-control'), 'no-store', 'il service worker non va mai in cache')
  const part = await call('/welcome.mp4', { h: { range: 'bytes=2-4' } })
  assert.equal(part.status, 206)
  assert.equal(part.headers.get('content-range'), 'bytes 2-4/10')
  assert.equal(await part.text(), '234')
  assert.equal((await call('/welcome.mp4', { h: { range: 'bytes=-3' } })).headers.get('content-range'), 'bytes 7-9/10')
  assert.equal((await call('/welcome.mp4', { h: { range: 'bytes=20-' } })).status, 416)
  // le pagine chiamano i file senza hash con ?v=<hash del contenuto> (Cloudflare li tiene in cache per ore)
  const welcome = await (await call('/welcome.html')).text()
  assert.match(welcome, /src="\/welcome\.js\?v=[0-9a-f]{10}"/)
  assert.match(welcome, /src="\/welcome\.mp4\?v=[0-9a-f]{10}"/)
  assert.match(welcome, /href="\/welcome\.css"/, 'un file che non c\'è resta com\'è')
  assert.match(welcome, /src="\/assets\/index-abc\.js"/, 'gli asset con hash non si toccano')
  assert.equal((await call('/welcome.js?v=abc')).status, 200)
  assert.equal((await call('/segreto.txt')).status, 404)
  assert.equal((await call('/..%2f..%2fpackage.json')).status, 404)
  assert.equal((await call('/api/inesistente', { h })).status, 404)
})

// ---- login con yG (OIDC) -------------------------------------------------------------------------

test('login web: PKCE, nonce, gruppo; poi il cookie apre la pagina', async () => {
  const start = await call('/auth/login')
  assert.equal(start.status, 302)
  const auth = new URL(start.headers.get('location')!)
  assert.equal(auth.searchParams.get('redirect_uri'), 'http://peak.test/auth/callback', 'solo da BASE_URL')
  assert.equal(auth.searchParams.get('code_challenge_method'), 'S256')
  next.nonce = auth.searchParams.get('nonce')!; next.challenge = auth.searchParams.get('code_challenge')!
  next.groups = ['svc-peak']; next.sub = 'oidc-1'
  const flow = start.headers.getSetCookie().find((c) => c.startsWith('peak_flow='))!.split(';')[0]
  // state sbagliato → si riparte dal login, senza sessione
  const wrong = await call('/auth/callback?code=c&state=sbagliato', { h: { cookie: flow } })
  assert.equal(wrong.headers.get('location'), '/auth/login?again=1')
  // cookies refused: the restarted sign-in comes back without its own, and the loop stops on a page that says so
  const noCookies = await call('/auth/callback?code=x&state=again.whatever')
  assert.equal(noCookies.status, 400)
  assert.match(await noCookies.text(), /cookie/i)
  const empty = await call('/auth/app/token', { method: 'POST', body: 'null' })
  assert.equal(empty.status, 400)
  // the first time: no session before the consent to the health data
  const ask = await call(`/auth/callback?code=c&state=${auth.searchParams.get('state')}`, { h: { cookie: flow } })
  assert.equal(ask.status, 200)
  assert.ok(!ask.headers.getSetCookie().some((c) => c.startsWith('peak=')))
  const asked = await ask.text()
  assert.match(asked, /type="checkbox" name="agree" value="yes" required/)
  assert.match(asked, /https:\/\/yrb4g\.com\/termini/)
  const who = /name="who" value="([^"]+)"/.exec(asked)![1]
  const consent = (fields: Record<string, string>, site = 'same-origin', cookie = '') => call('/auth/consent', { method: 'POST', h: { 'content-type': 'application/x-www-form-urlencoded', 'sec-fetch-site': site, cookie }, raw: new URLSearchParams(fields).toString() })
  assert.equal((await consent({ who })).status, 400, 'without the checkbox')
  assert.equal((await consent({ who, agree: 'yes' }, 'cross-site')).status, 400)
  assert.equal((await consent({ who: 'forged', agree: 'yes' })).headers.get('location'), '/auth/login')
  assert.equal(app.store.userBySub('oidc-1')!.consent_at, null)
  const done = await consent({ who, agree: 'yes' })
  assert.equal(done.status, 302)
  assert.equal(done.headers.get('location'), '/')
  const session = done.headers.getSetCookie().find((c) => c.startsWith('peak='))!
  assert.match(session, /HttpOnly; SameSite=Lax/)
  assert.equal((await call('/', { h: { cookie: session.split(';')[0] } })).status, 200)
  assert.equal(app.store.userBySub('oidc-1')!.email, 'a@b.it')

  // withdrawing it deletes the data and closes the session
  const cookie = session.split(';')[0]
  assert.equal((await call('/auth/consent')).headers.get('location'), '/auth/login?then=consent')
  assert.match(await (await call('/auth/consent', { h: { cookie } })).text(), /name="withdraw"/)
  assert.equal((await consent({ withdraw: 'yes' }, 'same-origin', cookie)).status, 400)
  assert.ok(app.store.userBySub('oidc-1'))
  assert.equal((await consent({ withdraw: 'yes', agree: 'yes' }, 'same-origin', cookie)).status, 200)
  assert.equal(app.store.userBySub('oidc-1'), undefined)
  assert.equal((await call('/', { h: { cookie } })).headers.get('location'), '/welcome.html')
})

test('login web: chi non è nel gruppo vede la pagina 403 di Peak, nessuna sessione', async () => {
  const start = await call('/auth/login')
  const auth = new URL(start.headers.get('location')!)
  next.nonce = auth.searchParams.get('nonce')!; next.challenge = auth.searchParams.get('code_challenge')!
  next.groups = ['altro']; next.sub = 'oidc-2'
  const flow = start.headers.getSetCookie().find((c) => c.startsWith('peak_flow='))!.split(';')[0]
  const r = await call(`/auth/callback?code=c&state=${auth.searchParams.get('state')}`, { h: { cookie: flow } })
  assert.equal(r.status, 403)
  assert.ok(!r.headers.getSetCookie().some((c) => c.startsWith('peak=') && !c.includes('Max-Age=0')))
  assert.equal(app.store.userBySub('oidc-2'), undefined)
})

test('login iPhone: conferma obbligatoria, codice monouso, verifier PKCE, poi Bearer', async () => {
  const verifier = 'v'.repeat(64)
  const challenge = createHash('sha256').update(verifier).digest('base64url')
  const start = await call(`/auth/login?app=${challenge}&name=iPhone%20di%20Anna`)
  const auth = new URL(start.headers.get('location')!)
  next.nonce = auth.searchParams.get('nonce')!; next.challenge = auth.searchParams.get('code_challenge')!
  next.groups = ['svc-peak']; next.sub = 'oidc-3'
  const flow = start.headers.getSetCookie().find((c) => c.startsWith('peak_flow='))!.split(';')[0]
  const cb = `/auth/callback?code=c&state=${auth.searchParams.get('state')}`
  const confirm = await call(cb, { h: { cookie: flow } })
  assert.equal(confirm.status, 200, 'mai in silenzio: prima la pagina di conferma')
  const html = await confirm.text()
  assert.match(html, /iPhone di Anna/)
  const code = /name="code" value="([^"]+)"/.exec(html)![1]
  // Safari che ricarica il callback riceve la stessa pagina (stesso code), non un errore
  const reload = await call(cb, { h: { cookie: flow } })
  assert.equal(reload.status, 200)
  assert.equal(/name="code" value="([^"]+)"/.exec(await reload.text())![1], code)
  // il form deve arrivare dal sito stesso; un tentativo da fuori brucia il codice
  const form = (c: string, site?: string) => call('/auth/app/confirm', { method: 'POST', h: { 'content-type': 'application/x-www-form-urlencoded', ...(site ? { 'sec-fetch-site': site } : {}) }, raw: `code=${c}` })
  assert.equal((await form(code, 'cross-site')).status, 400)
  assert.equal((await form(code, 'same-origin')).status, 400, 'il codice è monouso')
})

test('login iPhone: percorso completo', async () => {
  const verifier = 'w'.repeat(64)
  const challenge = createHash('sha256').update(verifier).digest('base64url')
  const start = await call(`/auth/login?app=${challenge}&name=iPhone`)
  const auth = new URL(start.headers.get('location')!)
  next.nonce = auth.searchParams.get('nonce')!; next.challenge = auth.searchParams.get('code_challenge')!
  next.groups = ['svc-peak']; next.sub = 'oidc-4'
  const flow = start.headers.getSetCookie().find((c) => c.startsWith('peak_flow='))!.split(';')[0]
  const html = await (await call(`/auth/callback?code=c&state=${auth.searchParams.get('state')}`, { h: { cookie: flow } })).text()
  const code = /name="code" value="([^"]+)"/.exec(html)![1]
  assert.match(html, /name="agree"/, 'the first time the same page asks for the consent')
  const conferma = await call('/auth/app/confirm', { method: 'POST', h: { 'content-type': 'application/x-www-form-urlencoded', 'sec-fetch-site': 'same-origin' }, raw: `code=${code}&agree=yes` })
  assert.equal(conferma.status, 302)
  const target = new URL(conferma.headers.get('location')!)
  assert.equal(target.protocol, 'peak:')
  const final = target.searchParams.get('code')!
  const tok = (c: string, v: string) => call('/auth/app/token', { body: { code: c, verifier: v } })
  assert.equal((await tok(final, 'x'.repeat(64))).status, 400, 'verifier sbagliato')
  assert.equal((await tok(final, verifier)).status, 400, 'il codice sbagliato è comunque bruciato')
  // nuovo giro, stavolta giusto
  const s2 = await call(`/auth/login?app=${challenge}&name=iPhone`)
  const a2 = new URL(s2.headers.get('location')!)
  next.nonce = a2.searchParams.get('nonce')!; next.challenge = a2.searchParams.get('code_challenge')!
  const f2 = s2.headers.getSetCookie().find((c) => c.startsWith('peak_flow='))!.split(';')[0]
  const h2 = await (await call(`/auth/callback?code=c&state=${a2.searchParams.get('state')}`, { h: { cookie: f2 } })).text()
  assert.doesNotMatch(h2, /name="agree"/, 'asked once only')
  const c2 = /name="code" value="([^"]+)"/.exec(h2)![1]
  const r2 = await call('/auth/app/confirm', { method: 'POST', h: { 'content-type': 'application/x-www-form-urlencoded', 'sec-fetch-site': 'same-origin' }, raw: `code=${c2}` })
  const ok = await tok(new URL(r2.headers.get('location')!).searchParams.get('code')!, verifier)
  assert.equal(ok.status, 200)
  assert.equal(ok.headers.get('cache-control'), 'no-store')
  const { token, sub } = await ok.json() as { token: string; sub: string }
  assert.equal(sub, 'oidc-4')
  assert.equal((await call('/api/me', { h: { authorization: `Bearer ${token}` } })).status, 200)
  const devices = app.store.listDevices(app.store.userBySub('oidc-4')!.id)
  assert.deepEqual(devices.map((d) => d.name), ['Peak · iPhone'], 'un nuovo login dallo stesso dispositivo sostituisce il token')
})

const exFull = (name: string, extra: Record<string, unknown> = {}) => ({ ...exDoc(name), ...extra })

test('catalogo: /catalog.json pubblico con ETag, 304 se non è cambiato', async () => {
  const r = await call('/catalog.json')
  assert.equal(r.status, 200)
  const list = await r.json() as { id: string }[]
  assert.ok(list.length >= 250 && list.some((e) => e.id === 'bench-press-barbell'))
  const etag = r.headers.get('etag')!
  assert.equal((await call('/catalog.json', { h: { 'if-none-match': etag } })).status, 304)
})

test('catalogo: id e nascosto validati; un client vecchio non li cancella; un esercizio nuovo senza id si collega per nome', async () => {
  const { h } = login('cat1')
  const id = U(70)
  let out = await (await call('/api/sync', { h, body: { format: 1, docs: [{ kind: 'exercise', uuid: id, data: exFull('Mio', { catalog: 'Non Valido' }), m: NOW(), deleted: false }] } })).json() as { dropped: { error: string }[] }
  assert.equal(out.dropped[0].error, 'catalog')
  out = await (await call('/api/sync', { h, body: { format: 1, docs: [{ kind: 'exercise', uuid: id, data: exFull('Mio', { catalog: 'pec-deck', hidden: true }), m: NOW(), deleted: false }] } })).json()
  assert.deepEqual(out.dropped, [])
  // l'app 2.1 modifica il nome e rimanda il documento senza i campi nuovi
  await call('/api/sync', { h, body: { format: 1, docs: [{ kind: 'exercise', uuid: id, data: exFull('Rinominato'), m: NOW() + 10, deleted: false }] } })
  // e crea un esercizio nuovo con un nome del catalogo, sempre senza id
  await call('/api/sync', { h, body: { format: 1, docs: [{ kind: 'exercise', uuid: U(71), data: exFull('Panca Piana Bilanciere'), m: NOW(), deleted: false }] } })
  const docs = (await (await call('/api/sync?after=0', { h })).json() as { docs: { uuid: string; data: { name: string; catalog: string; hidden: boolean } }[] }).docs
  const mine = docs.find((d) => d.uuid === id)!.data
  assert.deepEqual([mine.name, mine.catalog, mine.hidden], ['Rinominato', 'pec-deck', true])
  assert.equal(docs.find((d) => d.uuid === U(71))!.data.catalog, 'bench-press-barbell')
})

test('catalogo: all\'avvio gli esercizi senza id si collegano per nome, una volta sola; i personalizzati tengono l\'icona', async () => {
  const u = app.store.upsertUser('mig', 'mig@x.it', 'mig', 'mig')
  const rows: [string, string, string?][] = [[U(80), 'Lat Machine'], [U(81), 'Attrezzo Mio'], [U(82), 'Pressa di casa'], [U(83), 'Scelta a mano', 'kettlebell']]
  for (const [uuid, name, glyph] of rows) {
    app.store.db.prepare("INSERT INTO docs (user_id, kind, uuid, data, m, rev, deleted) VALUES (?, 'exercise', ?, ?, 1, 1, 0)").run(u.id, uuid, JSON.stringify({ ...exDoc(name), glyph }))
  }
  assert.equal(app.store.migrateCatalog(), 4)
  assert.equal(app.store.migrateCatalog(), 0)
  const live = app.store.live(u.id).map((d) => d.data as { catalog: string; glyph: string })
  assert.deepEqual(live.map((d) => d.catalog), ['lat-pulldown', '', '', ''])
  // quella del catalogo non si tocca; le altre come le deduceva il nome, o come scelte a mano
  assert.deepEqual(live.map((d) => d.glyph ?? ''), ['', 'seatedPush', 'legPress', 'kettlebell'])
})

test('icone: un database già collegato da una 3.0 di prima le fissa una volta (versione 2)', async () => {
  const u = app.store.upsertUser('mig2', 'mig2@x.it', 'mig2', 'mig2')
  const put = (uuid: string, name: string, catalog: string, glyph: string) =>
    app.store.db.prepare("INSERT INTO docs (user_id, kind, uuid, data, m, rev, deleted) VALUES (?, 'exercise', ?, ?, 1, 1, 0)").run(u.id, uuid, JSON.stringify({ ...exDoc(name), catalog, glyph }))
  put(U(90), 'Calf Machine', '', '')
  put(U(91), 'Lat Machine', 'lat-pulldown', '')
  put(U(92), 'Scelta a mano', '', 'kettlebell')
  app.store.db.exec('PRAGMA user_version = 1')
  assert.ok(app.store.migrateCatalog() >= 1)
  assert.equal(app.store.migrateCatalog(), 0)
  const glyphs = app.store.live(u.id).map((d) => (d.data as { glyph: string }).glyph)
  assert.deepEqual(glyphs, ['calfPlatform', '', 'kettlebell'])
})

test('senza OIDC /auth/dev vale solo dal loopback e senza proxy; /auth/login altrimenti dice «non configurato»', async () => {
  const dir2 = mkdtempSync(join(tmpdir(), 'peak-dev-'))
  const bare = createApp({ dataDir: dir2, staticDir: join(dir, 'dist'), env: {} })
  const b = await listen(bare.server)
  const get = (path: string, h: Record<string, string> = {}) => fetch(b + path, { redirect: 'manual', headers: h })
  try {
    const ok = await get('/auth/dev')
    assert.equal(ok.status, 302)
    assert.match(ok.headers.get('set-cookie') ?? '', /^peak=/)
    assert.equal((await get('/auth/login')).headers.get('location'), '/auth/dev')
    const proxied = await get('/auth/dev', { 'x-forwarded-for': '203.0.113.9' })
    assert.notEqual(proxied.status, 302)
    assert.ok(!proxied.headers.get('set-cookie'), 'dietro un proxy niente sessione')
    const login = await get('/auth/login', { 'x-forwarded-for': '203.0.113.9' })
    assert.equal(login.status, 503)
    assert.match(await login.text(), /not configured|non è configurato/)
  } finally { bare.server.close(); bare.store.close(); rmSync(dir2, { recursive: true }) }
  // con OIDC configurato /auth/dev non esiste
  assert.notEqual((await call('/auth/dev')).status, 302)
})

test('animazioni: solo con sessione, solo i file che ci sono sul server, mai fuori dalla mappa', async () => {
  const { h } = login('anim')
  assert.equal((await call('/api/animations')).status, 401)
  assert.equal((await call('/api/animations/ab-wheel.gif')).status, 401)
  // senza file sul server nessuna voce ha un'animazione
  assert.deepEqual(await (await call('/api/animations', { h })).json(), { ids: [] })
  assert.equal((await call('/api/animations/ab-wheel.gif', { h })).status, 404)
  mkdirSync(join(dir, 'data/animations'), { recursive: true })
  writeFileSync(join(dir, 'data/animations/0857-NAgVB3t.gif'), 'GIF89a')
  writeFileSync(join(dir, 'data/animations/0857-NAgVB3t.jpg'), 'JPG')
  assert.deepEqual(await (await call('/api/animations', { h })).json(), { ids: ['ab-wheel'] })
  const r = await call('/api/animations/ab-wheel.gif', { h })
  assert.equal(r.status, 200)
  assert.equal(r.headers.get('content-type'), 'image/gif')
  assert.equal(r.headers.get('cache-control'), 'private, max-age=604800')
  assert.equal(await r.text(), 'GIF89a')
  const still = await call('/api/animations/ab-wheel.jpg', { h })
  assert.equal(still.headers.get('content-type'), 'image/jpeg')
  assert.equal(await still.text(), 'JPG')
  assert.equal((await call('/api/animations/ab-wheel.gif', { h: { ...h, 'if-none-match': r.headers.get('etag')! } })).status, 304)
  // una voce non in mappa, o con un nome che prova a uscire dalla cartella, non trova niente
  assert.equal((await call('/api/animations/squat-bodyweight.gif', { h })).status, 404)
  assert.equal((await call('/api/animations/..%2Fpeak.db.gif', { h })).status, 404)
})

test('consent: an old web session asks to sign in again, an iPhone already linked keeps working for a while', async () => {
  const u = app.store.upsertUser('no-consent', 'no@x.it', 'no', 'no')
  assert.equal((await call('/api/me', { h: { cookie: `peak=${app.store.createSession(u.id, 1)}`, 'sec-fetch-site': 'same-origin' } })).status, 401)
  const h = { authorization: `Bearer ${app.store.createDevice(u.id, 'Peak · test')}` }
  const realNow = Date.now
  try {
    Date.now = () => Date.parse('2027-01-31T00:00:00Z')
    assert.equal((await call('/api/me', { h })).status, 200)
    Date.now = () => Date.parse('2027-02-02T00:00:00Z')
    assert.equal((await call('/api/me', { h })).status, 401)
  } finally { Date.now = realNow }
})
