// Lo smistatore con due finti server al posto di index.ts: instradamento per cookie e Bearer, fail open, role di /api/release.
import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { connect, type AddressInfo } from 'node:net'
import { createSwitchboard } from './switchboard.ts'
import { openStore } from './store.ts'

// il finto server: risponde con la sua versione e il suo role (che cambia col messaggio IPC come in index.ts)
const FAKE = `
const http = require('node:http')
let role = process.env.PEAK_ROLE
process.on('message', (m) => { if (m && m.role) role = m.role })
process.on('disconnect', () => process.exit(0))
http.createServer((req, res) => {
  const chunks = []
  req.on('data', (c) => chunks.push(c))
  req.on('end', () => {
    if (req.url === '/api/health') { res.setHeader('content-type', 'application/json'); return res.end('{"ok":true}') }
    if (req.url === '/boom') { res.statusCode = 500; return res.end('boom') }
    if (req.url === '/assets/only-blue.js') { res.statusCode = process.env.PEAK_SLOT === 'blue' ? 200 : 404; return res.end('js') }
    if (req.url === '/slow') return setTimeout(() => res.end('late'), 600)
    if (req.url === '/lungo') { res.write('uno\\n'); return setTimeout(() => res.end('due\\n'), 300) }
    res.setHeader('content-type', 'application/json')
    res.setHeader('set-cookie', ['a=1', 'b=2'])
    res.end(JSON.stringify({ slot: process.env.PEAK_SLOT, role, metodo: req.method, url: req.url, corpo: Buffer.concat(chunks).toString(), xff: req.headers['x-forwarded-for'] ?? null, xfp: req.headers['x-forwarded-proto'] ?? null }))
  })
}).listen(Number(process.env.PORT), '127.0.0.1')
http.createServer((req, res) => res.end(JSON.stringify({ portale: true, slot: process.env.PEAK_SLOT }))).listen(Number(process.env.PORTAL_PORT), '127.0.0.1')
`

let dir: string, base: string
let s: ReturnType<typeof createSwitchboard>
let store: ReturnType<typeof openStore>
const cookie: Record<string, string> = {}
const bearer: Record<string, string> = {}

const call = (path: string, init: { h?: Record<string, string>; method?: string; body?: unknown } = {}) =>
  fetch(base + path, { method: init.method, headers: init.h, body: init.body === undefined ? undefined : JSON.stringify(init.body) })
const asUser = (nome: string, extra: Record<string, string> = {}) => ({ cookie: `peak=${cookie[nome]}`, 'sec-fetch-site': 'same-origin', ...extra })
const wait = (ms: number) => new Promise((r) => setTimeout(r, ms))
const until = async (cond: () => boolean, ms = 10_000) => { const t = Date.now(); while (!cond()) { if (Date.now() - t > ms) throw new Error('timeout'); await wait(50) } }

before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'peak-smist-'))
  const dataDir = join(dir, 'data')
  store = openStore(dataDir)
  for (const nome of ['anna', 'bob', 'carl']) {
    const u = store.upsertUser(`sub-${nome}`, `${nome}@x.it`, nome, nome)
    cookie[nome] = store.createSession(u.id, 1)
    bearer[nome] = store.createDevice(u.id, `tel-${nome}`)
  }
  s = createSwitchboard({
    root: dir, dataDir, basePort: 30000 + Math.floor(Math.random() * 9000), env: { PEAK_ADMIN: 'Anna' },
    slotDir: (x) => join(dir, x), command: () => ({ cmd: process.execPath, args: ['-e', FAKE] }),
    prepareSlot: async (_x, d) => { mkdirSync(d, { recursive: true }) }, log: () => {},
  })
  await new Promise<void>((ok) => s.server.listen(0, '127.0.0.1', ok))
  base = `http://127.0.0.1:${(s.server.address() as AddressInfo).port}`
  await s.start()
  await until(() => s.children.blue.ready && s.children.green.ready)
})
after(async () => { s.server.close(); await s.stop(); store.close(); rmSync(dir, { recursive: true }) })

test('senza sessione: sull\'attiva, con l\'intestazione x-peak-slot e tutto ciò che passa intatto', async () => {
  const r = await call('/qualcosa?x=1', { method: 'POST', body: { a: 1 }, h: { 'x-forwarded-proto': 'https', 'x-forwarded-for': '9.9.9.9' } })
  assert.equal(r.headers.get('x-peak-slot'), 'blue')
  assert.deepEqual(r.headers.getSetCookie(), ['a=1', 'b=2'])
  const j = await r.json() as Record<string, string>
  assert.deepEqual([j.slot, j.role, j.metodo, j.url, j.corpo, j.xff, j.xfp], ['blue', 'active', 'POST', '/qualcosa?x=1', '{"a":1}', '9.9.9.9', 'https'])
})

test('chi è in elenco va sulla nuova, per cookie e per Bearer; gli altri restano sull\'attiva', async () => {
  s.release.users = ['bob']
  const j = async (h: Record<string, string>) => ((await call('/x', { h })).headers.get('x-peak-slot'))
  assert.equal(await j(asUser('bob')), 'green')
  assert.equal(await j({ authorization: `Bearer ${bearer.bob}` }), 'green')
  assert.equal(await j(asUser('carl')), 'blue')
  assert.equal(await j({ authorization: `Bearer ${bearer.carl}` }), 'blue')
  assert.equal(await j({ cookie: 'peak=inventato' }), 'blue', 'una sessione sconosciuta è come nessuna')
  assert.equal(await j({ authorization: 'Bearer inventato' }), 'blue')
  assert.equal(await j(asUser('bob', { cookie: `altro=1; peak=${cookie.bob}` })), 'green')
  // il giro del login sta tutto su una versione: /auth/* sempre all'attiva
  assert.equal((await call('/auth/app/confirm', { h: asUser('bob') })).headers.get('x-peak-slot'), 'blue')
  s.release.users = []
})

test('la percentuale sposta chi ha il secchio basso, e solo chi ha una sessione', async () => {
  s.release.percent = 100
  assert.equal((await call('/x', { h: asUser('carl') })).headers.get('x-peak-slot'), 'green')
  assert.equal((await call('/x')).headers.get('x-peak-slot'), 'blue')
  s.release.percent = 0
})

test('un asset che la versione dell\'utente non ha si prova sull\'altra (pagina caricata prima del cambio)', async () => {
  s.release.users = ['bob']
  const r = await call('/assets/only-blue.js', { h: asUser('bob') })
  assert.equal(r.status, 200)
  assert.equal(r.headers.get('x-peak-slot'), 'blue')
  assert.equal((await call('/nonasset', { h: asUser('bob') })).headers.get('x-peak-slot'), 'green')
  s.release.users = []
})

test('le risposte lunghe passano in streaming', async () => {
  const r = await call('/lungo')
  const reader = r.body!.getReader()
  const t = Date.now()
  const first = await reader.read()
  assert.equal(new TextDecoder().decode(first.value), 'uno\n')
  assert.ok(Date.now() - t < 250, 'il primo pezzo arriva prima della fine')
  await reader.read()
})

test('/api/release: solo per gli admin, e solo same-origin con il cookie', async () => {
  assert.equal((await call('/api/release')).status, 404, 'senza sessione')
  assert.equal((await call('/api/release', { h: asUser('bob') })).status, 404, 'non admin')
  assert.equal((await call('/api/release', { h: { authorization: `Bearer ${bearer.bob}` } })).status, 404, 'non admin, Bearer')
  assert.equal((await call('/api/release', { h: { cookie: `peak=${cookie.anna}` } })).status, 404, 'cookie senza same-origin')
  assert.equal((await call('/api/release', { h: asUser('anna', { 'sec-fetch-site': 'cross-site' }) })).status, 404)
  assert.equal((await call('/api/release', { method: 'POST', h: asUser('bob'), body: { percent: 100 } })).status, 404)
  assert.equal(s.release.percent, 0)
  const ok = await call('/api/release', { h: asUser('anna') })
  assert.equal(ok.status, 200)
  const j = await ok.json() as { active: string; new: string; slots: Record<string, { role: string; up: boolean; users: number }> }
  assert.deepEqual([j.active, j.new, j.slots.blue.role, j.slots.green.role, j.slots.blue.up, j.slots.green.up], ['blue', 'green', 'active', 'new', true, true])
  assert.equal(j.slots.blue.users + j.slots.green.users, 3)
  assert.equal((await call('/api/release', { h: { authorization: `Bearer ${bearer.anna}` } })).status, 200, 'Bearer dell\'admin')
})

test('/api/release/heard-from: i conteggi di «come ci hai conosciuto» solo per l\'admin, mai chi ha risposto', async () => {
  const id = (n: string) => (store.userBySub(`sub-${n}`) as { id: number }).id
  store.setSetting(id('anna'), 'heardFrom', 'friend')
  store.setSetting(id('bob'), 'heardFrom', 'friend')
  store.setSetting(id('carl'), 'heardFrom', '') // non risposto: non conta
  assert.equal((await call('/api/release/heard-from')).status, 404, 'senza sessione')
  assert.equal((await call('/api/release/heard-from', { h: asUser('bob') })).status, 404, 'non admin')
  assert.equal((await call('/api/release/heard-from', { h: { authorization: `Bearer ${bearer.bob}` } })).status, 404, 'non admin, Bearer')
  assert.equal((await call('/api/release/heard-from', { h: { cookie: `peak=${cookie.anna}` } })).status, 404, 'cookie senza same-origin')
  const ok = await call('/api/release/heard-from', { h: asUser('anna') })
  assert.equal(ok.status, 200)
  assert.deepEqual(await ok.json(), { answers: { friend: 2 }, users: 3 })
  // anche il corpo di /api/release non porta le risposte
  assert.ok(!JSON.stringify(await (await call('/api/release', { h: asUser('anna') })).json()).includes('friend'))
})

test('il portale per yG passa sempre dall\'attiva, anche se la nuova ha utenti', async () => {
  assert.ok(s.portal === null, 'senza YG_PORTAL_TOKEN il portale non esiste')
  const x = createSwitchboard({
    root: dir, dataDir: join(dir, 'data3'), basePort: 30000 + Math.floor(Math.random() * 9000), env: { YG_PORTAL_TOKEN: 'x'.repeat(40) },
    slotDir: (n) => join(dir, 'p-' + n), command: () => ({ cmd: process.execPath, args: ['-e', FAKE] }),
    prepareSlot: async (_n, d) => { mkdirSync(d, { recursive: true }) }, log: () => {},
  })
  try {
    await new Promise<void>((ok) => x.portal!.listen(0, '127.0.0.1', ok))
    await x.start()
    await until(() => x.children.blue.ready && x.children.green.ready)
    const url = `http://127.0.0.1:${(x.portal!.address() as AddressInfo).port}/portal/summary`
    assert.deepEqual(await (await fetch(url)).json(), { portale: true, slot: 'blue' })
    x.release.active = 'green'
    assert.deepEqual(await (await fetch(url)).json(), { portale: true, slot: 'green' })
  } finally { x.portal!.close(); await x.stop() }
})

test('onActiveReady: una volta sola, quando l\'attiva risponde (la riga «Server avviato» che Wings cerca)', async () => {
  const visti: Record<string, string>[] = []
  const x = createSwitchboard({
    root: dir, dataDir: join(dir, 'data4'), basePort: 30000 + Math.floor(Math.random() * 9000), env: {},
    slotDir: (n) => join(dir, 'q-' + n), command: () => ({ cmd: process.execPath, args: ['-e', FAKE] }),
    prepareSlot: async (_n, d) => { mkdirSync(d, { recursive: true }) }, log: () => {}, onActiveReady: (c) => { visti.push(c) },
  })
  try {
    assert.equal(visti.length, 0)
    await x.start()
    await until(() => x.children.blue.ready && x.children.green.ready)
    await wait(2500) // qualche giro di controllo in piu': l'annuncio resta uno
    assert.equal(visti.length, 1)
    assert.deepEqual(Object.keys(visti[0]).sort(), ['blue', 'green'])
  } finally { await x.stop() }
})

test('/api/release non esiste senza PEAK_ADMIN', async () => {
  const x = createSwitchboard({ root: dir, dataDir: join(dir, 'data'), env: {}, log: () => {} })
  await new Promise<void>((ok) => x.server.listen(0, '127.0.0.1', ok))
  const r = await fetch(`http://127.0.0.1:${(x.server.address() as AddressInfo).port}/api/release`, { headers: asUser('anna') })
  assert.equal(r.status, 404)
  x.server.close(); await x.stop()
})

test('elenco, percentuale, indietro: validati, salvati su disco, e mai in mezzo a un file rotto', async () => {
  const post = (path: string, body: unknown) => call(path, { method: 'POST', h: asUser('anna'), body })
  assert.equal((await post('/api/release', { percent: 150 })).status, 400)
  assert.equal((await post('/api/release', { percent: '5' })).status, 400)
  assert.equal((await post('/api/release', { users: 'bob' })).status, 400)
  assert.equal((await post('/api/release', { users: [' Bob '], percent: 25 })).status, 200)
  assert.deepEqual(JSON.parse(readFileSync(join(dir, 'data/release.json'), 'utf8')), { active: 'blue', users: ['bob'], percent: 25, commit: { blue: '', green: '' } })
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'green')
  assert.equal((await post('/api/release/rollback', {})).status, 200)
  assert.deepEqual([s.release.users, s.release.percent], [[], 0])
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'blue')
  assert.equal((await post('/api/release/update', { commit: 'non-un-commit; rm -rf' })).status, 400, 'il commit si controlla prima di arrivare a git')
})

test('errori contati per versione nell\'ultima ora (5xx e /api/client-error)', async () => {
  s.release.users = ['bob']
  await call('/boom', { h: asUser('bob') })
  await call('/boom', { h: asUser('bob') })
  await call('/api/client-error', { method: 'POST', h: asUser('bob'), body: { msg: 'x' } })
  await call('/boom')
  const j = await (await call('/api/release', { h: asUser('anna') })).json() as { slots: Record<string, { errors5xx: number; clientErrors: number }> }
  assert.deepEqual([j.slots.green.errors5xx, j.slots.green.clientErrors, j.slots.blue.errors5xx, j.slots.blue.clientErrors], [2, 1, 1, 0])
  s.release.users = []
})

test('fail open: se la versione di un utente cade, va sull\'altra; poi riparte da sola e lui torna', async () => {
  s.release.users = ['bob']
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'green')
  s.children.green.proc!.kill('SIGKILL')
  await until(() => !s.children.green.ready)
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'blue')
  assert.equal((await call('/x')).headers.get('x-peak-slot'), 'blue')
  await until(() => s.children.green.ready)
  assert.equal(s.children.green.restarts, 1)
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'green')
  s.release.users = []
})

test('a client that leaves halfway is not a fault of the version: it stays up and no error is counted', async () => {
  const errors = async () => ((await (await call('/api/release', { h: asUser('anna') })).json()) as { slots: Record<string, { errors5xx: number }> }).slots.blue!.errors5xx
  const before = await errors()
  for (const path of ['/slow', '/lungo']) {
    const gone = new AbortController()
    const asked = fetch(base + path, { signal: gone.signal }).then((r) => r.text())
    await wait(120)
    gone.abort()
    await assert.rejects(asked)
    await wait(50)
    assert.equal(s.children.blue.ready, true, path)
  }
  assert.equal(await errors(), before)
})

test('a slow client (headers now, body after 7 s) gets its answer, and the version stays up', async () => {
  await (await call('/api/x')).text() // leaves an idle connection that the version closes after about 5 s
  const answer = await new Promise<string>((ok, ko) => {
    const c = connect((s.server.address() as AddressInfo).port, '127.0.0.1')
    c.on('data', (d) => { ok(String(d)); c.destroy() }).on('error', ko)
    c.write('POST /api/x HTTP/1.1\r\nhost: x\r\ncontent-length: 2\r\n\r\n')
    setTimeout(() => c.write('{}'), 7000)
  })
  assert.match(answer, /^HTTP\/1\.1 200/)
  assert.equal(s.children.blue.ready, true)
})

test('promuovi: i ruoli si scambiano senza riavviare, elenco e percentuale tornano a zero; la nuova giù non si promuove', async () => {
  const post = (path: string) => call(path, { method: 'POST', h: asUser('anna'), body: {} })
  await call('/api/release', { method: 'POST', h: asUser('anna'), body: { users: ['bob'], percent: 10 } })
  const pidVerde = s.children.green.proc!.pid
  s.children.green.ready = false
  assert.equal((await post('/api/release/promote')).status, 409)
  s.children.green.ready = true
  assert.equal((await post('/api/release/promote')).status, 200)
  assert.deepEqual([s.release.active, s.release.users, s.release.percent], ['green', [], 0])
  assert.equal(s.children.green.proc!.pid, pidVerde, 'nessun riavvio')
  // il finto server ha ricevuto il messaggio: lo dice nella risposta
  const j = await (await call('/x', { h: asUser('carl') })).json() as { slot: string; role: string }
  assert.deepEqual([j.slot, j.role], ['green', 'active'])
  const k = await (await call('/api/release', { h: asUser('anna') })).json() as { active: string; slots: Record<string, { role: string }> }
  assert.deepEqual([k.active, k.slots.blue.role, k.slots.green.role], ['green', 'new', 'active'])
  assert.equal(JSON.parse(readFileSync(join(dir, 'data/release.json'), 'utf8')).active, 'green')
})

test('aggiorna: porta la versione NUOVA (mai l\'attiva) all\'ultimo commit di origin e la riavvia; i worktree nascono da soli', async () => {
  const { execFileSync } = await import('node:child_process')
  const g = (cwd: string, ...a: string[]) => execFileSync('git', a, { cwd, encoding: 'utf8', env: { ...process.env, GIT_AUTHOR_NAME: 't', GIT_AUTHOR_EMAIL: 't@t', GIT_COMMITTER_NAME: 't', GIT_COMMITTER_EMAIL: 't@t' } }).trim()
  const origin = join(dir, 'origin'), root = join(dir, 'root'), altro = join(dir, 'altro')
  const seme = join(dir, 'seme')
  mkdirSync(seme); g(seme, 'init', '-q', '-b', 'main'); g(seme, 'commit', '-q', '--allow-empty', '-m', 'primo')
  g(dir, 'clone', '-q', '--bare', seme, origin) // un remoto «nudo»: ci si può spingere
  g(dir, 'clone', '-q', origin, root)
  const dati2 = openStore(join(dir, 'data2'))
  const token = dati2.createDevice(dati2.upsertUser('sub-a', 'a@x.it', 'anna', 'anna').id, 'tel')
  dati2.close()
  const x = createSwitchboard({
    root, dataDir: join(dir, 'data2'), basePort: 30000 + Math.floor(Math.random() * 9000), env: { PEAK_ADMIN: 'anna' },
    command: () => ({ cmd: process.execPath, args: ['-e', FAKE] }), log: () => {},
  })
  await new Promise<void>((ok) => x.server.listen(0, '127.0.0.1', ok))
  const url = `http://127.0.0.1:${(x.server.address() as AddressInfo).port}`
  const post = (p: string, body: unknown = {}) => fetch(url + p, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify(body) })
  try {
  await x.start()
  await until(() => x.children.blue.ready && x.children.green.ready)
  assert.ok(existsSyncGit(join(root, '.slots/blue')) && existsSyncGit(join(root, '.slots/green')))
  const primo = g(root, 'rev-parse', '--short', 'HEAD')
  assert.equal(g(join(root, '.slots/green'), 'rev-parse', '--short', 'HEAD'), primo)

  // un commit nuovo su origin (da un altro clone)
  g(dir, 'clone', '-q', origin, altro); g(altro, 'commit', '-q', '--allow-empty', '-m', 'secondo'); g(altro, 'push', '-q', 'origin', 'main')
  const secondo = g(altro, 'rev-parse', '--short', 'HEAD')
  const c = await (await post('/api/release/check')).json() as { origin: { commit: string; subject: string } }
  assert.deepEqual([c.origin.commit, c.origin.subject], [secondo, 'secondo'])

  const pidBlu = x.children.blue.proc!.pid, pidVerde = x.children.green.proc!.pid
  assert.equal((await post('/api/release/update')).status, 200)
  assert.equal(g(join(root, '.slots/green'), 'rev-parse', '--short', 'HEAD'), secondo, 'la nuova ha il commit nuovo')
  assert.equal(g(join(root, '.slots/blue'), 'rev-parse', '--short', 'HEAD'), primo, 'l\'attiva non si tocca')
  assert.equal(x.children.blue.proc!.pid, pidBlu, 'l\'attiva non si riavvia')
  assert.notEqual(x.children.green.proc!.pid, pidVerde, 'la nuova si')
  await until(() => x.children.green.ready)
  assert.equal(x.children.green.info.subject, 'secondo')

  // dopo la promozione la nuova è l'altra: «aggiorna» tocca quella, e non la green che adesso è l'attiva
  assert.equal((await post('/api/release/promote')).status, 200)
  g(altro, 'commit', '-q', '--allow-empty', '-m', 'terzo'); g(altro, 'push', '-q', 'origin', 'main')
  const terzo = g(altro, 'rev-parse', '--short', 'HEAD')
  const pidVerde2 = x.children.green.proc!.pid
  assert.equal((await post('/api/release/update')).status, 200)
  assert.equal(g(join(root, '.slots/blue'), 'rev-parse', '--short', 'HEAD'), terzo)
  assert.equal(g(join(root, '.slots/green'), 'rev-parse', '--short', 'HEAD'), secondo)
  assert.equal(x.children.green.proc!.pid, pidVerde2)
  assert.equal((await post('/api/release/update', { commit: 'ffffffffffff' })).status, 502, 'un commit che non esiste non cambia niente')
  } finally { x.server.close(); await x.stop() }
})
const existsSyncGit = (d: string) => existsSync(join(d, '.git'))

// ---- the previous version (Italian names) next to this one ----

test('the previous version keeps working: its Versions page, its state file, its folders, its role names', async () => {
  const dataDir = join(dir, 'data5'), root = join(dir, 'old-root')
  const db = openStore(dataDir)
  const token = db.createDevice(db.upsertUser('sub-a', 'a@x.it', 'anna', 'anna').id, 'tel')
  db.close()
  writeFileSync(join(dataDir, 'rilascio.json'), JSON.stringify({ attivo: 'verde', utenti: ['bob'], percentuale: 25, commit: { blu: 'abc1234', verde: 'def5678' } }))
  mkdirSync(join(root, '.slots/blu'), { recursive: true })
  // a child that only knows PEAK_RUOLO and `{ ruolo }`
  const OLD_CHILD = FAKE.replace('process.env.PEAK_ROLE', 'process.env.PEAK_RUOLO').replaceAll('m.role', 'm.ruolo')
  const x = createSwitchboard({
    root, dataDir, basePort: 30000 + Math.floor(Math.random() * 9000), env: { PEAK_ADMIN: 'anna' },
    command: () => ({ cmd: process.execPath, args: ['-e', OLD_CHILD] }), prepareSlot: async (_s, d) => { mkdirSync(d, { recursive: true }) }, log: () => {},
  })
  try {
    assert.deepEqual(x.release, { active: 'green', users: ['bob'], percent: 25, commit: { blue: 'abc1234', green: 'def5678' } })
    assert.deepEqual([x.children.blue.dir, x.children.green.dir], [join(root, '.slots/blu'), join(root, '.slots/green')], 'an existing folder stays, a missing one gets the new name')
    await new Promise<void>((ok) => x.server.listen(0, '127.0.0.1', ok))
    await x.start()
    await until(() => x.children.blue.ready && x.children.green.ready)
    const url = `http://127.0.0.1:${(x.server.address() as AddressInfo).port}`
    const h = { authorization: `Bearer ${token}` }
    const post = async (path: string, body: unknown = {}): Promise<any> => (await fetch(url + path, { method: 'POST', headers: h, body: JSON.stringify(body) })).json()
    const role = async () => ((await (await fetch(url + '/x')).json()) as any).role
    assert.equal(await role(), 'attivo')

    const st: any = await (await fetch(url + '/api/rilascio', { headers: h })).json()
    assert.deepEqual(Object.keys(st).sort(), ['attivo', 'nuovo', 'occupato', 'origin', 'percentuale', 'slot', 'utenti'])
    assert.deepEqual([st.attivo, st.nuovo, st.utenti, st.percentuale], ['verde', 'blu', ['bob'], 25])
    assert.deepEqual(Object.keys(st.slot.verde).sort(), ['commit', 'errori5xx', 'erroriClient', 'nomi', 'riavvii', 'ruolo', 'secondi', 'soggetto', 'su', 'utenti'])
    assert.deepEqual([st.slot.verde.ruolo, st.slot.blu.ruolo], ['attivo', 'nuovo'])
    assert.deepEqual(await (await fetch(url + '/api/rilascio/conosciuti', { headers: h })).json(), { risposte: {}, utenti: 1 })
    assert.deepEqual([(await post('/api/rilascio', { utenti: ['carl'], percentuale: 5 })).utenti, x.release.percent], [['carl'], 5])
    assert.equal((await post('/api/rilascio/indietro')).percentuale, 0)
    assert.equal((await fetch(url + '/api/rilascio')).status, 404, 'still only for the admin')

    assert.equal((await post('/api/rilascio/promuovi')).attivo, 'blu')
    await wait(100)
    assert.equal(await role(), 'attivo', 'the old child learned its new role from `ruolo`')
    assert.equal(JSON.parse(readFileSync(join(dataDir, 'release.json'), 'utf8')).active, 'blue')
  } finally { x.server.close(); await x.stop() }
})
