// Fase 9: allenamenti degli amici, mi piace e commenti, profilo, confronto, classifiche, condivisioni.
// Ogni rotta: proprietario, amico, sconosciuto, ex amico, senza sessione, allenamento privato, cancellato, amico silenziato.
import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import type { AddressInfo } from 'node:net'
import { createApp } from './index.ts'
import type { WireDoc } from './store.ts'

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const iso = (ms: number) => new Date(Math.floor(ms / 1000) * 1000).toISOString().replace('.000Z', 'Z')
const DAY = 86_400_000
const NOW = Date.now()

let dir: string, base: string
let app: ReturnType<typeof createApp>

before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'peak-amici-'))
  mkdirSync(join(dir, 'dist'))
  writeFileSync(join(dir, 'dist/index.html'), '<!doctype html><title>Peak</title>')
  app = createApp({ dataDir: join(dir, 'data'), staticDir: join(dir, 'dist'), env: { BASE_URL: 'http://x.test' } as never, send: async () => 201 })
  await new Promise<void>((ok) => app.server.listen(0, '127.0.0.1', ok))
  base = `http://127.0.0.1:${(app.server.address() as AddressInfo).port}`
})
after(() => { app.server.close(); app.store.close(); rmSync(dir, { recursive: true, force: true }) })

const login = (name: string) => {
  const user = app.store.upsertUser(name, `${name}@x.it`, name, name.toUpperCase())
  return { user, h: { cookie: `peak=${app.store.createSession(user.id, 1)}`, 'sec-fetch-site': 'same-origin' } as Record<string, string> }
}
type Who = ReturnType<typeof login>
const call = (path: string, h: Record<string, string>, init: { method?: string; body?: unknown } = {}) =>
  fetch(base + path, {
    method: init.method ?? (init.body !== undefined ? 'POST' : 'GET'), redirect: 'manual',
    headers: { ...(init.body !== undefined ? { 'content-type': 'application/json' } : {}), ...h },
    body: init.body !== undefined ? JSON.stringify(init.body) : undefined,
  })
const json = async <T = any>(path: string, h: Record<string, string>, init?: { method?: string; body?: unknown }): Promise<T> => (await call(path, h, init)).json() as Promise<T>
const befriend = (a: Who, b: Who) => { app.store.requestFriend(a.user.id, b.user.id); app.store.acceptFriend(b.user.id, a.user.id) }

let mCounter = 0
/** Scrive documenti dell'utente direttamente (stessa strada di `POST /api/sync`: parseDoc compreso). */
function put(who: Who, docs: { kind: string; uuid: string; data: unknown; deleted?: boolean }[]) {
  const wire = docs.map((d) => ({ kind: d.kind, uuid: d.uuid, data: d.data, m: NOW + ++mCounter, deleted: d.deleted ?? false }) as WireDoc)
  const out = app.store.push(who.user.id, wire, NOW + 10_000, 2)
  assert.deepEqual(out.scartati, [], JSON.stringify(out.scartati))
}
const exercise = (extra: object = {}) => ({ name: 'Panca', muscleGroup: 'petto', notes: '', incrementStep: 2.5, sortIndex: 0, isArchived: false, createdAt: iso(NOW - 90 * DAY), catalog: 'bench-press-barbell', ...extra })
/** Un allenamento finito `daysAgo` giorni fa con una serie di lavoro per ogni esercizio dato. */
function workout(who: Who, n: number, daysAgo: number, exercises: number[], extra: object = {}, sets: Partial<{ weight: number; reps: number; isWarmup: boolean }> = {}) {
  const start = NOW - daysAgo * DAY
  put(who, [
    { kind: 'workout', uuid: U(n), data: { date: iso(start), endedAt: iso(start + 3600_000), note: '', name: `Allenamento ${n}`, focus: '', ...extra } },
    ...exercises.map((e, i) => ({ kind: 'set', uuid: U(n * 100 + i), data: { workout: U(n), exercise: U(e), weight: 50, reps: 10, rpe: null, isWarmup: false, order: i, createdAt: iso(start + i * 60_000), noRecord: false, singleArm: false, ...sets } })),
  ])
}

test('feed: solo allenamenti visibili, finiti e vivi, dal più recente; i privati, quelli in corso e i cancellati no', async () => {
  const ann = login('ann1'), ben = login('ben1'), cat = login('cat1'), dan = login('dan1')
  befriend(ann, ben); befriend(ann, dan)
  put(ann, [1, 2, 3, 4, 5].map((n) => ({ kind: 'exercise', uuid: U(n), data: exercise({ name: `Esercizio ${n}`, catalog: n === 5 ? '' : 'bench-press-barbell', hidden: n === 4 }) })))
  workout(ann, 10, 3, [1, 2, 3, 4, 5], { visibility: 'friends', note: 'bella seduta' })
  workout(ann, 11, 1, [1], { visibility: 'friends' })
  workout(ann, 12, 2, [1]) // privato: nessuna visibilità
  put(ann, [{ kind: 'workout', uuid: U(13), data: { date: iso(NOW - 3600_000), endedAt: null, note: '', name: 'in corso', focus: '', visibility: 'friends' } }])
  workout(ann, 14, 4, [1], { visibility: 'friends' })
  put(ann, [{ kind: 'workout', uuid: U(14), data: null, deleted: true }])

  const feed = await json(`/api/feed`, ben.h)
  assert.deepEqual(feed.allenamenti.map((w: any) => w.uuid), [U(11), U(10)])
  assert.equal(feed.prossimo, null)
  const w10 = feed.allenamenti[1]
  assert.deepEqual(w10.owner, { id: ann.user.id, username: 'ann1', name: 'ANN1' })
  assert.equal(w10.note, 'bella seduta')
  assert.equal(w10.sets, 4, 'serie di lavoro dei soli esercizi visibili (il nascosto non conta)')
  assert.equal(w10.volume, 4 * 500)
  assert.equal(w10.seconds, 3600)
  assert.deepEqual(w10.exercises.map((e: any) => e.name), ['Esercizio 1', 'Esercizio 2', 'Esercizio 3'], 'primi tre, senza il nascosto')
  assert.equal(w10.more, 1)
  assert.ok(!('note' in feed.allenamenti[0]), 'senza descrizione, niente campo')

  // l'elenco di un solo amico: lo stesso
  assert.deepEqual((await json(`/api/amici/${ann.user.id}/allenamenti`, ben.h)).allenamenti.map((w: any) => w.uuid), [U(11), U(10)])
  // il proprietario non vede sé stesso nel feed, ma può leggere il proprio elenco
  assert.deepEqual((await json(`/api/feed`, ann.h)).allenamenti, [])
  assert.equal((await json(`/api/amici/${ann.user.id}/allenamenti`, ann.h)).allenamenti.length, 2)
  // sconosciuto: feed vuoto, elenco 404
  assert.deepEqual((await json(`/api/feed`, cat.h)).allenamenti, [])
  assert.equal((await call(`/api/amici/${ann.user.id}/allenamenti`, cat.h)).status, 404)
  assert.equal((await call(`/api/amici/99999/allenamenti`, cat.h)).status, 404, 'stessa risposta se l\'utente non esiste')
  // ex amico: sparisce subito
  assert.equal((await json(`/api/feed`, dan.h)).allenamenti.length, 2)
  app.store.removeFriend(ann.user.id, dan.user.id)
  assert.deepEqual((await json(`/api/feed`, dan.h)).allenamenti, [])
  assert.equal((await call(`/api/amici/${ann.user.id}/allenamenti`, dan.h)).status, 404)
  // senza sessione
  assert.equal((await call(`/api/feed`, { 'sec-fetch-site': 'same-origin' })).status, 401)
  assert.equal((await call(`/api/amici/${ann.user.id}/allenamenti`, {})).status, 401)
  // cambia la visibilità: sparisce all'istante; un client vecchio non la ripristina
  workout(ann, 11, 1, [1])
  assert.deepEqual((await json(`/api/feed`, ben.h)).allenamenti.map((w: any) => w.uuid), [U(10)])
})

test('feed: pagine fisse di 20 con cursore, nessun doppione né buco anche a pari data fra amici', async () => {
  const hub = login('hub'), a = login('pa'), b = login('pb')
  befriend(hub, a); befriend(hub, b)
  for (const who of [a, b]) put(who, [{ kind: 'exercise', uuid: U(1), data: exercise() }])
  // 30 allenamenti a testa, a due a due alla stessa ora fra i due amici
  const ids: string[] = []
  for (let i = 0; i < 30; i++) {
    workout(a, 100 + i, 40 - i, [1], { visibility: 'friends' })
    workout(b, 100 + i, 40 - i, [1], { visibility: 'friends' })
    ids.push(`${a.user.id}:${U(100 + i)}`, `${b.user.id}:${U(100 + i)}`)
  }
  const seen: string[] = []
  let cursor: string | null = null
  let pages = 0
  do {
    const page: any = await json(`/api/feed${cursor ? `?cursore=${cursor}` : ''}`, hub.h)
    assert.ok(page.allenamenti.length <= 20)
    if (page.prossimo) assert.equal(page.allenamenti.length, 20)
    seen.push(...page.allenamenti.map((w: any) => `${w.owner.id}:${w.uuid}`))
    cursor = page.prossimo
    pages++
  } while (cursor)
  assert.equal(pages, 3)
  assert.equal(seen.length, 60)
  assert.equal(new Set(seen).size, 60, 'nessun doppione')
  assert.deepEqual([...seen].sort(), [...ids].sort(), 'nessun buco')
  const dates = (await json(`/api/feed`, hub.h)).allenamenti.map((w: any) => w.date)
  assert.deepEqual(dates, [...dates].sort().reverse(), 'dal più recente')
  assert.equal((await call(`/api/feed?cursore=non-valido`, hub.h)).status, 400)
  // lo stesso con un solo amico
  const own = await json(`/api/amici/${a.user.id}/allenamenti`, hub.h)
  assert.equal(own.allenamenti.length, 20)
  assert.ok(own.prossimo)
})
