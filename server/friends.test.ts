// Fase 9: allenamenti degli amici, mi piace e commenti, profilo, confronto, classifiche, condivisioni.
// Ogni rotta: proprietario, amico, sconosciuto, ex amico, senza sessione, allenamento privato, cancellato, amico silenziato.
import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import type { AddressInfo } from 'node:net'
import { createHash } from 'node:crypto'
import { createApp } from './index.ts'
import type { WireDoc } from './store.ts'
import { FORMATO } from '../common/docs.ts'

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const iso = (ms: number) => new Date(Math.floor(ms / 1000) * 1000).toISOString().replace('.000Z', 'Z')
const DAY = 86_400_000
const NOW = Date.now()

let dir: string, base: string
/** Gli endpoint a cui il server ha mandato un push. */
const sent: string[] = []
const SOCIAL = { delay: 30, cooldown: 150 }
const sleep = (ms: number) => new Promise((ok) => setTimeout(ok, ms))
let app: ReturnType<typeof createApp>

before(async () => {
  dir = mkdtempSync(join(tmpdir(), 'peak-amici-'))
  mkdirSync(join(dir, 'dist'))
  writeFileSync(join(dir, 'dist/index.html'), '<!doctype html><title>Peak</title>')
  app = createApp({ dataDir: join(dir, 'data'), staticDir: join(dir, 'dist'), env: { BASE_URL: 'http://x.test' } as never, send: async (endpoint) => { sent.push(endpoint); return 201 }, socialTiming: SOCIAL })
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
  const out = app.store.push(who.user.id, wire, NOW + 10_000, FORMATO)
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

// ---- il mondo completo: un utente con TUTTO compilato, per provare che non esce nulla di troppo -----------------------

const sha = (c: string) => c.repeat(64)
const jpeg = (n: number) => Buffer.from([0xff, 0xd8, 0xff, 0xdb, n, 2, 3, 4])
const shaOf = (bytes: Buffer) => createHash('sha256').update(bytes).digest('hex')
/** Valori (e nomi di campo) che un amico non deve mai ricevere, in nessuna risposta. */
const FORBIDDEN = ['SENTINEL', '83.37', '1987', '17.77', '8.75', '143.21', '4321.5', '"rpe"', '"today"', '"rest"', '"restSeconds"', '"kcal"', '"hr"', '"sex"', '"birthYear"', '"height"', '"heardFrom"', 'altstore', '"bodyFat"', '"createdAt"', '"notes"', '"superset"', '"paused"']
let worldCache: ReturnType<typeof buildWorld> | null = null
const world = () => (worldCache ??= buildWorld())

function buildWorld() {
  const ann = login('wann'), ben = login('wben'), cat = login('wcat'), dan = login('wdan'), eve = login('weve')
  befriend(ann, ben); befriend(ann, dan); befriend(ann, eve)
  const p1 = jpeg(11), p2 = jpeg(12), prog = jpeg(13), exPhoto = jpeg(14)
  const P1 = shaOf(p1), P2 = shaOf(p2), PROG = shaOf(prog), EXP = shaOf(exPhoto)
  for (const [b, s] of [[p1, P1], [p2, P2], [prog, PROG], [exPhoto, EXP]] as const) app.store.savePhoto(ann.user.id, s, b)
  put(ann, [
    { kind: 'exercise', uuid: U(1), data: exercise({ name: 'Panca piana', notes: 'SENTINEL_EXNOTE', restSeconds: 97, photo: EXP }) },
    { kind: 'exercise', uuid: U(2), data: exercise({ name: 'SENTINEL_HIDDEN_EX', hidden: true, catalog: 'pec-deck' }) },
    { kind: 'exercise', uuid: U(3), data: exercise({ name: 'Mio attrezzo', catalog: '', custom: true, muscles: ['chest', 'triceps'], measure: 'reps', muscleGroup: 'petto' }) },
    { kind: 'exercise', uuid: U(4), data: exercise({ name: 'SENTINEL_ARCHIVED_EX', isArchived: true, catalog: 'lat-pulldown' }) },
    { kind: 'record', uuid: U(50), data: { exercise: U(1), date: iso(NOW - 80 * DAY), weight: 90, reps: 3, note: 'SENTINEL_RECNOTE', singleArm: false } },
    { kind: 'bodyweight', uuid: U(60), data: { date: iso(NOW - 2 * DAY), weight: 83.37, fromHealth: false } },
    { kind: 'setting', uuid: 'sex', data: { value: 'f' } },
    { kind: 'setting', uuid: 'birthYear', data: { value: 1987 } },
    { kind: 'setting', uuid: 'height', data: { value: 213 } },
    { kind: 'setting', uuid: 'heardFrom', data: { value: 'altstore' } },
    { kind: 'measurement', uuid: U(70), data: { date: iso(NOW - DAY), bodyFat: 17.77, note: 'SENTINEL_MEAS', photo: PROG } },
    { kind: 'template', uuid: U(80), data: { name: 'Push', items: [{ exercise: U(1), sets: 3, repsMin: 5, repsMax: 8, weight: 70, note: 'SENTINEL_PLAN', rest: 77, superset: 3, today: 'SENTINEL_TODAY' }], sortIndex: 0, createdAt: iso(NOW - 50 * DAY), hidden: false, icon: '', program: '', weekday: -1 } },
  ])
  const plan = [{ exercise: U(1), sets: 3, repsMin: 5, repsMax: 8, weight: 70, note: 'SENTINEL_PLAN_NOTE', rest: 91, superset: 2, today: 'SENTINEL_TODAY' }]
  const at = (d: number, m = 0) => iso(NOW - d * DAY + m)
  const set = (n: number, wk: number, ex: number, weight: number, reps: number, d: number, order: number, extra: object = {}) =>
    ({ kind: 'set', uuid: U(n), data: { workout: U(wk), exercise: U(ex), weight, reps, rpe: 8.75, isWarmup: false, order, createdAt: at(d, order * 90_000), noRecord: false, singleArm: false, ...extra } })
  put(ann, [
    // W1: visibile, con descrizione, foto, record, riscaldamento, esercizio nascosto e archiviato, esercizio personalizzato
    { kind: 'workout', uuid: U(200), data: { date: at(2), endedAt: at(2, 3600_000), note: 'descrizione pubblica', name: 'Push A', focus: 'petto', template: U(80), plan, photos: [P1, P2], visibility: 'friends' } },
    set(300, 200, 1, 40, 10, 2, 0, { isWarmup: true }), set(301, 200, 1, 100, 5, 2, 1), set(302, 200, 1, 100, 6, 2, 2), set(303, 200, 2, 55.5, 12, 2, 3), set(304, 200, 3, 0, 15, 2, 4), set(305, 200, 4, 60, 10, 2, 5),
    // W2: privato (nessuna visibilità), nome segreto
    { kind: 'workout', uuid: U(201), data: { date: at(1), endedAt: at(1, 3600_000), note: 'SENTINEL_PRIVATE_NOTE', name: 'SENTINEL_PRIVATE_WORKOUT', focus: '', photos: [P2] } },
    set(310, 201, 1, 120, 3, 1, 0),
    // W3: visibile ma vecchio, senza foto
    { kind: 'workout', uuid: U(202), data: { date: at(20), endedAt: at(20, 3000_000), note: '', name: 'Push B', focus: '', visibility: 'friends' } },
    set(320, 202, 1, 80, 8, 20, 0),
  ])
  // campi che i documenti validati non hanno più (battito, kcal), ma che un database vecchio o scritto a mano potrebbe avere
  app.store.db.prepare("UPDATE docs SET data = json_set(data, '$.hr', json('{\"avg\":143.21}'), '$.kcal', 4321.5) WHERE user_id = ? AND kind = 'workout' AND uuid = ?").run(ann.user.id, U(200))
  app.store.removeFriend(ann.user.id, dan.user.id) // dan era amico: ora è un ex
  return { ann, ben, cat, dan, eve, P1, P2, PROG, EXP }
}

/** Nessuna risposta deve contenere un valore proibito: la serializzazione intera, non campo per campo. */
const assertClean = (what: string, body: unknown) => {
  const text = typeof body === 'string' ? body : JSON.stringify(body)
  for (const bad of FORBIDDEN) assert.ok(!text.includes(bad), `${what}: contiene ${bad}`)
}

test('dettaglio: serie, record, muscoli e come copiarlo; mai note, rpe, orari, recuperi, nascosti', async () => {
  const w = world()
  const res = await call(`/api/amici/${w.ann.user.id}/allenamenti/${U(200)}`, w.ben.h)
  assert.equal(res.status, 200)
  const d = await res.json() as any
  assertClean('dettaglio', d)
  assert.equal(d.name, 'Push A')
  assert.equal(d.note, 'descrizione pubblica')
  assert.deepEqual(d.photos, [w.P1, w.P2])
  assert.deepEqual(d.exercises.map((e: any) => e.name), ['Panca piana', 'Mio attrezzo'], 'esercizi nascosto e archiviato fuori, nell\'ordine in cui si sono fatti')
  const panca = d.exercises[0]
  assert.deepEqual(panca.sets, [
    { weight: 40, reps: 10, warmup: true },
    { weight: 100, reps: 5, record: true },
    { weight: 100, reps: 6, record: true },
  ])
  assert.deepEqual(panca.muscles, ['chest', 'triceps'])
  assert.deepEqual(d.exercises[1], { catalog: '', name: 'Mio attrezzo', group: 'petto', measure: 'reps', muscles: ['chest', 'triceps'], sets: [{ weight: 0, reps: 15, record: true }] })
  assert.deepEqual(d.records.map((r: any) => [r.name, r.weight, r.reps]), [['Panca piana', 100, 5], ['Panca piana', 100, 6], ['Mio attrezzo', 0, 15]])
  assert.deepEqual(d.muscles, { chest: 3, triceps: 1.5 }, 'serie di lavoro: 1 al principale, mezza ai secondari; il riscaldamento no')
  assert.equal(d.sets, 3)
  assert.equal(d.volume, 100 * 5 + 100 * 6, 'peso x ripetizioni; le serie a corpo libero non pesano')
  assert.deepEqual(d.copy, { name: 'Push A', rows: [
    { catalog: 'bench-press-barbell', name: 'Panca piana', group: 'petto', sets: 2, repsMin: 5, repsMax: 6 },
    { catalog: '', name: 'Mio attrezzo', group: 'petto', measure: 'reps', muscles: ['chest', 'triceps'], sets: 1, repsMin: 15, repsMax: 15 },
  ] })
  // il proprietario lo legge anche lui; l'altro allenamento visibile pure
  assert.equal((await call(`/api/amici/${w.ann.user.id}/allenamenti/${U(200)}`, w.ann.h)).status, 200)
  assert.equal((await call(`/api/amici/${w.ann.user.id}/allenamenti/${U(202)}`, w.ben.h)).status, 200)
})

test('dettaglio: sconosciuto, ex amico, senza sessione, privato, inesistente, cancellato: la stessa 404', async () => {
  const w = world()
  const answers = new Map<string, string>()
  const ask = async (label: string, path: string, h: Record<string, string>) => {
    const r = await call(path, h)
    answers.set(label, `${r.status} ${await r.text()}`)
  }
  const mine = `/api/amici/${w.ann.user.id}/allenamenti`
  await ask('sconosciuto', `${mine}/${U(200)}`, w.cat.h)
  await ask('ex amico', `${mine}/${U(200)}`, w.dan.h)
  await ask('privato', `${mine}/${U(201)}`, w.ben.h)
  await ask('inesistente', `${mine}/${U(999)}`, w.ben.h)
  await ask('uuid rotto', `${mine}/non-un-uuid-non-un-uuid-non-un-uuid-1`, w.ben.h)
  await ask('utente inesistente', `/api/amici/99999/allenamenti/${U(200)}`, w.ben.h)
  // cancellato
  put(w.ann, [{ kind: 'workout', uuid: U(203), data: { date: iso(NOW - DAY), endedAt: iso(NOW - DAY + 1000), note: '', name: 'x', focus: '', visibility: 'friends' } }])
  assert.equal((await call(`${mine}/${U(203)}`, w.ben.h)).status, 200)
  put(w.ann, [{ kind: 'workout', uuid: U(203), data: null, deleted: true }])
  await ask('cancellato', `${mine}/${U(203)}`, w.ben.h)
  assert.deepEqual([...new Set(answers.values())], ['404 {"error":"non trovato"}'], JSON.stringify([...answers]))
  assert.equal((await call(`${mine}/${U(200)}`, { 'sec-fetch-site': 'same-origin' })).status, 401)
  assert.equal((await call(`${mine}/${U(200)}`, {})).status, 401)
  // la foto di un allenamento privato non esce
  assert.equal((await call(`${mine}/${U(201)}/foto/${w.P2}`, w.ben.h)).status, 404)
})

test('foto dell\'allenamento: solo agli amici e solo se è una delle sue; mai quelle dei progressi o degli esercizi', async () => {
  const w = world()
  const mine = `/api/amici/${w.ann.user.id}/allenamenti/${U(200)}/foto`
  const ok = await call(`${mine}/${w.P1}`, w.ben.h)
  assert.equal(ok.status, 200)
  assert.equal(ok.headers.get('content-type'), 'image/jpeg')
  assert.deepEqual(Buffer.from(await ok.arrayBuffer()), jpeg(11))
  assert.equal((await call(`${mine}/${w.P1}`, w.ann.h)).status, 200, 'il proprietario')
  for (const [label, h] of [['sconosciuto', w.cat.h], ['ex amico', w.dan.h], ['senza sessione', {}]] as const) assert.notEqual((await call(`${mine}/${w.P1}`, h)).status, 200, label)
  assert.equal((await call(`${mine}/${w.PROG}`, w.ben.h)).status, 404, 'foto dei progressi: mai')
  assert.equal((await call(`${mine}/${w.EXP}`, w.ben.h)).status, 404, 'foto di un esercizio: no')
  assert.equal((await call(`${mine}/${sha('e')}`, w.ben.h)).status, 404)
  assert.equal((await call(`/api/amici/${w.ann.user.id}/allenamenti/${U(202)}/foto/${w.P1}`, w.ben.h)).status, 404, 'una foto di un altro allenamento')
  // l'amico non può più leggerla se l'allenamento torna privato
  const wk = { date: iso(NOW - DAY), endedAt: iso(NOW - DAY + 1000), note: '', name: 'tmp', focus: '', photos: [w.P1] }
  put(w.ann, [{ kind: 'workout', uuid: U(204), data: { ...wk, visibility: 'friends' } }])
  assert.equal((await call(`/api/amici/${w.ann.user.id}/allenamenti/${U(204)}/foto/${w.P1}`, w.ben.h)).status, 200)
  put(w.ann, [{ kind: 'workout', uuid: U(204), data: wk }])
  assert.equal((await call(`/api/amici/${w.ann.user.id}/allenamenti/${U(204)}/foto/${w.P1}`, w.ben.h)).status, 404)
})

test('profilo: numeri dei soli allenamenti visibili, grafico a 12 settimane; vecchi e privati non entrano', async () => {
  const w = world()
  const r = await call(`/api/amici/${w.ann.user.id}/profilo`, w.ben.h)
  assert.equal(r.status, 200)
  const p = await r.json() as any
  assertClean('profilo', p)
  assert.deepEqual([p.id, p.username, p.name], [w.ann.user.id, 'wann', 'WANN'])
  // due allenamenti visibili (200 e 202): il privato 201 non c'è; serie di lavoro: 2 + 1 (esercizi visibili) + 1
  assert.equal(p.shared.workouts, 2)
  assert.equal(p.shared.sets, 4)
  assert.equal(p.shared.last, Date.parse(iso(NOW - 2 * DAY)))
  assert.equal(p.weeks.length, 12)
  assert.equal(p.weeks.reduce((n: number, x: any) => n + x.workouts, 0), 2)
  assert.deepEqual(Object.keys(p.activity).sort(), ['last', 'sessions30', 'streak', 'volume30'], 'quello che la lega mostra già, non di più')
  assert.equal(p.muted, false)
  // silenziare un amico (impostazione dell'utente che chiede) si vede nel suo profilo
  put(w.eve, [{ kind: 'setting', uuid: 'mutedFriends', data: { value: ['WANN'] } }])
  assert.equal((await json(`/api/amici/${w.ann.user.id}/profilo`, w.eve.h)).muted, true, 'senza badare alle maiuscole')
  assert.equal((await call(`/api/amici/${w.ann.user.id}/profilo`, w.ann.h)).status, 200, 'il proprio')
  for (const [label, h] of [['sconosciuto', w.cat.h], ['ex amico', w.dan.h]] as const) assert.equal((await call(`/api/amici/${w.ann.user.id}/profilo`, h)).status, 404, label)
  assert.equal((await call(`/api/amici/${w.ann.user.id}/profilo`, {})).status, 401)
  assert.equal((await call(`/api/amici/99999/profilo`, w.ben.h)).status, 404)
})

test('confronto: totali e radar dei due, esercizi in comune con 1RM e differenze; l\'amico solo sui suoi allenamenti visibili', async () => {
  const w = world()
  // ben ha una panca (90 x 5) in un allenamento di ieri
  put(w.ben, [{ kind: 'exercise', uuid: U(1), data: exercise({ name: 'Bench di Ben' }) }])
  workout(w.ben, 700, 1, [1], {}, { weight: 90, reps: 5 })
  const r = await call(`/api/amici/${w.ann.user.id}/confronto?periodo=30`, w.ben.h)
  assert.equal(r.status, 200)
  const c = await r.json() as any
  assertClean('confronto', c)
  assert.equal(c.days, 30)
  assert.deepEqual([c.with.username, c.with.shared], ['wann', 2])
  assert.equal(c.me.workouts, 1)
  assert.equal(c.friend.workouts, 2, 'i due visibili; il privato (ieri, 120 x 3) non conta')
  assert.equal(c.friend.sets, 4)
  assert.deepEqual([c.me.groups.petto, c.me.groups.braccia], [1, 0.5], 'una serie di panca: 1 al petto, mezza ai tricipiti')
  assert.equal(c.friend.volume, 100 * 5 + 100 * 6 + 80 * 8)
  assert.equal(c.me.volume, 90 * 5)
  assert.deepEqual(c.exercises.map((e: any) => e.catalog), ['bench-press-barbell'], 'in comune: solo voci del catalogo, visibili a entrambi')
  const e = c.exercises[0]
  const epley = (wt: number, reps: number) => wt * (1 + reps / 30)
  assert.ok(Math.abs(e.me.oneRm - epley(90, 5)) < 1e-9)
  assert.ok(Math.abs(e.friend.oneRm - epley(100, 6)) < 1e-9, 'il 120 x 3 del privato avrebbe dato 132')
  assert.ok(Math.abs(e.delta.oneRm - (epley(90, 5) - epley(100, 6))) < 1e-9)
  const best = (side: any) => side.records.find((x: any) => x.kind === 'best')
  assert.deepEqual([best(e.me).weight, best(e.friend).weight, e.delta.records.best], [90, 100, -10])
  assert.ok(!JSON.stringify(e).includes('"set"') && !JSON.stringify(e).includes('"workout"') && !JSON.stringify(e).includes('"date"'), 'niente uuid di serie o date')
  // il periodo: 7 giorni lascia fuori l'allenamento di venti giorni fa
  const week = await json(`/api/amici/${w.ann.user.id}/confronto?periodo=7`, w.ben.h)
  assert.deepEqual([week.friend.workouts, Math.round(week.exercises[0].friend.oneRm)], [1, 120])
  const all = await json(`/api/amici/${w.ann.user.id}/confronto?periodo=0`, w.ben.h)
  assert.equal(all.friend.workouts, 2)
  assert.equal((await call(`/api/amici/${w.ann.user.id}/confronto?periodo=5`, w.ben.h)).status, 400)
  // chi non può guardare, o non ha il proprio: 404 / 401
  assert.equal((await call(`/api/amici/${w.ann.user.id}/confronto`, w.cat.h)).status, 404)
  assert.equal((await call(`/api/amici/${w.ann.user.id}/confronto`, w.dan.h)).status, 404)
  assert.equal((await call(`/api/amici/${w.ann.user.id}/confronto`, w.ann.h)).status, 404, 'con sé stessi no')
  assert.equal((await call(`/api/amici/${w.ann.user.id}/confronto`, {})).status, 401)
})

test('classifica per periodo: serie del periodo, e il tocco sull\'allenamento del record solo se lo vedi', async () => {
  const cy = login('cy'), di = login('di'), ed = login('ed')
  befriend(cy, di)
  for (const who of [cy, di]) put(who, [{ kind: 'exercise', uuid: U(1), data: exercise() }])
  workout(cy, 800, 100, [1], { visibility: 'friends' }, { weight: 150, reps: 1 }) // vecchio e visibile: il migliore di sempre
  workout(cy, 801, 3, [1], { visibility: 'friends' }, { weight: 100, reps: 5 }) // recente e visibile
  workout(di, 810, 2, [1], { visibility: 'friends' }, { weight: 60, reps: 10 })
  const board = async (h: Record<string, string>, q = '') => (await json(`/api/classifica/bench-press-barbell${q}`, h)).righe as any[]
  let rows = await board(di.h)
  assert.deepEqual(rows.map((r) => [r.username, r.oneRm, r.workout]), [['cy', 150, U(800)], ['di', 80, U(810)]])
  assert.deepEqual(Object.keys(rows[0]).sort(), ['date', 'id', 'name', 'oneRm', 'reps', 'tu', 'username', 'weight', 'workout'])
  rows = await board(di.h, '?periodo=30')
  assert.deepEqual(rows.map((r) => [r.username, r.weight, r.reps, r.workout]), [['cy', 100, 5, U(801)], ['di', 60, 10, U(810)]], 'l\'allenamento di 100 giorni fa è fuori')
  assert.equal((await call('/api/classifica/bench-press-barbell?periodo=5', di.h)).status, 400)
  // un record fatto in un allenamento privato: la classifica c'era già, ma il link all'allenamento no
  workout(cy, 802, 1, [1], {}, { weight: 200, reps: 1 })
  rows = await board(di.h, '?periodo=30')
  assert.equal(rows[0].username, 'cy'); assert.equal(rows[0].weight, 200)
  assert.ok(!('workout' in rows[0]), 'privato: nessun riferimento all\'allenamento')
  // chi non è amico non vede nessuno
  assert.deepEqual((await board(ed.h)).map((r) => r.username), [])
  assert.equal((await call('/api/classifica/bench-press-barbell', {})).status, 401)
  // il tuo record: il link c'è solo se l'allenamento è visibile
  assert.ok((await board(cy.h, '?periodo=7')).every((r) => !('workout' in r) || r.workout !== U(802)))
  // l'elenco degli esercizi in classifica
  const list = await json('/api/classifiche?periodo=30', di.h)
  assert.deepEqual(list.esercizi.map((e: any) => [e.catalog, e.participants, e.me, typeof e.name]), [['bench-press-barbell', 2, true, 'string']])
  assert.deepEqual((await json('/api/classifiche', ed.h)).esercizi, [])
  assert.equal((await call('/api/classifiche?periodo=1', di.h)).status, 400)
})

// ---- 9.2 mi piace e commenti ------------------------------------------------------------------------------------------

const wkPath = (owner: Who, n: number) => `/api/amici/${owner.user.id}/allenamenti/${U(n)}`
const dbCount = (table: 'likes' | 'comments', owner: number) => Number((app.store.db.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE owner = ?`).get(owner) as { n: number }).n)

test('mi piace: l\'amico lo mette e lo toglie, conta nel feed e nel dettaglio; stesso mi piace due volte = uno', async () => {
  const o = login('lk_o'), f = login('lk_f'), g = login('lk_g'), x = login('lk_x')
  befriend(o, f); befriend(o, g)
  put(o, [{ kind: 'exercise', uuid: U(1), data: exercise() }]); workout(o, 900, 1, [1], { visibility: 'friends' })
  assert.deepEqual((await json(`${wkPath(o, 900)}/mipiace`, f.h, { method: 'POST' })).likes, { n: 1, me: true, recent: [{ username: 'lk_f', name: 'LK_F' }] })
  assert.equal((await json(`${wkPath(o, 900)}/mipiace`, f.h, { method: 'POST' })).likes.n, 1, 'due volte = uno')
  assert.equal((await json(`${wkPath(o, 900)}/mipiace`, g.h, { method: 'POST' })).likes.n, 2)
  const feed = (await json('/api/feed', f.h)).allenamenti[0]
  assert.deepEqual([feed.likes, feed.commentCount], [{ n: 2, me: true }, 0])
  const d = await json(wkPath(o, 900), g.h)
  assert.deepEqual([d.likes, d.recentLikes.map((p: any) => p.username)], [{ n: 2, me: true }, ['lk_g', 'lk_f']])
  assert.equal((await json(`${wkPath(o, 900)}/mipiace`, f.h, { method: 'DELETE' })).likes.n, 1)
  assert.equal((await json(wkPath(o, 900), f.h)).likes.me, false)
  assert.equal((await json(`${wkPath(o, 900)}/mipiace`, o.h, { method: 'POST' })).likes.n, 2, 'anche il proprietario')
  // chi non può vedere l'allenamento non può metterci mi piace: la solita 404
  assert.equal((await call(`${wkPath(o, 900)}/mipiace`, x.h, { method: 'POST' })).status, 404)
  assert.equal((await call(`${wkPath(o, 900)}/mipiace`, {}, { method: 'POST' })).status, 401)
  assert.equal((await call(`${wkPath(o, 999)}/mipiace`, f.h, { method: 'POST' })).status, 404)
  assert.equal((await call(`${wkPath(o, 900)}/mipiace`, f.h, { method: 'PUT' })).status, 404, 'metodo non previsto')
})

test('mi piace e commenti spariscono subito: allenamento reso privato, cancellato, amico tolto', async () => {
  const o = login('hd_o'), f = login('hd_f'), g = login('hd_g')
  befriend(o, f); befriend(o, g)
  put(o, [{ kind: 'exercise', uuid: U(1), data: exercise() }])
  const mk = (n: number, vis = true) => workout(o, n, 1, [1], vis ? { visibility: 'friends' } : {})
  for (const n of [910, 911, 912]) { mk(n); await call(`${wkPath(o, n)}/mipiace`, f.h, { method: 'POST' }); await call(`${wkPath(o, n)}/commenti`, f.h, { body: { testo: 'bravo' } }); await call(`${wkPath(o, n)}/mipiace`, g.h, { method: 'POST' }) }
  assert.equal(dbCount('likes', o.user.id), 6)
  // reso privato: l'amico non vede più né l'allenamento né i suoi mi piace/commenti, e non può più metterne
  mk(910, false)
  assert.equal((await call(wkPath(o, 910), f.h)).status, 404)
  assert.equal((await call(`${wkPath(o, 910)}/mipiace`, f.h, { method: 'POST' })).status, 404)
  assert.equal((await call(`${wkPath(o, 910)}/commenti`, f.h, { body: { testo: 'x' } })).status, 404)
  assert.ok(!(await json('/api/feed', f.h)).allenamenti.some((w: any) => w.uuid === U(910)))
  // ...e se torna visibile ritrova i suoi
  mk(910)
  assert.equal((await json(wkPath(o, 910), f.h)).likes.n, 2)
  // cancellato: le righe vanno via davvero
  put(o, [{ kind: 'workout', uuid: U(911), data: null, deleted: true }])
  assert.equal(dbCount('likes', o.user.id), 4)
  assert.equal(dbCount('comments', o.user.id), 2)
  assert.equal((await call(wkPath(o, 911), f.h)).status, 404)
  // l'amico tolto: i suoi mi piace e commenti sui miei allenamenti non ci sono più, per nessuno; quelli di g restano
  app.store.removeFriend(o.user.id, f.user.id)
  assert.deepEqual([dbCount('likes', o.user.id), dbCount('comments', o.user.id)], [2, 0])
  const d = await json(wkPath(o, 912), g.h)
  assert.deepEqual([d.likes.n, d.comments.length], [1, 0])
  assert.equal((await call(`${wkPath(o, 912)}/mipiace`, f.h, { method: 'POST' })).status, 404)
  // anche se le righe ci fossero ancora (inserite a mano), chi non è più amico non conta
  app.store.addLike(o.user.id, U(912), f.user.id)
  assert.equal((await json(wkPath(o, 912), g.h)).likes.n, 1)
})

test('commenti: testo semplice fino a 500 caratteri; li cancella l\'autore o il proprietario', async () => {
  const o = login('cm_o'), f = login('cm_f'), g = login('cm_g'), x = login('cm_x')
  befriend(o, f); befriend(o, g)
  put(o, [{ kind: 'exercise', uuid: U(1), data: exercise() }]); workout(o, 920, 1, [1], { visibility: 'friends' })
  const post = (who: Who, testo: unknown) => call(`${wkPath(o, 920)}/commenti`, who.h, { body: { testo } })
  const r = await json(`${wkPath(o, 920)}/commenti`, f.h, { body: { testo: '  <b>Forza</b> & "bravo"\nbis  ' } })
  assert.deepEqual([r.comment.text, r.comment.mine, r.comment.canDelete, r.comment.user.username], ['<b>Forza</b> & "bravo"\nbis', true, true, 'cm_f'], 'testo semplice: niente HTML da togliere, il client lo mostra come testo')
  assert.equal((await post(g, 'ok')).status, 200)
  assert.equal((await post(f, 'a'.repeat(500))).status, 200)
  assert.equal((await post(f, '🏋️'.repeat(100))).status, 200, '500 caratteri sono punti di codice, non unità UTF-16')
  for (const bad of ['', '   ', 'a'.repeat(501), 'ciao\u0000', 'ciao\u0007', 'x‮y', 42, null, ['a'], { a: 1 }]) assert.equal((await post(f, bad)).status, 400, JSON.stringify(bad))
  assert.equal((await call(`${wkPath(o, 920)}/commenti`, f.h, { body: {} })).status, 400)
  assert.equal((await post(x, 'ciao')).status, 404, 'sconosciuto')
  assert.equal((await post({ h: {} } as Who, 'ciao')).status, 401)
  const d = await json(wkPath(o, 920), g.h)
  assert.equal(d.commentCount, 4)
  assert.deepEqual(d.comments.map((c: any) => [c.user.username, c.mine, c.canDelete]), [['cm_f', false, false], ['cm_g', true, true], ['cm_f', false, false], ['cm_f', false, false]])
  const ids = d.comments.map((c: any) => c.id)
  assert.equal((await call(`${wkPath(o, 920)}/commenti/${ids[0]}`, g.h, { method: 'DELETE' })).status, 404, 'un altro amico non cancella')
  assert.equal((await call(`${wkPath(o, 920)}/commenti/${ids[0]}`, x.h, { method: 'DELETE' })).status, 404, 'uno sconosciuto nemmeno')
  assert.equal((await call(`${wkPath(o, 920)}/commenti/${ids[0]}`, f.h, { method: 'DELETE' })).status, 200, 'l\'autore')
  assert.equal((await call(`${wkPath(o, 920)}/commenti/${ids[0]}`, f.h, { method: 'DELETE' })).status, 404, 'già cancellato')
  assert.equal((await call(`${wkPath(o, 920)}/commenti/${ids[1]}`, o.h, { method: 'DELETE' })).status, 200, 'il proprietario cancella quello di un altro')
  assert.equal((await call(`${wkPath(o, 921)}/commenti/${ids[2]}`, o.h, { method: 'DELETE' })).status, 404, 'solo sul suo allenamento')
  assert.deepEqual((await json(wkPath(o, 920), o.h)).comments.map((c: any) => c.id), [ids[2], ids[3]])
})

test('commenti: al massimo 20 al minuto per utente e 200 per allenamento', async () => {
  const o = login('rl_o'), f = login('rl_f')
  befriend(o, f)
  put(o, [{ kind: 'exercise', uuid: U(1), data: exercise() }]); workout(o, 930, 1, [1], { visibility: 'friends' })
  const statuses: number[] = []
  for (let i = 0; i < 22; i++) statuses.push((await call(`${wkPath(o, 930)}/commenti`, f.h, { body: { testo: `n${i}` } })).status)
  assert.deepEqual([statuses.filter((s) => s === 200).length, statuses.filter((s) => s === 429).length], [20, 2])
  // il tetto per allenamento: si riempie a mano, il 201° è un 409
  for (let i = 20; i < 200; i++) app.store.addComment(o.user.id, U(930), f.user.id, 'x')
  const g = login('rl_g'); befriend(o, g)
  assert.equal((await call(`${wkPath(o, 930)}/commenti`, g.h, { body: { testo: 'ultimo' } })).status, 409)
})

test('notifiche: una raffica di mi piace e commenti è un solo avviso push, solo a chi lo sa mostrare; l\'amico silenziato non ne fa', async () => {
  const o = login('nt_o'), f1 = login('nt_f1'), f2 = login('nt_f2'), f3 = login('nt_f3'), mm = login('nt_mm'), x = login('nt_x')
  for (const f of [f1, f2, f3, mm]) befriend(o, f)
  put(o, [{ kind: 'exercise', uuid: U(1), data: exercise() }, { kind: 'setting', uuid: 'mutedFriends', data: { value: ['NT_MM'] } }])
  workout(o, 940, 1, [1], { visibility: 'friends', name: 'Gambe' }); workout(o, 941, 1, [1], { visibility: 'friends', name: 'Schiena' })
  const E_NEW = 'https://fcm.googleapis.com/fcm/send/nuovo', E_OLD = 'https://fcm.googleapis.com/fcm/send/vecchio'
  assert.equal((await call('/api/push', o.h, { body: { endpoint: E_NEW, social: true } })).status, 200)
  assert.equal((await call('/api/push', o.h, { body: { endpoint: E_OLD } })).status, 200, 'un client che non dice «social» (service worker vecchio) non riceve avvisi sociali')
  sent.length = 0
  for (const f of [f1, f2, f3]) { await call(`${wkPath(o, 940)}/mipiace`, f.h, { method: 'POST' }); await call(`${wkPath(o, 941)}/mipiace`, f.h, { method: 'POST' }) }
  await call(`${wkPath(o, 940)}/commenti`, f1.h, { body: { testo: 'ciao' } })
  await call(`${wkPath(o, 940)}/mipiace`, o.h, { method: 'POST' }) // il proprietario non si avvisa da solo
  assert.deepEqual(sent, [], 'subito niente: si aspetta la fine della raffica')
  await sleep(SOCIAL.delay + 80)
  assert.deepEqual(sent, [E_NEW], 'un solo avviso per sette eventi, e non al browser senza «social»')
  // le novità, raggruppate per allenamento, con i nomi
  const n = await json('/api/notifiche', o.h)
  assert.deepEqual(n.nuove.map((e: any) => [e.name, e.likes, e.comments, e.people.length]).sort(), [['Gambe', 3, 1, 3], ['Schiena', 3, 0, 3]])
  assert.deepEqual(n.nuove.map((e: any) => e.owner), [o.user.id, o.user.id])
  // l'amico silenziato: il mi piace c'è sull'allenamento ma non fa avvisi né novità
  await call(`${wkPath(o, 940)}/mipiace`, mm.h, { method: 'POST' })
  assert.equal((await json(wkPath(o, 940), o.h)).likes.n, 5, 'il mi piace c\'è')
  await sleep(SOCIAL.delay + SOCIAL.cooldown + 80)
  assert.deepEqual(sent, [E_NEW], 'silenziato: nessun avviso')
  assert.ok(!JSON.stringify((await json('/api/notifiche', o.h)).nuove).includes('nt_mm'))
  // dopo la pausa, un nuovo evento dà un nuovo avviso
  await call(`${wkPath(o, 941)}/commenti`, f2.h, { body: { testo: 'ancora' } })
  await sleep(SOCIAL.delay + 80)
  assert.deepEqual(sent, [E_NEW, E_NEW])
  // le novità si ricalcolano con le regole di adesso: allenamento reso privato o amico tolto = sparisce
  put(o, [{ kind: 'workout', uuid: U(941), data: { date: iso(NOW - DAY), endedAt: iso(NOW - DAY + 3600_000), note: '', name: 'Schiena', focus: '' } }])
  app.store.removeFriend(o.user.id, f3.user.id)
  const after = await json('/api/notifiche', o.h)
  assert.deepEqual(after.nuove.map((e: any) => [e.name, e.likes, e.comments]), [['Gambe', 2, 1]], 'solo Gambe (941 è privato), senza il mi piace di f3 (non è più amico)')
  // segnate come lette: vuote; e le rotte sono chiuse agli altri
  assert.equal((await call('/api/notifiche/lette', o.h, { method: 'POST' })).status, 200)
  assert.deepEqual((await json('/api/notifiche', o.h)).nuove, [])
  assert.deepEqual((await json('/api/notifiche', x.h)).nuove, [], 'nessuna novità per gli altri')
  assert.equal((await call('/api/notifiche', {})).status, 401)
  assert.equal((await call('/api/notifiche/lette', { 'sec-fetch-site': 'same-origin' }, { method: 'POST' })).status, 401)
  // un cookie dall'esterno (cross-site) non vale: la protezione è quella delle altre rotte di scrittura
  assert.equal((await call(`${wkPath(o, 940)}/mipiace`, { cookie: o.h.cookie, 'sec-fetch-site': 'cross-site' }, { method: 'POST' })).status, 401)
  assert.equal((await call(`${wkPath(o, 940)}/commenti`, { cookie: f1.h.cookie, 'sec-fetch-site': 'cross-site' }, { body: { testo: 'x' } })).status, 401)
})

test('database esistente: si apre senza perdere nulla, le iscrizioni push vecchie restano senza avvisi sociali; account cancellato = sociale cancellato', async () => {
  const { DatabaseSync } = await import('node:sqlite')
  const { openStore } = await import('./store.ts')
  const d = mkdtempSync(join(tmpdir(), 'peak-vecchio-'))
  try {
    const old = new DatabaseSync(join(d, 'peak.db'))
    old.exec(`CREATE TABLE users (id INTEGER PRIMARY KEY, sub TEXT NOT NULL UNIQUE, email TEXT NOT NULL DEFAULT '', username TEXT NOT NULL DEFAULT '', name TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL);
      CREATE TABLE push_subs (id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL, endpoint TEXT NOT NULL UNIQUE, due_at INTEGER);
      INSERT INTO users (sub, username, created_at) VALUES ('a', 'a', 1), ('b', 'b', 1);
      INSERT INTO push_subs (user_id, endpoint, due_at) VALUES (1, 'https://fcm.googleapis.com/x', 99);`)
    old.close()
    const s = openStore(d)
    assert.deepEqual(s.db.prepare('SELECT endpoint, due_at, social FROM push_subs').all().map((r) => ({ ...r })), [{ endpoint: 'https://fcm.googleapis.com/x', due_at: 99, social: 0 }])
    s.close()
    openStore(d).close() // riaprirlo non rifa' nulla e non fallisce
    // account cancellato: mi piace e commenti fatti e ricevuti vanno via (e con la riga dell'utente, a cascata)
    const s2 = openStore(d)
    s2.addLike(1, U(1), 2); s2.addLike(2, U(2), 1); s2.addComment(1, U(1), 2, 'x'); s2.addComment(2, U(2), 1, 'y')
    s2.purgeSocial(2)
    assert.deepEqual(['likes', 'comments'].map((t) => (s2.db.prepare(`SELECT COUNT(*) AS n FROM ${t}`).get() as { n: number }).n), [0, 0])
    s2.addLike(1, U(1), 2); s2.addComment(2, U(2), 1, 'y')
    s2.db.prepare('DELETE FROM users WHERE id = 2').run()
    assert.deepEqual(['likes', 'comments'].map((t) => (s2.db.prepare(`SELECT COUNT(*) AS n FROM ${t}`).get() as { n: number }).n), [0, 0], 'a cascata')
    s2.close()
  } finally { rmSync(d, { recursive: true, force: true }) }
})

// ---- 9.7 condividere una scheda con un link ----------------------------------------------------------------------------

function sharedWorld(name: string) {
  const o = login(`${name}_o`), i = login(`${name}_i`), x = login(`${name}_x`)
  befriend(o, i) // non serve ad aprire il link: lo prova il test con `x`
  const item = (e: number, extra: object = {}) => ({ exercise: U(e), sets: 3, repsMin: 5, repsMax: 8, weight: 70, note: 'SENTINEL_NOTA', rest: 77, superset: 2, today: 'SENTINEL_OGGI', ...extra })
  const tpl = (n: number, name: string, items: object[], extra: object = {}) => ({ kind: 'template', uuid: U(n), data: { name, items, sortIndex: n, createdAt: iso(NOW - 9 * DAY), hidden: false, icon: '', program: '', weekday: -1, ...extra } })
  put(o, [
    { kind: 'exercise', uuid: U(1), data: exercise({ name: 'Panca', notes: 'SENTINEL_EXNOTE' }) },
    { kind: 'exercise', uuid: U(2), data: exercise({ name: 'SENTINEL_NASCOSTO', hidden: true, catalog: 'pec-deck' }) },
    { kind: 'exercise', uuid: U(3), data: exercise({ name: 'Mio attrezzo', catalog: '', custom: true, muscles: ['chest'], measure: 'reps' }) },
    { kind: 'exercise', uuid: U(4), data: exercise({ name: 'SENTINEL_ARCHIVIATO', isArchived: true, catalog: 'leg-extension' }) },
    { kind: 'exercise', uuid: U(5), data: exercise({ name: 'Lat', catalog: 'lat-pulldown' }) },
    { kind: 'program', uuid: U(90), data: { name: 'Scheda 3 giorni', sortIndex: 0, createdAt: iso(NOW - 9 * DAY), useDays: true } },
    tpl(81, 'Giorno A', [item(1), item(2), item(3), item(4)]),
    tpl(82, 'Mercoledi', [item(1)], { program: U(90), weekday: 2 }),
    tpl(83, 'Lunedi', [item(5), item(2), item(3)], { program: U(90), weekday: 0 }),
    tpl(84, 'Nascosto', [item(1)], { program: U(90), weekday: 4, hidden: true }),
    { kind: 'setting', uuid: 'sex', data: { value: 'f' } },
  ])
  put(i, [
    { kind: 'exercise', uuid: U(1), data: exercise({ name: 'La mia panca', catalog: 'bench-press-barbell' }) },
    { kind: 'exercise', uuid: U(9), data: exercise({ name: 'MIO ATTREZZO', catalog: '', custom: true }) },
  ])
  const create = async (who: Who, tipo: string, uuid: string) => json('/api/condivisioni', who.h, { body: { tipo, uuid } })
  return { o, i, x, create }
}
const planRows = (plan: any) => plan.days.map((d: any) => [d.name, d.rows.map((r: any) => `${r.name}:${r.sets}x${r.repsMin}-${r.repsMax}`)])

test('condivisione: il link si apre senza account e mostra solo il piano; token a caso, nel database solo l\'hash', async () => {
  const w = sharedWorld('sh1')
  const made = await w.create(w.o, 'template', U(81))
  assert.match(made.token, /^\d+\.[A-Za-z0-9_-]{43}$/)
  assert.equal(made.url, `http://x.test/scheda/${made.token}`)
  const secret = made.token.split('.')[1]
  const rows = app.store.db.prepare('SELECT * FROM shares WHERE user_id = ?').all(w.o.user.id) as Record<string, unknown>[]
  assert.equal(rows.length, 1)
  assert.ok(!JSON.stringify(rows).includes(secret), 'il token in chiaro non e\' nel database')
  assert.equal(rows[0].token_hash, createHash('sha256').update(secret).digest('hex'))
  // senza sessione, da chiunque
  const res = await call(`/api/c/${made.token}`, {})
  assert.equal(res.status, 200)
  const text = await res.text()
  const plan = JSON.parse(text)
  assert.deepEqual(planRows(plan), [['Giorno A', ['Panca:3x5-8', 'Mio attrezzo:3x5-8']]], 'né l\'esercizio nascosto né quello archiviato')
  assert.deepEqual(plan.days[0].rows[1], { catalog: '', name: 'Mio attrezzo', group: 'petto', measure: 'reps', muscles: ['chest'], sets: 3, repsMin: 5, repsMax: 8 })
  assert.deepEqual(Object.keys(plan).sort(), ['days', 'from', 'kind', 'name'])
  assert.equal(plan.from, 'SH1_O', 'solo il nome da mostrare')
  for (const bad of [...FORBIDDEN, w.o.user.email, w.o.user.sub, 'sh1_o', '"weight"', '"id"', '"username"']) assert.ok(!text.includes(bad), `il link pubblico contiene ${bad}`)
  // con sessione o senza, lo stesso; un altro utente (qualsiasi) lo apre
  assert.equal((await call(`/api/c/${made.token}`, w.x.h)).status, 200)
  // l'elenco dei miei link: niente token; gli altri non vedono i miei
  const mine = await json('/api/condivisioni', w.o.h)
  assert.deepEqual(mine.condivisioni.map((c: any) => [c.tipo, c.uuid, c.nome]), [['template', U(81), 'Giorno A']])
  assert.ok(!JSON.stringify(mine).includes(secret))
  assert.deepEqual((await json('/api/condivisioni', w.x.h)).condivisioni, [])
  // chi non e' il proprietario non crea link di schede altrui
  assert.equal((await call('/api/condivisioni', w.x.h, { body: { tipo: 'template', uuid: U(81) } })).status, 404)
  assert.equal((await call('/api/condivisioni', w.o.h, { body: { tipo: 'template', uuid: U(999) } })).status, 404)
  assert.equal((await call('/api/condivisioni', w.o.h, { body: { tipo: 'workout', uuid: U(81) } })).status, 400)
  assert.equal((await call('/api/condivisioni', {}, { body: { tipo: 'template', uuid: U(81) } })).status, 401)
  assert.equal((await call('/api/condivisioni', { cookie: w.o.h.cookie, 'sec-fetch-site': 'cross-site' }, { body: { tipo: 'template', uuid: U(81) } })).status, 401, 'come le altre rotte di scrittura')
})

test('condivisione di una scheda intera: giorni in ordine, il nascosto no; un giorno nascosto si condivide se lo scegli', async () => {
  const w = sharedWorld('sh2')
  const prog = await w.create(w.o, 'program', U(90))
  const plan = await json(`/api/c/${prog.token}`, {})
  assert.deepEqual([plan.kind, plan.name, plan.useDays], ['program', 'Scheda 3 giorni', true])
  assert.deepEqual(planRows(plan), [['Lunedi', ['Lat:3x5-8', 'Mio attrezzo:3x5-8']], ['Mercoledi', ['Panca:3x5-8']]])
  assert.deepEqual(plan.days.map((d: any) => d.weekday), [0, 2])
  const day = await w.create(w.o, 'template', U(84))
  assert.deepEqual(planRows(await json(`/api/c/${day.token}`, {})), [['Nascosto', ['Panca:3x5-8']]])
})

test('condivisione: revoca, link sbagliati e schede cancellate sono la stessa 404; al massimo 30 link', async () => {
  const w = sharedWorld('sh3')
  const a = await w.create(w.o, 'template', U(81)), b = await w.create(w.o, 'program', U(90))
  const answers = new Set<string>()
  const ask = async (token: string) => { const r = await call(`/api/c/${token}`, {}); answers.add(`${r.status} ${await r.text()}`) }
  const [id, secret] = a.token.split('.')
  await ask(`${id}.${'A'.repeat(43)}`) // id giusto, segreto sbagliato
  await ask(`${Number(id) + 1000}.${secret}`) // segreto giusto, id sbagliato
  await ask(`${id}.${secret}x`); await ask('non-un-token'); await ask(`${id}`); await ask('x'.repeat(500)); await ask(`${id}.${secret.slice(1)}`)
  // revoca: solo il proprietario
  assert.equal((await call(`/api/condivisioni/${a.id}`, w.x.h, { method: 'DELETE' })).status, 404)
  assert.equal((await call(`/api/c/${a.token}`, {})).status, 200)
  assert.equal((await call(`/api/condivisioni/${a.id}`, w.o.h, { method: 'DELETE' })).status, 200)
  await ask(a.token)
  assert.equal((await call(`/api/condivisioni/${a.id}`, w.o.h, { method: 'DELETE' })).status, 404, 'già revocato')
  // la scheda cancellata porta via il link (e la riga)
  assert.equal((await call(`/api/c/${b.token}`, {})).status, 200)
  put(w.o, [{ kind: 'program', uuid: U(90), data: null, deleted: true }])
  await ask(b.token)
  assert.equal((app.store.db.prepare('SELECT COUNT(*) AS n FROM shares WHERE user_id = ?').get(w.o.user.id) as { n: number }).n, 0)
  assert.deepEqual([...answers], ['404 {"error":"non trovato"}'], 'ogni link non valido risponde uguale')
  // il tetto: 30 link attivi
  const tpl = (await w.create(w.o, 'template', U(81)))
  assert.ok(tpl.token)
  for (let n = 1; n < 30; n++) assert.ok(app.store.createShare(w.o.user.id, 'template', U(81), 30))
  assert.equal((await call('/api/condivisioni', w.o.h, { body: { tipo: 'template', uuid: U(81) } })).status, 409)
  // l'account cancellato porta via anche i link
  app.store.purgeSocial(w.o.user.id)
  assert.equal((await call(`/api/c/${tpl.token}`, {})).status, 404)
})

test('condivisione: importare crea schede ed esercizi normali nel tuo account, riusando quelli che hai', async () => {
  const w = sharedWorld('sh4')
  const prog = await w.create(w.o, 'program', U(90))
  assert.equal((await call(`/api/c/${prog.token}/importa`, {}, { method: 'POST' })).status, 401, 'importare richiede un account')
  const r = await json(`/api/c/${prog.token}/importa`, w.x.h, { method: 'POST' })
  assert.equal(r.templates.length, 2)
  assert.deepEqual([typeof r.program, r.exercises], ['string', 3], 'Lat, Panca e Mio attrezzo non c\'erano')
  const docs = app.store.live(w.x.user.id)
  const progDoc = docs.find((d) => d.kind === 'program')!
  assert.equal((progDoc.data as any).name, 'Scheda 3 giorni')
  const tpls = docs.filter((d) => d.kind === 'template').map((d) => d.data as any).sort((a, b) => a.sortIndex - b.sortIndex)
  assert.deepEqual(tpls.map((t) => [t.name, t.program === progDoc.uuid, t.weekday, t.hidden]), [['Lunedi', true, 0, false], ['Mercoledi', true, 2, false]])
  for (const t of tpls) for (const it of t.items) assert.deepEqual([it.weight, 'rows' in it, 'note' in it, 'rest' in it, 'today' in it, 'superset' in it], [null, false, false, false, false, false])
  const exNames = docs.filter((d) => d.kind === 'exercise').map((d) => (d.data as any).name).sort()
  assert.ok(exNames.includes('Mio attrezzo'))
  assert.equal(exNames.length, 3)
  // si sincronizzano come ogni altro documento
  assert.ok(app.store.pull(w.x.user.id, 0).docs.some((d) => d.kind === 'template' && !d.deleted))
  // un utente che ha già gli esercizi: li riusa (per voce del catalogo, o per nome se personalizzati), non ne crea
  const single = await w.create(w.o, 'template', U(81))
  const r2 = await json(`/api/c/${single.token}/importa`, w.i.h, { method: 'POST' })
  assert.deepEqual([r2.program, r2.templates.length, r2.exercises], [null, 1, 0])
  const t = app.store.docsOfKind(w.i.user.id, 'template')[0].data
  assert.deepEqual(t.items.map((it) => it.exercise), [U(1), U(9)], 'la sua panca (stessa voce del catalogo) e il suo «MIO ATTREZZO» (stesso nome)')
  // un link revocato non si importa
  await call(`/api/condivisioni/${single.id}`, w.o.h, { method: 'DELETE' })
  assert.equal((await call(`/api/c/${single.token}/importa`, w.i.h, { method: 'POST' })).status, 404)
})

// ---- la prova di tutto: ogni risposta, per ogni tipo di utente, serializzata intera -------------------------------------

test('utente con tutto compilato: nessuna risposta, per nessuno, contiene un valore proibito', async () => {
  const w = world()
  const a = w.ann.user.id
  const viewers: [string, Record<string, string>][] = [['amico', w.ben.h], ['altro amico', w.eve.h], ['sconosciuto', w.cat.h], ['ex amico', w.dan.h], ['senza sessione', {}], ['proprietario', w.ann.h]]
  // un po' di vita sociale e i link, perche' ci sia di che serializzare
  await call(`${wkPath(w.ann, 200)}/mipiace`, w.ben.h, { method: 'POST' })
  await call(`${wkPath(w.ann, 200)}/commenti`, w.eve.h, { body: { testo: 'bella!' } })
  const tpl = await json('/api/condivisioni', w.ann.h, { body: { tipo: 'template', uuid: U(80) } })
  const progs = await json('/api/condivisioni', w.ann.h, { body: { tipo: 'template', uuid: U(80) } })
  assert.ok(tpl.token && progs.token)
  const gets = [
    '/api/feed', `/api/amici/${a}`, `/api/amici/${a}/allenamenti`, `/api/amici/${a}/profilo`,
    `/api/amici/${a}/allenamenti/${U(200)}`, `/api/amici/${a}/allenamenti/${U(201)}`, `/api/amici/${a}/allenamenti/${U(202)}`,
    ...[7, 30, 90, 365, 0].map((p) => `/api/amici/${a}/confronto?periodo=${p}`),
    '/api/lega', '/api/novita', '/api/classifiche', '/api/classifiche?periodo=30',
    '/api/classifica/bench-press-barbell', '/api/classifica/bench-press-barbell?periodo=7', '/api/classifica/pec-deck', '/api/classifica/lat-pulldown',
    '/api/notifiche', '/api/amici', `/api/c/${tpl.token}`,
  ]
  let checked = 0
  for (const [who, h] of viewers) {
    for (const path of gets) {
      const r = await call(path, h)
      const text = await r.text()
      assertClean(`${who} GET ${path}`, text)
      // chi non e' amico non riceve niente di ann (tranne il link pubblico)
      if ((who === 'sconosciuto' || who === 'ex amico') && path.includes(`/amici/${a}`)) assert.ok([403, 404].includes(r.status), `${who} ${path} -> ${r.status}`)
      if (who === 'senza sessione' && !path.startsWith('/api/c/')) assert.equal(r.status, 401, `${who} ${path}`)
      checked++
    }
  }
  assert.ok(checked > 100)
  // le risposte alle scritture
  for (const [who, h] of viewers.slice(0, 2)) {
    for (const [path, body] of [[`${wkPath(w.ann, 200)}/mipiace`, undefined], [`${wkPath(w.ann, 200)}/commenti`, { testo: 'ok' }]] as const) {
      const r = await call(path, h, body ? { body } : { method: 'POST' })
      assertClean(`${who} POST ${path}`, await r.text())
    }
  }
  // e il piano importato da un link: documenti nuovi di chi importa, senza niente di ann oltre il piano
  const imp = await call(`/api/c/${tpl.token}/importa`, w.cat.h, { method: 'POST' })
  assertClean('importa', await imp.text())
  const imported = JSON.stringify(app.store.live(w.cat.user.id))
  for (const bad of ['SENTINEL', '"note"', '"rest"', '"today"', '"superset"', '"rows"']) assert.ok(!imported.includes(bad), `documenti importati: ${bad}`)
  // l'esercizio nascosto e le foto non passano mai da un amico, nemmeno nell'elenco dei documenti dell'amico (non esiste una rotta)
  for (const sha of [w.PROG, w.EXP]) for (const [, h] of viewers.slice(0, 4)) {
    for (const n of [200, 201, 202]) assert.notEqual((await call(`${wkPath(w.ann, n)}/foto/${sha}`, h)).status, 200)
  }
  assert.equal((await call(`/api/foto/${w.PROG}`, w.ben.h)).status, 404, 'la rotta delle foto di sempre: solo del proprietario')
})

test('link pubblico: al massimo 60 richieste al minuto per indirizzo', async () => {
  const w = sharedWorld('sh5')
  const made = await w.create(w.o, 'template', U(81))
  const out: number[] = []
  for (let i = 0; i < 70; i++) out.push((await call(`/api/c/${made.token}`, {})).status)
  assert.ok(out.includes(429), 'prima o poi 429')
  assert.ok(out.filter((s) => s === 200).length <= 60)
  assert.equal(out.slice(-1)[0], 429)
})
