// Lo smistatore con due finti server al posto di index.ts: instradamento per cookie e Bearer, fail open, ruolo di /api/rilascio.
import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import type { AddressInfo } from 'node:net'
import { creaSmistatore } from './switchboard.ts'
import { openStore } from './store.ts'

// il finto server: risponde con la sua versione e il suo ruolo (che cambia col messaggio IPC come in index.ts)
const FINTO = `
const http = require('node:http')
let ruolo = process.env.PEAK_RUOLO
process.on('message', (m) => { if (m && m.ruolo) ruolo = m.ruolo })
process.on('disconnect', () => process.exit(0))
http.createServer((req, res) => {
  const chunks = []
  req.on('data', (c) => chunks.push(c))
  req.on('end', () => {
    if (req.url === '/api/health') { res.setHeader('content-type', 'application/json'); return res.end('{"ok":true}') }
    if (req.url === '/boom') { res.statusCode = 500; return res.end('boom') }
    if (req.url === '/assets/solo-blu.js') { res.statusCode = process.env.PEAK_SLOT === 'blu' ? 200 : 404; return res.end('js') }
    if (req.url === '/lungo') { res.write('uno\\n'); return setTimeout(() => res.end('due\\n'), 300) }
    res.setHeader('content-type', 'application/json')
    res.setHeader('set-cookie', ['a=1', 'b=2'])
    res.end(JSON.stringify({ slot: process.env.PEAK_SLOT, ruolo, metodo: req.method, url: req.url, corpo: Buffer.concat(chunks).toString(), xff: req.headers['x-forwarded-for'] ?? null, xfp: req.headers['x-forwarded-proto'] ?? null }))
  })
}).listen(Number(process.env.PORT), '127.0.0.1')
http.createServer((req, res) => res.end(JSON.stringify({ portale: true, slot: process.env.PEAK_SLOT }))).listen(Number(process.env.PORTAL_PORT), '127.0.0.1')
`

let dir: string, base: string
let s: ReturnType<typeof creaSmistatore>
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
  s = creaSmistatore({
    root: dir, dataDir, portaBase: 30000 + Math.floor(Math.random() * 9000), env: { PEAK_ADMIN: 'Anna' },
    slotDir: (x) => join(dir, x), comando: () => ({ cmd: process.execPath, args: ['-e', FINTO] }),
    preparaSlot: async (_x, d) => { mkdirSync(d, { recursive: true }) }, log: () => {},
  })
  await new Promise<void>((ok) => s.server.listen(0, '127.0.0.1', ok))
  base = `http://127.0.0.1:${(s.server.address() as AddressInfo).port}`
  await s.avvia()
  await until(() => s.figli.blu.pronto && s.figli.verde.pronto)
})
after(async () => { s.server.close(); await s.ferma(); store.close(); rmSync(dir, { recursive: true }) })

test('senza sessione: sull\'attiva, con l\'intestazione x-peak-slot e tutto ciò che passa intatto', async () => {
  const r = await call('/qualcosa?x=1', { method: 'POST', body: { a: 1 }, h: { 'x-forwarded-proto': 'https', 'x-forwarded-for': '9.9.9.9' } })
  assert.equal(r.headers.get('x-peak-slot'), 'blu')
  assert.deepEqual(r.headers.getSetCookie(), ['a=1', 'b=2'])
  const j = await r.json() as Record<string, string>
  assert.deepEqual([j.slot, j.ruolo, j.metodo, j.url, j.corpo, j.xff, j.xfp], ['blu', 'attivo', 'POST', '/qualcosa?x=1', '{"a":1}', '9.9.9.9', 'https'])
})

test('chi è in elenco va sulla nuova, per cookie e per Bearer; gli altri restano sull\'attiva', async () => {
  s.rilascio.utenti = ['bob']
  const j = async (h: Record<string, string>) => ((await call('/x', { h })).headers.get('x-peak-slot'))
  assert.equal(await j(asUser('bob')), 'verde')
  assert.equal(await j({ authorization: `Bearer ${bearer.bob}` }), 'verde')
  assert.equal(await j(asUser('carl')), 'blu')
  assert.equal(await j({ authorization: `Bearer ${bearer.carl}` }), 'blu')
  assert.equal(await j({ cookie: 'peak=inventato' }), 'blu', 'una sessione sconosciuta è come nessuna')
  assert.equal(await j({ authorization: 'Bearer inventato' }), 'blu')
  assert.equal(await j(asUser('bob', { cookie: `altro=1; peak=${cookie.bob}` })), 'verde')
  // il giro del login sta tutto su una versione: /auth/* sempre all'attiva
  assert.equal((await call('/auth/app/conferma', { h: asUser('bob') })).headers.get('x-peak-slot'), 'blu')
  s.rilascio.utenti = []
})

test('la percentuale sposta chi ha il secchio basso, e solo chi ha una sessione', async () => {
  s.rilascio.percentuale = 100
  assert.equal((await call('/x', { h: asUser('carl') })).headers.get('x-peak-slot'), 'verde')
  assert.equal((await call('/x')).headers.get('x-peak-slot'), 'blu')
  s.rilascio.percentuale = 0
})

test('un asset che la versione dell\'utente non ha si prova sull\'altra (pagina caricata prima del cambio)', async () => {
  s.rilascio.utenti = ['bob']
  const r = await call('/assets/solo-blu.js', { h: asUser('bob') })
  assert.equal(r.status, 200)
  assert.equal(r.headers.get('x-peak-slot'), 'blu')
  assert.equal((await call('/nonasset', { h: asUser('bob') })).headers.get('x-peak-slot'), 'verde')
  s.rilascio.utenti = []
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

test('/api/rilascio: solo per gli admin, e solo same-origin con il cookie', async () => {
  assert.equal((await call('/api/rilascio')).status, 404, 'senza sessione')
  assert.equal((await call('/api/rilascio', { h: asUser('bob') })).status, 404, 'non admin')
  assert.equal((await call('/api/rilascio', { h: { authorization: `Bearer ${bearer.bob}` } })).status, 404, 'non admin, Bearer')
  assert.equal((await call('/api/rilascio', { h: { cookie: `peak=${cookie.anna}` } })).status, 404, 'cookie senza same-origin')
  assert.equal((await call('/api/rilascio', { h: asUser('anna', { 'sec-fetch-site': 'cross-site' }) })).status, 404)
  assert.equal((await call('/api/rilascio', { method: 'POST', h: asUser('bob'), body: { percentuale: 100 } })).status, 404)
  assert.equal(s.rilascio.percentuale, 0)
  const ok = await call('/api/rilascio', { h: asUser('anna') })
  assert.equal(ok.status, 200)
  const j = await ok.json() as { attivo: string; nuovo: string; slot: Record<string, { ruolo: string; su: boolean; utenti: number }> }
  assert.deepEqual([j.attivo, j.nuovo, j.slot.blu.ruolo, j.slot.verde.ruolo, j.slot.blu.su, j.slot.verde.su], ['blu', 'verde', 'attivo', 'nuovo', true, true])
  assert.equal(j.slot.blu.utenti + j.slot.verde.utenti, 3)
  assert.equal((await call('/api/rilascio', { h: { authorization: `Bearer ${bearer.anna}` } })).status, 200, 'Bearer dell\'admin')
})

test('/api/rilascio/conosciuti: i conteggi di «come ci hai conosciuto» solo per l\'admin, mai chi ha risposto', async () => {
  const id = (n: string) => (store.userBySub(`sub-${n}`) as { id: number }).id
  store.setSetting(id('anna'), 'heardFrom', 'friend')
  store.setSetting(id('bob'), 'heardFrom', 'friend')
  store.setSetting(id('carl'), 'heardFrom', '') // non risposto: non conta
  assert.equal((await call('/api/rilascio/conosciuti')).status, 404, 'senza sessione')
  assert.equal((await call('/api/rilascio/conosciuti', { h: asUser('bob') })).status, 404, 'non admin')
  assert.equal((await call('/api/rilascio/conosciuti', { h: { authorization: `Bearer ${bearer.bob}` } })).status, 404, 'non admin, Bearer')
  assert.equal((await call('/api/rilascio/conosciuti', { h: { cookie: `peak=${cookie.anna}` } })).status, 404, 'cookie senza same-origin')
  const ok = await call('/api/rilascio/conosciuti', { h: asUser('anna') })
  assert.equal(ok.status, 200)
  assert.deepEqual(await ok.json(), { risposte: { friend: 2 }, utenti: 3 })
  // anche il corpo di /api/rilascio non porta le risposte
  assert.ok(!JSON.stringify(await (await call('/api/rilascio', { h: asUser('anna') })).json()).includes('friend'))
})

test('il portale per yG passa sempre dall\'attiva, anche se la nuova ha utenti', async () => {
  assert.ok(s.portal === null, 'senza YG_PORTAL_TOKEN il portale non esiste')
  const x = creaSmistatore({
    root: dir, dataDir: join(dir, 'data3'), portaBase: 30000 + Math.floor(Math.random() * 9000), env: { YG_PORTAL_TOKEN: 'x'.repeat(40) },
    slotDir: (n) => join(dir, 'p-' + n), comando: () => ({ cmd: process.execPath, args: ['-e', FINTO] }),
    preparaSlot: async (_n, d) => { mkdirSync(d, { recursive: true }) }, log: () => {},
  })
  try {
    await new Promise<void>((ok) => x.portal!.listen(0, '127.0.0.1', ok))
    await x.avvia()
    await until(() => x.figli.blu.pronto && x.figli.verde.pronto)
    const url = `http://127.0.0.1:${(x.portal!.address() as AddressInfo).port}/portale/riepilogo`
    assert.deepEqual(await (await fetch(url)).json(), { portale: true, slot: 'blu' })
    x.rilascio.attivo = 'verde'
    assert.deepEqual(await (await fetch(url)).json(), { portale: true, slot: 'verde' })
  } finally { x.portal!.close(); await x.ferma() }
})

test('attivaPronta: una volta sola, quando l\'attiva risponde (la riga «Server avviato» che Wings cerca)', async () => {
  const visti: Record<string, string>[] = []
  const x = creaSmistatore({
    root: dir, dataDir: join(dir, 'data4'), portaBase: 30000 + Math.floor(Math.random() * 9000), env: {},
    slotDir: (n) => join(dir, 'q-' + n), comando: () => ({ cmd: process.execPath, args: ['-e', FINTO] }),
    preparaSlot: async (_n, d) => { mkdirSync(d, { recursive: true }) }, log: () => {}, attivaPronta: (c) => { visti.push(c) },
  })
  try {
    assert.equal(visti.length, 0)
    await x.avvia()
    await until(() => x.figli.blu.pronto && x.figli.verde.pronto)
    await wait(2500) // qualche giro di controllo in piu': l'annuncio resta uno
    assert.equal(visti.length, 1)
    assert.deepEqual(Object.keys(visti[0]).sort(), ['blu', 'verde'])
  } finally { await x.ferma() }
})

test('/api/rilascio non esiste senza PEAK_ADMIN', async () => {
  const x = creaSmistatore({ root: dir, dataDir: join(dir, 'data'), env: {}, log: () => {} })
  await new Promise<void>((ok) => x.server.listen(0, '127.0.0.1', ok))
  const r = await fetch(`http://127.0.0.1:${(x.server.address() as AddressInfo).port}/api/rilascio`, { headers: asUser('anna') })
  assert.equal(r.status, 404)
  x.server.close(); await x.ferma()
})

test('elenco, percentuale, indietro: validati, salvati su disco, e mai in mezzo a un file rotto', async () => {
  const post = (path: string, body: unknown) => call(path, { method: 'POST', h: asUser('anna'), body })
  assert.equal((await post('/api/rilascio', { percentuale: 150 })).status, 400)
  assert.equal((await post('/api/rilascio', { percentuale: '5' })).status, 400)
  assert.equal((await post('/api/rilascio', { utenti: 'bob' })).status, 400)
  assert.equal((await post('/api/rilascio', { utenti: [' Bob '], percentuale: 25 })).status, 200)
  assert.deepEqual(JSON.parse(readFileSync(join(dir, 'data/rilascio.json'), 'utf8')), { attivo: 'blu', utenti: ['bob'], percentuale: 25, commit: { blu: '', verde: '' } })
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'verde')
  assert.equal((await post('/api/rilascio/indietro', {})).status, 200)
  assert.deepEqual([s.rilascio.utenti, s.rilascio.percentuale], [[], 0])
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'blu')
  assert.equal((await post('/api/rilascio/aggiorna', { commit: 'non-un-commit; rm -rf' })).status, 400, 'il commit si controlla prima di arrivare a git')
})

test('errori contati per versione nell\'ultima ora (5xx e /api/errore)', async () => {
  s.rilascio.utenti = ['bob']
  await call('/boom', { h: asUser('bob') })
  await call('/boom', { h: asUser('bob') })
  await call('/api/errore', { method: 'POST', h: asUser('bob'), body: { msg: 'x' } })
  await call('/boom')
  const j = await (await call('/api/rilascio', { h: asUser('anna') })).json() as { slot: Record<string, { errori5xx: number; erroriClient: number }> }
  assert.deepEqual([j.slot.verde.errori5xx, j.slot.verde.erroriClient, j.slot.blu.errori5xx, j.slot.blu.erroriClient], [2, 1, 1, 0])
  s.rilascio.utenti = []
})

test('fail open: se la versione di un utente cade, va sull\'altra; poi riparte da sola e lui torna', async () => {
  s.rilascio.utenti = ['bob']
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'verde')
  s.figli.verde.proc!.kill('SIGKILL')
  await until(() => !s.figli.verde.pronto)
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'blu')
  assert.equal((await call('/x')).headers.get('x-peak-slot'), 'blu')
  await until(() => s.figli.verde.pronto)
  assert.equal(s.figli.verde.riavvii, 1)
  assert.equal((await call('/x', { h: asUser('bob') })).headers.get('x-peak-slot'), 'verde')
  s.rilascio.utenti = []
})

test('promuovi: i ruoli si scambiano senza riavviare, elenco e percentuale tornano a zero; la nuova giù non si promuove', async () => {
  const post = (path: string) => call(path, { method: 'POST', h: asUser('anna'), body: {} })
  await call('/api/rilascio', { method: 'POST', h: asUser('anna'), body: { utenti: ['bob'], percentuale: 10 } })
  const pidVerde = s.figli.verde.proc!.pid
  s.figli.verde.pronto = false
  assert.equal((await post('/api/rilascio/promuovi')).status, 409)
  s.figli.verde.pronto = true
  assert.equal((await post('/api/rilascio/promuovi')).status, 200)
  assert.deepEqual([s.rilascio.attivo, s.rilascio.utenti, s.rilascio.percentuale], ['verde', [], 0])
  assert.equal(s.figli.verde.proc!.pid, pidVerde, 'nessun riavvio')
  // il finto server ha ricevuto il messaggio: lo dice nella risposta
  const j = await (await call('/x', { h: asUser('carl') })).json() as { slot: string; ruolo: string }
  assert.deepEqual([j.slot, j.ruolo], ['verde', 'attivo'])
  const k = await (await call('/api/rilascio', { h: asUser('anna') })).json() as { attivo: string; slot: Record<string, { ruolo: string }> }
  assert.deepEqual([k.attivo, k.slot.blu.ruolo, k.slot.verde.ruolo], ['verde', 'nuovo', 'attivo'])
  assert.equal(JSON.parse(readFileSync(join(dir, 'data/rilascio.json'), 'utf8')).attivo, 'verde')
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
  const x = creaSmistatore({
    root, dataDir: join(dir, 'data2'), portaBase: 30000 + Math.floor(Math.random() * 9000), env: { PEAK_ADMIN: 'anna' },
    comando: () => ({ cmd: process.execPath, args: ['-e', FINTO] }), log: () => {},
  })
  await new Promise<void>((ok) => x.server.listen(0, '127.0.0.1', ok))
  const url = `http://127.0.0.1:${(x.server.address() as AddressInfo).port}`
  const post = (p: string, body: unknown = {}) => fetch(url + p, { method: 'POST', headers: { authorization: `Bearer ${token}` }, body: JSON.stringify(body) })
  try {
  await x.avvia()
  await until(() => x.figli.blu.pronto && x.figli.verde.pronto)
  assert.ok(existsSyncGit(join(root, '.slots/blu')) && existsSyncGit(join(root, '.slots/verde')))
  const primo = g(root, 'rev-parse', '--short', 'HEAD')
  assert.equal(g(join(root, '.slots/verde'), 'rev-parse', '--short', 'HEAD'), primo)

  // un commit nuovo su origin (da un altro clone)
  g(dir, 'clone', '-q', origin, altro); g(altro, 'commit', '-q', '--allow-empty', '-m', 'secondo'); g(altro, 'push', '-q', 'origin', 'main')
  const secondo = g(altro, 'rev-parse', '--short', 'HEAD')
  const c = await (await post('/api/rilascio/controlla')).json() as { origin: { commit: string; soggetto: string } }
  assert.deepEqual([c.origin.commit, c.origin.soggetto], [secondo, 'secondo'])

  const pidBlu = x.figli.blu.proc!.pid, pidVerde = x.figli.verde.proc!.pid
  assert.equal((await post('/api/rilascio/aggiorna')).status, 200)
  assert.equal(g(join(root, '.slots/verde'), 'rev-parse', '--short', 'HEAD'), secondo, 'la nuova ha il commit nuovo')
  assert.equal(g(join(root, '.slots/blu'), 'rev-parse', '--short', 'HEAD'), primo, 'l\'attiva non si tocca')
  assert.equal(x.figli.blu.proc!.pid, pidBlu, 'l\'attiva non si riavvia')
  assert.notEqual(x.figli.verde.proc!.pid, pidVerde, 'la nuova si')
  await until(() => x.figli.verde.pronto)
  assert.equal(x.figli.verde.info.soggetto, 'secondo')

  // dopo la promozione la nuova è l'altra: «aggiorna» tocca quella, e non la verde che adesso è l'attiva
  assert.equal((await post('/api/rilascio/promuovi')).status, 200)
  g(altro, 'commit', '-q', '--allow-empty', '-m', 'terzo'); g(altro, 'push', '-q', 'origin', 'main')
  const terzo = g(altro, 'rev-parse', '--short', 'HEAD')
  const pidVerde2 = x.figli.verde.proc!.pid
  assert.equal((await post('/api/rilascio/aggiorna')).status, 200)
  assert.equal(g(join(root, '.slots/blu'), 'rev-parse', '--short', 'HEAD'), terzo)
  assert.equal(g(join(root, '.slots/verde'), 'rev-parse', '--short', 'HEAD'), secondo)
  assert.equal(x.figli.verde.proc!.pid, pidVerde2)
  assert.equal((await post('/api/rilascio/aggiorna', { commit: 'ffffffffffff' })).status, 502, 'un commit che non esiste non cambia niente')
  } finally { x.server.close(); await x.ferma() }
})
const existsSyncGit = (d: string) => existsSync(join(d, '.git'))
