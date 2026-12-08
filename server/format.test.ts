// Campi della fase 0 (serie previste, tipo di serie, misura...) e client vecchi: cosa tiene il server quando non li vede.
import { test, before, after } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { openStore, type Store, type WireDoc } from './store.ts'
import { summarize } from './summary.ts'

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const T0 = 1_800_000_000_000
let dir: string, store: Store, uid: number

before(() => {
  dir = mkdtempSync(join(tmpdir(), 'peak-formato-'))
  store = openStore(dir)
  uid = store.upsertUser('f1', 'f1@x.it', 'f1', 'F1').id
})
after(() => { store.close(); rmSync(dir, { recursive: true, force: true }) })

const doc = (kind: string, uuid: string, data: unknown, m: number, deleted = false) => ({ kind, uuid, data, m, deleted }) as WireDoc
/** `formato`: 2 = iPhone (campi della fase 0), 3 = web; assente = vecchio. */
const send = (docs: WireDoc[], formato?: unknown, now = T0 + 10_000_000) => store.push(uid, docs, now, formato)
const stored = (kind: string, uuid: string) => {
  const d = store.pull(uid, 0).docs.find((x) => x.kind === kind && x.uuid === uuid)!
  return { data: d.data as Record<string, any> | null, m: d.m, deleted: d.deleted }
}

const ex = { name: 'Trazioni', muscleGroup: 'schiena', incrementStep: 2.5, createdAt: '2026-01-01T00:00:00Z' }
const set = { workout: U(1), exercise: U(2), weight: 10, reps: 8, order: 0, createdAt: '2026-01-01T10:00:00Z' }
const row = (n: number, extra: object = {}) => ({ id: U(500 + n), type: 'normal', weight: 60, repsMin: 8, repsMax: 10, ...extra })
const item = (n: number, extra: object = {}) => ({ exercise: U(n), sets: 2, repsMin: 8, repsMax: 10, weight: 60, ...extra })
const plus = (n: number) => ({ ...item(n), rows: [row(n * 10 + 1), row(n * 10 + 2)], rest: 0, note: 'piano', superset: 2 })

test('un client nuovo scrive i campi nuovi, e senza il campo li cancella', () => {
  send([doc('set', U(10), { ...set, type: 'drop', seconds: 45, distance: 100.5 }, T0)], 2)
  assert.deepEqual(['type', 'seconds', 'distance'].map((k) => stored('set', U(10)).data![k]), ['drop', 45, 100.5])
  send([doc('set', U(10), set, T0 + 1)], 2)
  for (const k of ['type', 'seconds', 'distance']) assert.ok(!(k in stored('set', U(10)).data!), k)
  send([doc('exercise', U(11), { ...ex, measure: 'duration' }, T0)], 2)
  assert.equal(stored('exercise', U(11)).data!.measure, 'duration')
  send([doc('exercise', U(11), ex, T0 + 1)], 2)
  assert.ok(!('measure' in stored('exercise', U(11)).data!))
  send([doc('exercise', U(13), { ...ex, equipment: 'band' }, T0)], 3)
  assert.equal(stored('exercise', U(13)).data!.equipment, 'band')
  send([doc('exercise', U(13), ex, T0 + 1)], 3)
  assert.ok(!('equipment' in stored('exercise', U(13)).data!))
  send([doc('template', U(12), { name: 'A', items: [plus(1)], createdAt: ex.createdAt }, T0)], 2)
  send([doc('template', U(12), { name: 'A', items: [item(1)], createdAt: ex.createdAt }, T0 + 1)], 2)
  assert.deepEqual(stored('template', U(12)).data!.items, [item(1)], 'campo assente = valore di base: righe, recupero, nota, superset spariscono')
})

test('un client vecchio che rimanda una serie o un esercizio non cancella i campi nuovi', () => {
  send([doc('set', U(20), { ...set, type: 'failure', seconds: 30, distance: 5 }, T0)], 2)
  send([doc('set', U(20), { ...set, reps: 9 }, T0 + 1)])
  assert.deepEqual(stored('set', U(20)).data, { ...set, reps: 9, rpe: null, isWarmup: false, noRecord: false, singleArm: false, createdAt: set.createdAt, type: 'failure', seconds: 30, distance: 5 })
  send([doc('exercise', U(21), { ...ex, measure: 'assisted' }, T0)], 2)
  send([doc('exercise', U(21), { ...ex, name: 'Trazioni 2' }, T0 + 1)])
  assert.deepEqual([stored('exercise', U(21)).data!.name, stored('exercise', U(21)).data!.measure], ['Trazioni 2', 'assisted'])
  send([doc('exercise', U(22), { ...ex, equipment: 'cable' }, T0)], 3)
  send([doc('exercise', U(22), { ...ex, name: 'Trazioni 3' }, T0 + 1)], 2)
  assert.deepEqual([stored('exercise', U(22)).data!.name, stored('exercise', U(22)).data!.equipment], ['Trazioni 3', 'cable'])
})

test('formato non fidato: conta solo un intero >= 2', () => {
  send([doc('set', U(30), { ...set, type: 'drop' }, T0)], 2)
  let m = T0
  for (const bad of [undefined, null, 1, 0, -3, 2.5, '2', true, [2], { a: 2 }, NaN]) {
    send([doc('set', U(30), set, ++m)], bad)
    assert.equal(stored('set', U(30)).data!.type, 'drop', `formato ${JSON.stringify(bad)} non è un client nuovo`)
  }
  for (const good of [2, 3, 99]) {
    send([doc('set', U(30), { ...set, type: 'drop' }, ++m)], 2)
    send([doc('set', U(30), set, ++m)], good)
    assert.ok(!('type' in stored('set', U(30)).data!), `formato ${good}`)
  }
})

test('scheda e piano, client vecchio: recupero, nota, superset e serie previste restano se l\'obiettivo non cambia', () => {
  for (const [kind, field, base] of [['template', 'items', { name: 'A', createdAt: ex.createdAt }], ['workout', 'plan', { date: '2026-01-01T10:00:00Z' }]] as const) {
    const id = U(kind === 'template' ? 40 : 41)
    send([doc(kind, id, { ...base, [field]: [plus(1), plus(2)] }, T0)], 2)
    // l'iPhone vecchio rimanda la scheda com'è, con il nome cambiato
    send([doc(kind, id, { ...base, ...(kind === 'template' ? { name: 'B' } : { note: 'x' }), [field]: [item(1), item(2)] }, T0 + 1)])
    assert.deepEqual(stored(kind, id).data![field], [plus(1), plus(2)], kind)
  }
})

test('scheda, client vecchio che cambia l\'obiettivo: le serie previste cadono, recupero, nota e superset restano', () => {
  send([doc('template', U(42), { name: 'A', items: [plus(1)], createdAt: ex.createdAt }, T0)], 2)
  send([doc('template', U(42), { name: 'A', items: [item(1, { sets: 3 })], createdAt: ex.createdAt }, T0 + 1)])
  assert.deepEqual(stored('template', U(42)).data!.items, [{ ...item(1, { sets: 3 }), rest: 0, note: 'piano', superset: 2 }])
  for (const change of [{ repsMin: 6 }, { repsMax: 12 }, { weight: 62.5 }, { weight: null }]) {
    send([doc('template', U(43), { name: 'A', items: [plus(1)], createdAt: ex.createdAt }, T0)], 2)
    send([doc('template', U(43), { name: 'A', items: [item(1, change)], createdAt: ex.createdAt }, T0 + 1)])
    assert.ok(!('rows' in stored('template', U(43)).data!.items[0]), JSON.stringify(change))
    assert.equal(stored('template', U(43)).data!.items[0].note, 'piano')
  }
})

test('scheda, client vecchio che riordina o toglie rows: i campi seguono l\'esercizio, non la posizione', () => {
  const a = plus(1), b = { ...plus(2), note: 'due', superset: 5, rest: 30 }, c = plus(3)
  send([doc('template', U(44), { name: 'A', items: [a, b, c], createdAt: ex.createdAt }, T0)], 2)
  send([doc('template', U(44), { name: 'A', items: [item(3), item(1), item(2)], createdAt: ex.createdAt }, T0 + 1)])
  assert.deepEqual(stored('template', U(44)).data!.items, [c, a, b], 'riordinate')
  send([doc('template', U(44), { name: 'A', items: [item(2), item(3)], createdAt: ex.createdAt }, T0 + 2)])
  assert.deepEqual(stored('template', U(44)).data!.items, [b, c], 'tolta la prima')
  send([doc('template', U(44), { name: 'A', items: [item(4), item(2)], createdAt: ex.createdAt }, T0 + 3)])
  assert.deepEqual(stored('template', U(44)).data!.items, [item(4), b], 'una riga nuova non eredita nulla')
})

test('scheda, client vecchio: lo stesso esercizio due volte si abbina n-esima con n-esima', () => {
  const first = { ...item(1), note: 'prima', superset: 1 }, second = { ...item(1), note: 'seconda', rest: 15 }
  send([doc('template', U(45), { name: 'A', items: [first, second], createdAt: ex.createdAt }, T0)], 2)
  send([doc('template', U(45), { name: 'A', items: [item(1), item(1)], createdAt: ex.createdAt }, T0 + 1)])
  assert.deepEqual(stored('template', U(45)).data!.items, [first, second])
})

test('scheda, client vecchio che manda un campo nuovo di suo: vale quello che manda', () => {
  send([doc('template', U(46), { name: 'A', items: [plus(1)], createdAt: ex.createdAt }, T0)], 2)
  send([doc('template', U(46), { name: 'A', items: [item(1, { note: 'nuova', rest: 10 })], createdAt: ex.createdAt }, T0 + 1)])
  const out = stored('template', U(46)).data!.items[0]
  assert.deepEqual([out.note, out.rest, out.superset, out.rows?.length], ['nuova', 10, 2, 2])
})

test('client nuovo: gli elementi assenti si cancellano anche in una scheda con altro invariato', () => {
  send([doc('template', U(47), { name: 'A', items: [plus(1)], createdAt: ex.createdAt }, T0)], 2)
  send([doc('template', U(47), { name: 'A', items: [{ ...plus(1), note: undefined, superset: undefined, rest: undefined, rows: undefined }], createdAt: ex.createdAt }, T0 + 1)], 2)
  assert.deepEqual(stored('template', U(47)).data!.items, [item(1)])
})

test('fase 1, client vecchio: la nota di oggi e il timer spento di un macchinario non spariscono', () => {
  const tdy = (n: number) => ({ ...plus(n), today: 'oggi seggiolino 4' })
  send([doc('workout', U(70), { date: '2026-01-01T10:00:00Z', plan: [tdy(1), tdy(2)] }, T0)], 2)
  send([doc('workout', U(70), { date: '2026-01-01T10:00:00Z', note: 'x', plan: [item(2), item(1)] }, T0 + 1)])
  assert.deepEqual(stored('workout', U(70)).data!.plan, [tdy(2), tdy(1)], 'la nota segue l\'esercizio')
  send([doc('exercise', U(71), { ...ex, restOff: true, unit: 'lb' }, T0)], 3)
  send([doc('exercise', U(71), { ...ex, name: 'Trazioni 2' }, T0 + 1)])
  assert.deepEqual([stored('exercise', U(71)).data!.name, stored('exercise', U(71)).data!.restOff, stored('exercise', U(71)).data!.unit], ['Trazioni 2', true, 'lb'])
  // un client nuovo che la toglie la toglie davvero
  send([doc('exercise', U(71), ex, T0 + 2)], 3)
  assert.ok(!('restOff' in stored('exercise', U(71)).data!) && !('unit' in stored('exercise', U(71)).data!))
  send([doc('workout', U(70), { date: '2026-01-01T10:00:00Z', plan: [plus(1)] }, T0 + 2)], 2)
  assert.ok(!('today' in stored('workout', U(70)).data!.plan[0]))
})

test('fase 1, client vecchio: le pause di un allenamento non spariscono; un client nuovo che riprende le toglie', () => {
  const pausa = { date: '2026-01-01T10:00:00Z', paused: 300, pausedAt: '2026-01-01T10:30:00Z' }
  send([doc('workout', U(72), pausa, T0)], 3)
  send([doc('workout', U(72), { date: '2026-01-01T10:00:00Z', note: 'x' }, T0 + 1)], 2)
  assert.deepEqual([stored('workout', U(72)).data!.paused, stored('workout', U(72)).data!.pausedAt, stored('workout', U(72)).data!.note], [300, '2026-01-01T10:30:00Z', 'x'])
  send([doc('workout', U(72), { date: '2026-01-01T10:00:00Z', paused: 900 }, T0 + 2)], 3)
  assert.deepEqual([stored('workout', U(72)).data!.paused, 'pausedAt' in stored('workout', U(72)).data!], [900, false])
})

test('documento cancellato: non c\'è niente da tenere', () => {
  send([doc('set', U(50), { ...set, type: 'drop' }, T0)], 2)
  send([doc('set', U(50), null, T0 + 1, true)])
  send([doc('set', U(50), set, T0 + 2)])
  assert.ok(!('type' in stored('set', U(50)).data!))
})

test('una serie viva sopra una cancellazione con m più nuova: vince, e un secondo dispositivo la riceve', () => {
  // spuntare una serie prevista crea la serie con l'uuid della riga, toglierla la cancella, spuntarla di nuovo la ricrea
  send([doc('set', U(60), { ...set, type: 'drop' }, T0)], 2)
  send([doc('set', U(60), null, T0 + 100, true)], 2)
  const cursore = store.rev
  assert.equal(stored('set', U(60)).deleted, true)
  const r = send([doc('set', U(60), { ...set, reps: 12, seconds: 30 }, T0 + 200)], 2)
  assert.deepEqual([r.rejected.length, r.dropped.length], [0, 0])
  const second = store.pull(uid, cursore).docs.filter((d) => d.uuid === U(60))
  assert.equal(second.length, 1)
  assert.equal(second[0].deleted, false)
  assert.deepEqual([(second[0].data as any).reps, (second[0].data as any).seconds, second[0].m], [12, 30, T0 + 200])
  // la stessa serie ricreata con una m più vecchia della cancellazione perde
  send([doc('set', U(60), null, T0 + 300, true)], 2)
  const late = send([doc('set', U(60), set, T0 + 250)], 2)
  assert.equal(late.rejected.length, 1)
  assert.equal(stored('set', U(60)).deleted, true)
})

test('live: i documenti vivi portano i campi nuovi', () => {
  send([doc('exercise', U(70), { ...ex, measure: 'durationWeight' }, T0)], 2)
  assert.equal((store.live(uid).find((d) => d.uuid === U(70))!.data as { measure?: string }).measure, 'durationWeight')
})

test('riepilogo yG: la durata dell\'ultimo allenamento toglie le pause', () => {
  const live = (kind: string, uuid: string, data: object) => ({ kind, uuid, data }) as never
  const w = { date: '2026-10-01T10:00:00Z', endedAt: '2026-10-01T11:00:00Z', note: '', name: 'A', focus: '', template: '', plan: [] }
  assert.equal(summarize([live('workout', U(82), w)], Date.parse('2026-10-02T10:00:00Z')).lastWorkout!.durationSec, 3600)
  assert.equal(summarize([live('workout', U(82), { ...w, paused: 600 })], Date.parse('2026-10-02T10:00:00Z')).lastWorkout!.durationSec, 3000)
})

test('riepilogo yG: i record seguono il tipo di misura dell\'esercizio', () => {
  const t = Date.parse('2026-10-01T10:00:00Z')
  const live = (kind: string, uuid: string, data: object) => ({ kind, uuid, data }) as never
  const docs = [
    live('exercise', U(80), { ...ex, name: 'Plank', measure: 'duration' }),
    live('workout', U(81), { date: '2026-10-01T10:00:00Z', endedAt: '2026-10-01T11:00:00Z', note: '', name: 'A', focus: '', template: '', plan: [] }),
    ...[30, 60, 45].map((sec, i) => live('set', U(90 + i), { workout: U(81), exercise: U(80), weight: 0, reps: 0, rpe: null, isWarmup: false, order: i, createdAt: new Date(t + i * 60_000).toISOString().replace('.000Z', 'Z'), noRecord: false, singleArm: false, seconds: sec })),
  ]
  const s = summarize(docs, t + 3600_000)
  assert.equal(s.last30Days.records, 2, '30 s e 60 s sono record, 45 s no')
})

test('formato per campo: l\'iPhone (2) non cancella i campi del 3, il web (3) sì, e senza formato valgono le regole di prima', () => {
  const sha = 'a'.repeat(64)
  const wk = { date: '2026-01-01T10:00:00Z', endedAt: '2026-01-01T11:00:00Z', note: '', name: 'Push', focus: '' }
  const full = { ...wk, photos: [sha], visibility: 'friends', paused: 300, pausedAt: '2026-01-01T10:30:00Z' }
  const keys = ['photos', 'visibility', 'paused', 'pausedAt']
  const got = (id: string) => keys.map((k) => stored('workout', id).data![k])
  // formato 2: l'iPhone rimanda l'allenamento senza foto, visibilità e pause
  send([doc('workout', U(40), full, T0)], 3)
  send([doc('workout', U(40), { ...wk, name: 'Push 2' }, T0 + 1)], 2)
  assert.equal(stored('workout', U(40)).data!.name, 'Push 2')
  assert.deepEqual(got(U(40)), [[sha], 'friends', 300, '2026-01-01T10:30:00Z'])
  // formato 3: assente = privato, senza foto né pause
  send([doc('workout', U(40), wk, T0 + 2)], 3)
  assert.deepEqual(got(U(40)), [undefined, undefined, undefined, undefined], 'client 3: i campi del 3 si cancellano')
  // formato 1 (o mancante): tiene anche quelli della fase 0, come prima
  send([doc('workout', U(141), { ...full, plan: [plus(1)] }, T0)], 3)
  for (const old of [undefined, 1]) {
    send([doc('workout', U(141), { ...wk, plan: [item(1)] }, T0 + 1 + (old ?? 0))], old)
    assert.deepEqual(got(U(141)), [[sha], 'friends', 300, '2026-01-01T10:30:00Z'], `formato ${old}`)
    assert.deepEqual(stored('workout', U(141)).data!.plan, [plus(1)], `formato ${old}: anche le righe`)
  }
  // un campo del 3 che il client manda di suo vale quello che manda
  send([doc('workout', U(141), { ...wk, visibility: 'friends', plan: [] }, T0 + 5)], 2)
  assert.equal(stored('workout', U(141)).data!.visibility, 'friends')
})

test('tipi per format: una misura arriva (pull e rifiutati) solo a chi ha formato >= 2', () => {
  const meas = { date: '2026-01-01T00:00:00Z', waist: 80 }
  send([doc('measurement', U(110), meas, T0 + 100)], 2)
  const has = (formato?: unknown) => store.pull(uid, 0, formato).docs.some((d) => d.kind === 'measurement')
  assert.deepEqual([has(), has(1), has('2'), has(2), has(3)], [false, false, false, true, true])
  assert.equal(send([doc('measurement', U(110), meas, T0)], 2).rejected.length, 1)
  assert.equal(send([doc('measurement', U(110), meas, T0)], 1).rejected.length, 0, 'il client che non lo conosce non lo riceve nemmeno nel rifiutato')
})
