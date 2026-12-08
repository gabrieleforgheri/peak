import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { openStore } from './store.ts'
import { exportBackup, parseBackup, planImport, serializeBackup, type BackupFile } from './backup.ts'

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xdb, 1, 2, 3, 4]).toString('base64')

/** Un backup come lo scrive l'app 1.x: record automatici inclusi, uuid maiuscoli, date a secondi. */
function sample(): BackupFile {
  return {
    version: 1, exportedAt: '2026-10-07T16:54:28Z',
    exercises: [
      { uuid: U(1), name: 'Chest Press', muscleGroup: 'petto', notes: '', incrementStep: 5, sortIndex: 0, isArchived: false, createdAt: '2026-09-01T08:00:00Z', photo: JPEG, photoOffset: 0.5, isUnilateral: true, restSeconds: 90, glyph: 'pecDeck',
        records: [
          { uuid: U(101), date: '2026-09-02T09:00:00Z', weight: 50, reps: 5, isEstimated: false, note: '' },
          { uuid: U(201), date: '2026-09-10T10:00:00Z', weight: 60, reps: 5, isEstimated: true, note: 'Da allenamento' },
        ] },
      { uuid: U(2), name: 'Lat Machine', muscleGroup: 'schiena', notes: 'n', incrementStep: 2.5, sortIndex: 1, isArchived: true, createdAt: '2026-09-01T08:00:00Z', records: [
        { uuid: U(202), date: '2026-09-15T10:00:00Z', weight: 99, reps: 9, isEstimated: true, note: 'Da allenamento' }, // orfano: nessuna serie
      ] },
    ],
    workouts: [
      { uuid: U(10), date: '2026-09-10T09:30:00Z', endedAt: '2026-09-10T10:30:00Z', note: 'ok', focus: 'petto', name: 'Push', sets: [
        { uuid: U(201), exerciseUUID: U(1), weight: 60, reps: 5, isWarmup: false, order: 0, createdAt: '2026-09-10T10:00:00Z', isPersonalRecord: true },
        { uuid: U(202 + 1000), exerciseUUID: U(1), weight: 20, reps: 10, isWarmup: true, order: 1, createdAt: '2026-09-10T10:05:00Z', isPersonalRecord: false },
        { uuid: U(204), weight: 30, reps: 8, isWarmup: false, order: 2, createdAt: '2026-09-10T10:06:00Z', isPersonalRecord: false },
      ] },
    ],
    bodyWeights: [{ uuid: U(300), date: '2026-09-11T07:00:00Z', weight: 78.4, fromHealth: false }],
  }
}

const store = () => { const dir = mkdtempSync(join(tmpdir(), 'peak-')); const s = openStore(dir); return { s, done: () => { s.close(); rmSync(dir, { recursive: true }) } } }
const parse = (raw: unknown) => { const r = parseBackup(raw); assert.ok('file' in r, JSON.stringify(r)); return r.file }
const photoOf = (s: ReturnType<typeof openStore>, uid: number) => (sha: string) => s.getPhoto(uid, sha)

test('import → export: stessi dati, record automatici rigenerati dalle serie', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('sub-1', 'a@b.it', 'a', 'A').id
    const plan = planImport(parse(sample()), [], 'sostituisci')
    s.applyPlan(uid, plan)
    assert.deepEqual(plan.conteggi, { esercizi: 2, allenamenti: 1, serie: 3, record: 1, pesate: 1, schede: 0, misure: 0 })
    assert.equal(plan.orfani, 1, 'il record automatico senza serie è scartato e contato')
    const out = exportBackup(s.live(uid), photoOf(s, uid), Date.parse('2026-10-14T12:00:00Z'))
    const ex = out.exercises[0]
    assert.equal(ex.photo, JPEG)
    assert.equal(ex.glyph, 'pecDeck'); assert.equal(ex.photoOffset, 0.5); assert.equal(ex.isUnilateral, true); assert.equal(ex.restSeconds, 90)
    assert.deepEqual(ex.records.map((r) => [r.uuid, r.isEstimated, r.weight]), [[U(101), false, 50], [U(201), true, 60]])
    assert.equal(out.exercises[1].records.length, 0)
    const sets = out.workouts[0].sets
    assert.deepEqual(sets.map((x) => x.isPersonalRecord), [true, false, false])
    assert.equal(sets[2].exerciseUUID, undefined, 'la serie senza esercizio resta senza')
    assert.equal(out.workouts[0].endedAt, '2026-09-10T10:30:00Z')
    assert.equal(out.bodyWeights?.length, 1)
    assert.equal(out.exportedAt, '2026-10-14T12:00:00Z')
    // senza chiavi inutili: l'app le legge come opzionali
    const text = serializeBackup(out)
    assert.ok(!text.includes('null'))
    assert.ok(!/\.\d{3}Z/.test(text), 'nessun millisecondo')
    assert.ok(!('glyph' in out.exercises[1]) && !('photo' in out.exercises[1]) && !('isUnilateral' in out.exercises[1]))
    // il file esportato si reimporta identico
    const again = planImport(parse(JSON.parse(text)), [], 'sostituisci')
    assert.equal(again.orfani, 0)
    assert.deepEqual(again.conteggi, plan.conteggi)
  } finally { done() }
})

test('backup vecchi senza i campi opzionali, date con millisecondi, uuid minuscoli', () => {
  const raw = JSON.parse(JSON.stringify(sample()))
  delete raw.bodyWeights
  for (const w of raw.workouts) { delete w.focus; delete w.name }
  for (const e of raw.exercises) { delete e.photo; delete e.glyph; delete e.photoOffset; delete e.isUnilateral; delete e.restSeconds }
  raw.exercises[0].createdAt = '2026-09-01T08:00:00.123Z'
  raw.exercises[0].uuid = raw.exercises[0].uuid.toLowerCase()
  raw.exercises[1].name = 'Pressa di casa'
  const f = parse(raw)
  assert.equal(f.exercises[0].createdAt, '2026-09-01T08:00:00Z')
  assert.equal(f.exercises[0].uuid, U(1))
  const plan = planImport(f, [], 'sostituisci')
  assert.equal(plan.conteggi.pesate, 0)
  assert.equal(plan.conteggi.allenamenti, 1)
  // collegato al catalogo per nome, oppure personalizzato con l'icona che il nome gli dava
  const ex = plan.put.filter((p) => p.kind === 'exercise').map((p) => p.data as { catalog: string; glyph: string })
  assert.deepEqual(ex.map((e) => [e.catalog, e.glyph]), [['chest-press-machine', ''], ['', 'legPress']])
})

test('schede e piano dell\'allenamento: round-trip, unione per nome, backup vecchi senza schede', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('s', 'a@b.it', 'a', 'A').id
    const f = sample()
    f.templates = [{ uuid: U(400), name: 'Push 1', sortIndex: 0, createdAt: '2026-09-20T08:00:00Z', items: [
      { exerciseUUID: U(1), sets: 4, repsMin: 8, repsMax: 10, weight: 60 },
      { exerciseUUID: U(2), sets: 3, repsMin: 10, repsMax: 12 },
      { exerciseUUID: U(999), sets: 3, repsMin: 10, repsMax: 12 }, // macchinario che non c'è: la riga sparisce
    ] }]
    f.programs = [{ uuid: U(500), name: 'Push Pull Legs', sortIndex: 0, createdAt: '2026-09-20T08:00:00Z', useDays: true }]
    f.templates[0].programID = U(500); f.templates[0].weekday = 2
    f.workouts[0].template = U(400)
    f.workouts[0].plan = [{ exerciseUUID: U(1), sets: 4, repsMin: 8, repsMax: 10, weight: 60 }]
    const plan = planImport(parse(f), [], 'sostituisci')
    assert.equal(plan.conteggi.schede, 1)
    s.applyPlan(uid, plan)
    const out = exportBackup(s.live(uid), photoOf(s, uid))
    assert.deepEqual(out.templates?.[0].items, [
      { exerciseUUID: U(1), sets: 4, repsMin: 8, repsMax: 10, weight: 60 },
      { exerciseUUID: U(2), sets: 3, repsMin: 10, repsMax: 12 },
    ])
    assert.deepEqual([out.programs?.[0].name, out.programs?.[0].useDays, out.templates?.[0].programID, out.templates?.[0].weekday], ['Push Pull Legs', true, U(500), 2])
    assert.equal(out.workouts[0].template, U(400))
    assert.equal(out.workouts[0].plan?.length, 1)
    const text = serializeBackup(out)
    assert.equal(planImport(parse(JSON.parse(text)), [], 'sostituisci').conteggi.schede, 1)
    // unione: la scheda già presente non si duplica
    assert.equal(planImport(parse(JSON.parse(text)), s.live(uid), 'unisci').conteggi.schede, 0)
    // un file vecchio, senza schede né piano, si legge come prima
    const old = JSON.parse(JSON.stringify(sample())); assert.equal(parse(old).templates?.length, 0)
    assert.equal(parse(old).workouts[0].plan, undefined)
  } finally { done() }
})

test('file non valido o di una versione più nuova', () => {
  assert.deepEqual(parseBackup({ foo: 1 }), { error: 'invalido' })
  assert.deepEqual(parseBackup('x'), { error: 'invalido' })
  assert.deepEqual(parseBackup({ version: 2, exercises: [], workouts: [] }), { error: 'versione', version: 2 })
  const bad = sample(); bad.exercises[0].uuid = 'non-un-uuid'
  assert.deepEqual(parseBackup(bad), { error: 'invalido' })
})

test('unisci due volte non duplica nulla; sostituisci azzera', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('s', 'a@b.it', 'a', 'A').id
    s.applyPlan(uid, planImport(parse(sample()), [], 'unisci'))
    const n = s.live(uid).length
    const second = planImport(parse(sample()), s.live(uid), 'unisci')
    assert.equal(second.put.length, 0)
    s.applyPlan(uid, second)
    assert.equal(s.live(uid).length, n)
    // sostituisci con un file piccolo: il resto sparisce (tombstone), le impostazioni restano
    s.setSetting(uid, 'unit', 'lb')
    const small = sample(); small.exercises = [small.exercises[1]]; small.workouts = []; small.bodyWeights = []
    s.applyPlan(uid, planImport(parse(small), s.live(uid), 'sostituisci'))
    const live = s.live(uid)
    assert.deepEqual(live.map((d) => d.kind).sort(), ['exercise', 'setting'])
  } finally { done() }
})

test('unisci: stesso nome ma uuid diverso → un solo macchinario, serie e foto riportate', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('s', 'a@b.it', 'a', 'A').id
    // il catalogo del web: "Chest Press" con un altro uuid, senza foto
    s.applyPlan(uid, { photos: new Map(), del: [], put: [{ kind: 'exercise', uuid: U(900), data: {
      name: 'chest press ', muscleGroup: 'petto', notes: '', incrementStep: 5, sortIndex: 0, isArchived: false,
      createdAt: '2026-01-01T00:00:00Z', glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 0,
      catalog: '', hidden: false, custom: false, muscles: [], view: '', barWeight: 0, weightDisplay: 'absolute', plateLoaded: false, perSide: false } }] })
    const plan = planImport(parse(sample()), s.live(uid), 'unisci')
    s.applyPlan(uid, plan)
    const d = s.live(uid)
    assert.equal(d.filter((x) => x.kind === 'exercise').length, 2, 'Chest Press unito, Lat Machine nuovo')
    assert.ok(!d.some((x) => x.kind === 'exercise' && x.uuid === U(1)))
    const sets = d.filter((x) => x.kind === 'set')
    assert.deepEqual(sets.map((x) => (x.data as { exercise: string | null }).exercise).sort(), [null, U(900), U(900)].sort())
    const merged = d.find((x) => x.uuid === U(900))!.data as { photo: string }
    assert.match(merged.photo, /^[0-9a-f]{64}$/, 'la foto del file è copiata sull\'esistente')
    assert.ok(s.getPhoto(uid, merged.photo))
    assert.equal(d.filter((x) => x.kind === 'record').length, 1, 'il massimale manuale è riportato')
    // seconda unione: niente doppioni nemmeno senza uuid in comune per i massimali
    const again = planImport(parse(sample()), s.live(uid), 'unisci')
    assert.equal(again.put.filter((p) => p.kind === 'record').length, 0)
  } finally { done() }
})

test('l\'allenamento eliminato non lascia record; il record automatico segue le serie', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('s', 'a@b.it', 'a', 'A').id
    s.applyPlan(uid, planImport(parse(sample()), [], 'sostituisci'))
    s.push(uid, [{ kind: 'workout', uuid: U(10), data: null, m: Date.now() + 1000, deleted: true }])
    const out = exportBackup(s.live(uid), () => null)
    assert.equal(out.workouts.length, 0)
    assert.ok(out.exercises.every((e) => e.records.every((r) => !r.isEstimated)), 'nessun record automatico senza serie')
  } finally { done() }
})

test('figura dei muscoli: il macchinario personalizzato la tiene nel backup', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('sub-m', 'm@b.it', 'm', 'M').id
    const file = sample()
    file.exercises[1].muscles = ['deltoids']
    file.exercises[1].view = 'back'
    s.applyPlan(uid, planImport(parse(file), [], 'sostituisci'))
    const out = exportBackup(s.live(uid), photoOf(s, uid), Date.parse('2026-10-14T12:00:00Z'))
    const lat = out.exercises.find((e) => e.name === 'Lat Machine')!
    assert.deepEqual(lat.muscles, ['deltoids'])
    assert.equal(lat.view, 'back')
    assert.equal(out.exercises.find((e) => e.name === 'Chest Press')!.muscles, undefined, 'nessun muscolo: niente campo')
  } finally { done() }
})

test('un macchinario personalizzato non si ricollega al catalogo per nome; nel catalogo sì', () => {
  const f = sample()
  f.exercises = [
    { ...f.exercises[0], name: 'Leg Press', isCustom: true, records: [] },
    { ...f.exercises[1], name: 'Leg Press', records: [] },
  ]
  f.workouts = []
  const [custom, linked] = planImport(parse(f), [], 'sostituisci').put.filter((p) => p.kind === 'exercise').map((p) => p.data as { catalog: string; custom: boolean })
  assert.equal(custom.catalog, '')
  assert.equal(custom.custom, true)
  assert.notEqual(linked.catalog, '', 'senza isCustom un backup vecchio si ricollega per nome')
})

test('sostituisci: valori fuori scala e testi lunghi si riportano nei limiti, nessun documento scartato', () => {
  const f = sample()
  f.exercises[0].name = 'N'.repeat(200); f.exercises[0].notes = 'n'.repeat(5000); f.exercises[0].incrementStep = 0; f.exercises[0].restSeconds = 99999
  f.exercises[0].records[0].weight = 5000; f.exercises[0].records[0].reps = 5000
  f.workouts[0].note = 'x'.repeat(3000); f.workouts[0].name = 'y'.repeat(300); f.workouts[0].focus = 'boh'
  f.workouts[0].sets[0].weight = 9999; f.workouts[0].sets[0].rpe = 15
  f.bodyWeights![0].weight = 5
  const plan = planImport(parse(f), [], 'sostituisci')
  assert.equal(plan.scartati, 0)
  assert.deepEqual(plan.conteggi, { esercizi: 2, allenamenti: 1, serie: 3, record: 1, pesate: 1, schede: 0, misure: 0 })
  const ex = plan.put.find((p) => p.kind === 'exercise')!.data as { name: string; notes: string; incrementStep: number; restSeconds: number }
  assert.deepEqual([ex.name.length, ex.notes.length, ex.incrementStep, ex.restSeconds], [80, 2000, 0.01, 3600])
})

test('sweepPhotos: tiene la foto richiamata da un documento vivo di qualsiasi tipo, toglie le altre vecchie', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('s', 'a@b.it', 'a', 'A').id
    const old = Date.now() - 3 * 24 * 3600 * 1000
    const sha = (c: string) => c.repeat(64)
    const bytes = new Uint8Array([1, 2, 3])
    const photos = new Map([[sha('a'), bytes], [sha('b'), bytes], [sha('c'), bytes], [sha('d'), bytes]])
    // la foto è nel campo `photo` di un documento che non è un esercizio (inserito diretto: parseDoc lo toglierebbe)
    const put = [
      { kind: 'template', uuid: U(1), data: { photo: sha('a') } },
      { kind: 'exercise', uuid: U(2), data: { photo: sha('c') } },
    ] as unknown as Parameters<typeof s.applyPlan>[1]['put']
    s.applyPlan(uid, { photos, del: [], put }, old)
    s.applyPlan(uid, { photos: new Map(), put: [], del: [{ kind: 'exercise', uuid: U(2) }] }, old)
    assert.equal(s.sweepPhotos(), 3, 'b (nessuno la richiama), c (solo un documento eliminato) e d')
    assert.ok(s.getPhoto(uid, sha('a')), 'richiamata da un documento vivo non esercizio: resta')
    for (const c of ['b', 'c', 'd']) assert.equal(s.getPhoto(uid, sha(c)), null)
  } finally { done() }
})

// ---- campi della fase 0 -------------------------------------------------------------------------------------------------------

const row = (n: number, extra: object = {}) => ({ id: U(700 + n), type: 'normal', weight: 60, repsMin: 8, repsMax: 10, ...extra })
/** Un file con ogni campo nuovo: misura, tipo/durata/distanza delle serie, serie previste, recupero, nota, superset. */
function phase0(): BackupFile {
  const item = (n: number, extra: object) => ({ exerciseUUID: U(n), sets: 2, repsMin: 8, repsMax: 10, weight: 60, ...extra })
  const plan = [
    item(1, { rows: [row(1), row(2, { type: 'warmup', weight: undefined, repsMin: 0, repsMax: 0, seconds: 30, distance: 12.5 })], rest: 0, note: 'piano', superset: 2, today: 'solo oggi' }),
    item(2, { rest: 90 }),
  ]
  return {
    version: 1, exportedAt: '2026-10-07T16:54:28Z',
    exercises: [
      { uuid: U(1), name: 'Corsa', muscleGroup: 'gambe', notes: '', incrementStep: 1, sortIndex: 0, isArchived: false, createdAt: '2026-09-01T08:00:00Z', measure: 'distanceDuration', isCustom: true, equipment: 'other', records: [] },
      { uuid: U(2), name: 'Plank', muscleGroup: 'core', notes: '', incrementStep: 1, sortIndex: 1, isArchived: false, createdAt: '2026-09-01T08:00:00Z', measure: 'duration', records: [] },
      { uuid: U(3), name: 'Panca', muscleGroup: 'petto', notes: '', incrementStep: 2.5, sortIndex: 2, isArchived: false, createdAt: '2026-09-01T08:00:00Z', restOff: true, unit: 'lb', records: [] },
    ],
    workouts: [{ uuid: U(10), date: '2026-09-10T09:30:00Z', endedAt: '2026-09-10T10:30:00Z', note: '', focus: '', name: 'Misto', plan, paused: 600, sets: [
      { uuid: U(20), exerciseUUID: U(1), weight: 0, reps: 0, isWarmup: false, order: 0, createdAt: '2026-09-10T10:00:00Z', isPersonalRecord: true, seconds: 300, distance: 1000.5 },
      { uuid: U(21), exerciseUUID: U(2), weight: 0, reps: 0, isWarmup: false, order: 1, createdAt: '2026-09-10T10:10:00Z', isPersonalRecord: true, seconds: 60 },
      { uuid: U(22), exerciseUUID: U(3), weight: 80, reps: 5, isWarmup: false, order: 2, createdAt: '2026-09-10T10:20:00Z', isPersonalRecord: true, type: 'drop' },
    ] }],
    templates: [{ uuid: U(30), name: 'Giorno', sortIndex: 0, createdAt: '2026-09-01T08:00:00Z', items: plan }],
  }
}

test('backup: ogni campo nuovo passa da importa → esporta → reimporta senza perdite', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('sub-p0', 'p@b.it', 'p', 'P').id
    s.applyPlan(uid, planImport(parse(phase0()), [], 'sostituisci'))
    const live = s.live(uid)
    const ex = (n: number) => live.find((d) => d.uuid === U(n))!.data as Record<string, any>
    assert.deepEqual([ex(1).measure, ex(2).measure, 'measure' in ex(3)], ['distanceDuration', 'duration', false])
    assert.deepEqual([ex(1).equipment, 'equipment' in ex(2)], ['other', false])
    assert.deepEqual(['type', 'seconds', 'distance'].map((k) => ex(20)[k]), [undefined, 300, 1000.5])
    assert.deepEqual([ex(3).restOff, 'restOff' in ex(1), ex(3).unit, 'unit' in ex(1)], [true, false, 'lb', false])
    assert.equal(ex(22).type, 'drop')
    assert.deepEqual([ex(10).paused, 'pausedAt' in ex(10)], [600, false])
    const plan = ex(10).plan as Record<string, any>[]
    assert.deepEqual(plan[0].rows[1], { id: U(702), type: 'warmup', weight: null, repsMin: 0, repsMax: 0, seconds: 30, distance: 12.5 })
    assert.deepEqual([plan[0].rest, plan[0].note, plan[0].superset, plan[0].today, plan[1].rest, 'rows' in plan[1], 'note' in plan[1], 'today' in plan[1]], [0, 'piano', 2, 'solo oggi', 90, false, false, false])
    assert.deepEqual(ex(30).items, plan)

    const out = exportBackup(live, photoOf(s, uid), Date.parse('2026-10-14T12:00:00Z'))
    const text = serializeBackup(out)
    assert.ok(!text.includes('null'), 'niente null: i valori di base si omettono')
    assert.deepEqual(out.workouts[0].sets.map((x) => [x.type, x.seconds, x.distance]), [[undefined, 300, 1000.5], [undefined, 60, undefined], ['drop', undefined, undefined]])
    assert.deepEqual(out.exercises.map((e) => e.measure), ['distanceDuration', 'duration', undefined])
    assert.deepEqual(out.exercises.map((e) => e.unit), [undefined, undefined, 'lb'])
    assert.equal(out.workouts[0].paused, 600)
    assert.deepEqual(out.exercises.map((e) => e.equipment), ['other', undefined, undefined])
    // i record automatici dei tipi a durata e distanza portano i loro numeri
    assert.deepEqual(out.exercises[0].records.map((r) => [r.isEstimated, r.seconds, r.distance]), [[true, 300, 1000.5]])
    assert.deepEqual(out.exercises[1].records.map((r) => [r.isEstimated, r.seconds]), [[true, 60]])
    assert.deepEqual(out.workouts[0].sets.map((x) => x.isPersonalRecord), [true, true, true])

    const again = planImport(parse(JSON.parse(text)), [], 'sostituisci')
    assert.equal(again.orfani, 0, 'i record automatici di durata e distanza sono spiegati dalle serie')
    assert.equal(again.scartati, 0)
    const byKey = new Map(again.put.map((p) => [`${p.kind}:${p.uuid}`, p.data as Record<string, any>]))
    for (const d of live) assert.deepEqual(byKey.get(`${d.kind}:${d.uuid}`), d.data, `${d.kind} ${d.uuid}`)
    // e il file riesportato è identico
    const s2 = store()
    try {
      const u2 = s2.s.upsertUser('sub-p1', 'q@b.it', 'q', 'Q').id
      s2.s.applyPlan(u2, again)
      assert.equal(serializeBackup(exportBackup(s2.s.live(u2), photoOf(s2.s, u2), Date.parse('2026-10-14T12:00:00Z'))), text)
    } finally { s2.done() }
  } finally { done() }
})

test('backup: un file senza i campi nuovi si importa con i valori di base, e non ne scrive', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('sub-p2', 'r@b.it', 'r', 'R').id
    const file = sample()
    file.templates = [{ uuid: U(30), name: 'Giorno', sortIndex: 0, createdAt: '2026-09-01T08:00:00Z', items: [{ exerciseUUID: U(1), sets: 3, repsMin: 8, repsMax: 10, weight: 50 }] }]
    file.workouts[0].plan = file.templates[0].items
    s.applyPlan(uid, planImport(parse(file), [], 'sostituisci'))
    const text = JSON.stringify(s.live(uid))
    for (const k of ['measure', 'equipment', 'seconds', 'distance', '"type"', 'rows', '"rest"', 'superset', 'today', 'restOff', 'paused', '"unit"']) assert.ok(!text.includes(k), k)
    for (const d of s.live(uid)) {
      const o = d.data as unknown as Record<string, unknown>
      for (const k of ['measure', 'equipment', 'seconds', 'distance', 'type']) assert.ok(!(k in o), `${d.kind}.${k}`)
      if (d.kind === 'template') assert.deepEqual(o.items, [{ exercise: U(1), sets: 3, repsMin: 8, repsMax: 10, weight: 50 }])
    }
    const out = serializeBackup(exportBackup(s.live(uid), photoOf(s, uid), 0))
    for (const k of ['measure', 'equipment', 'seconds', 'distance', '"type"', '"rows"', '"rest"', 'superset', 'today', 'restOff', 'paused', '"unit"']) assert.ok(!out.includes(k), k)
  } finally { done() }
})

test('backup: valori nuovi fuori scala si riportano nei limiti, un id ripetuto ne prende uno nuovo; un tipo sconosciuto sparisce', () => {
  const file = phase0()
  const items = file.workouts[0].plan!
  items[0].rows = [row(1, { repsMax: 99999 }), row(1, { type: 'boh', seconds: 999999, distance: -4 })] as never
  items[0].rest = 99999; items[0].superset = 99; items[0].note = 'x'.repeat(900)
  file.workouts[0].sets[2].type = 'nuovo'; file.workouts[0].sets[0].seconds = -5
  file.exercises[2].measure = 'altro'; file.exercises[2].equipment = 'altro'
  const plan = planImport(parse(file), [], 'sostituisci')
  assert.equal(plan.scartati, 0)
  const w = plan.put.find((p) => p.kind === 'workout')!.data as { plan: Record<string, any>[] }
  const [a, b] = w.plan[0].rows
  assert.deepEqual([a.repsMax, b.type, b.seconds, b.distance], [1000, 'normal', 86400, 0])
  assert.notEqual(a.id, b.id)
  assert.deepEqual([w.plan[0].rest, w.plan[0].superset, w.plan[0].note.length], [3600, 20, 500])
  const sets = plan.put.filter((p) => p.kind === 'set').map((p) => p.data as Record<string, any>)
  assert.ok(!('type' in sets.find((x) => x.reps === 5)!))
  assert.equal(sets.find((x) => x.seconds === 0)?.seconds, 0)
  assert.ok(!('measure' in (plan.put.find((p) => p.uuid === U(3))!.data as object)) && !('equipment' in (plan.put.find((p) => p.uuid === U(3))!.data as object)))
})

test('backup: importare in «unisci» non toglie i campi nuovi all\'esercizio che c\'è già', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('sub-p3', 's@b.it', 's', 'S').id
    s.applyPlan(uid, planImport(parse(phase0()), [], 'sostituisci'))
    const old = sample()
    old.exercises[0].uuid = U(1); old.exercises[0].name = 'Corsa'
    old.workouts = []
    s.applyPlan(uid, planImport(parse(old), s.live(uid), 'unisci'))
    assert.equal((s.live(uid).find((d) => d.uuid === U(1))!.data as { measure?: string }).measure, 'distanceDuration')
  } finally { done() }
})

test('allenamento con foto e visibilità: esporta e reimporta, un file vecchio resta com\'era; sweepPhotos le protegge', () => {
  const { s, done } = store()
  try {
    const uid = s.upsertUser('s', 'a@b.it', 'a', 'A').id
    const J = (n: number) => Buffer.from([0xff, 0xd8, 0xff, 0xdb, n, 2, 3, 4]).toString('base64')
    const file = sample()
    file.workouts[0] = { ...file.workouts[0], photos: [J(5), J(6), J(5), 'non-un-jpeg'], visibility: 'friends' }
    const plan = planImport(parse(file), [], 'sostituisci')
    const w = plan.put.find((p) => p.kind === 'workout')!.data as { photos: string[]; visibility: string }
    assert.equal(w.photos.length, 2, 'doppioni e file non JPEG scartati')
    assert.equal(w.visibility, 'friends')
    const old3 = Date.now() - 3 * 24 * 3600 * 1000
    s.applyPlan(uid, plan, old3)
    s.sweepPhotos()
    const out = exportBackup(s.live(uid), photoOf(s, uid))
    assert.deepEqual(out.workouts[0].photos?.slice().sort(), [J(5), J(6)].sort(), 'le foto dell\'allenamento sopravvivono alla pulizia')
    assert.equal(out.workouts[0].visibility, 'friends')
    // un file senza i campi nuovi: niente foto, niente visibilità
    const old = planImport(parse(sample()), [], 'sostituisci').put.find((p) => p.kind === 'workout')!.data as Record<string, unknown>
    assert.ok(!('photos' in old) && !('visibility' in old))
    // un valore di visibilità sconosciuto vale «solo tu»
    const odd = sample(); odd.workouts[0] = { ...odd.workouts[0], visibility: 'tutti' }
    assert.ok(!('visibility' in (planImport(parse(odd), [], 'sostituisci').put.find((p) => p.kind === 'workout')!.data as object)))
    // cancellato l'allenamento, le sue foto vanno via
    s.applyPlan(uid, { photos: new Map(), put: [], del: [{ kind: 'workout', uuid: U(10) }] }, old3)
    assert.equal(s.sweepPhotos() >= 2, true)
  } finally { done() }
})
