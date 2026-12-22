import { test } from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { newUuid, MAX_WEIGHT, cleanItems, EQUIPMENT, FIELD_FORMAT, FORMAT, KIND_FORMAT, KINDS, kindsNewerThan, LENGTH_FIELDS, parseDoc, parseIso, upgradeDoc, KEEP_IF_ABSENT, LEGACY_SETTINGS, SETTING_DEFAULTS } from './docs.ts'

const U = (n: number) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`
const item = { exercise: U(1), sets: 4, repsMin: 8, repsMax: 10, weight: 60 }

test('scheda: nome obbligatorio, righe ripulite, uuid in maiuscolo', () => {
  const ok = parseDoc('template', U(5), { name: ' Push 1 ', items: [{ ...item, exercise: U(1).toLowerCase(), weight: undefined }], sortIndex: 2, createdAt: '2026-10-01T08:00:00Z' })
  assert.deepEqual(ok, { data: { name: 'Push 1', items: [{ ...item, weight: null }], sortIndex: 2, createdAt: '2026-10-01T08:00:00Z', hidden: false, icon: '', program: '', weekday: -1 } })
  assert.deepEqual(parseDoc('template', U(5), { name: '  ', items: [], createdAt: '2026-10-01T08:00:00Z' }), { error: 'name' })
  assert.deepEqual(parseDoc('template', U(5), { name: 'x', items: 'no', createdAt: '2026-10-01T08:00:00Z' }), { error: 'items' })
})

test('righe: rip min ≤ max, intervalli, massimo di righe', () => {
  assert.equal(cleanItems([{ ...item, repsMin: 12, repsMax: 8 }]), null)
  assert.equal(cleanItems([{ ...item, sets: 21 }]), null)
  assert.equal(cleanItems([{ ...item, weight: -1 }]), null)
  assert.equal(cleanItems([{ ...item, exercise: 'x' }]), null)
  assert.equal(cleanItems(Array.from({ length: 61 }, () => item)), null)
  assert.deepEqual(cleanItems([{ exercise: U(1) }]), [{ exercise: U(1), sets: 0, repsMin: 0, repsMax: 0, weight: null }])
})

test('allenamento: i documenti vecchi, senza scheda né piano, restano validi', () => {
  const base = { date: '2026-10-01T08:00:00Z', endedAt: null, note: '', name: 'Push', focus: 'petto' }
  assert.deepEqual(parseDoc('workout', U(9), base), { data: { ...base, template: '', plan: [] } })
  assert.deepEqual(parseDoc('workout', U(9), { ...base, template: U(5), plan: [item] }), { data: { ...base, template: U(5), plan: [item] } })
  assert.deepEqual(parseDoc('workout', U(9), { ...base, template: 'no' }), { error: 'template' })
  assert.deepEqual(parseDoc('workout', U(9), { ...base, plan: [{ ...item, repsMin: 9, repsMax: 1 }] }), { error: 'plan' })
})

test('impostazioni tolte: restano in LEGACY_SETTINGS e non fra quelle vere', () => {
  for (const k of LEGACY_SETTINGS) assert.ok(!(k in SETTING_DEFAULTS), k)
  assert.deepEqual(parseDoc('setting', 'unit', { value: 'lb' }), { data: { value: 'lb' } })
})

test('upgradeDoc: un allenamento salvato prima delle schede prende scheda vuota e piano vuoto', () => {
  const old = { date: '2026-10-01T08:00:00Z', endedAt: null, note: '', name: '', focus: '' }
  assert.deepEqual(upgradeDoc('workout', old), { ...old, template: '', plan: [] })
  assert.deepEqual(upgradeDoc('exercise', old), { ...old, catalog: '', hidden: false, custom: false, muscles: [], view: '', barWeight: 0, weightDisplay: 'absolute', plateLoaded: false, perSide: false })
  assert.deepEqual(upgradeDoc('template', old), { ...old, hidden: false, icon: '', program: '', weekday: -1 })
  assert.deepEqual(upgradeDoc('set', old), { ...old, singleArm: false })
  assert.deepEqual(upgradeDoc('record', { ...old, singleArm: true }), { ...old, singleArm: true })
  assert.deepEqual(upgradeDoc('bodyweight', old), old)
})

test('esercizio: id del catalogo e nascosto', () => {
  const base = { name: 'Lat', muscleGroup: 'schiena', incrementStep: 5, createdAt: '2026-10-01T08:00:00Z' }
  const ok = parseDoc('exercise', U(1), { ...base, catalog: 'lat-pulldown', hidden: true }) as { data: { catalog: string; hidden: boolean } }
  assert.deepEqual([ok.data.catalog, ok.data.hidden], ['lat-pulldown', true])
  const plain = parseDoc('exercise', U(1), base) as { data: { catalog: string; hidden: boolean } }
  assert.deepEqual([plain.data.catalog, plain.data.hidden], ['', false])
  for (const bad of ['Lat Pulldown', 'lat_pulldown', 'x'.repeat(81), 5]) assert.deepEqual(parseDoc('exercise', U(1), { ...base, catalog: bad }), { error: 'catalog' })
})

test('obiettivo settimanale: intero da 0 a 7', () => {
  assert.deepEqual(parseDoc('setting', 'weeklyGoal', { value: 4 }), { data: { value: 4 } })
  assert.equal(SETTING_DEFAULTS.weeklyGoal, 0)
  // primo giorno della settimana nel calendario (4.5): chiave nuova, assente = lunedì
  assert.equal(SETTING_DEFAULTS.weekStart, 'mon')
  for (const ok of ['mon', 'sun', 'sat']) assert.deepEqual(parseDoc('setting', 'weekStart', { value: ok }), { data: { value: ok } })
  for (const bad of ['', 'tue', 1, null]) assert.deepEqual(parseDoc('setting', 'weekStart', { value: bad }), { error: 'value' })
  for (const bad of [-1, 8, 2.5, '3', null]) assert.deepEqual(parseDoc('setting', 'weeklyGoal', { value: bad }), { error: 'value' })
})

test('sesso e anno di nascita (livello di forza): facoltativi, vuoto e 0 = non detti', () => {
  assert.equal(SETTING_DEFAULTS.sex, ''); assert.equal(SETTING_DEFAULTS.birthYear, 0)
  for (const ok of ['', 'm', 'f']) assert.deepEqual(parseDoc('setting', 'sex', { value: ok }), { data: { value: ok } })
  for (const bad of ['M', 'x', 1, null]) assert.deepEqual(parseDoc('setting', 'sex', { value: bad }), { error: 'value' })
  for (const ok of [0, 1900, 1990, 2025]) assert.deepEqual(parseDoc('setting', 'birthYear', { value: ok }), { data: { value: ok } })
  for (const bad of [-1, 1899, 2026, 1990.5, '1990', null]) assert.deepEqual(parseDoc('setting', 'birthYear', { value: bad }), { error: 'value' })
})

test('allenatore (coach): vuoto o completo, con intervalli stretti; le chiavi sconosciute si perdono', () => {
  assert.equal(SETTING_DEFAULTS.coach, null); assert.deepEqual(SETTING_DEFAULTS.excludedExercises, [])
  const ok = { program: 'a0000000-0000-4000-8000-000000000001', level: 'intermediate', goal: 'muscle', equipment: ['cable', 'barbell'], days: 4, minutes: 60, focus: ['chest', 'biceps'], deload: false, startedAt: '2026-01-05T09:00:00Z' }
  assert.deepEqual(parseDoc('setting', 'coach', { value: null }), { data: { value: null } })
  // maiuscolo come gli altri uuid, attrezzi nell'ordine canonico, data a secondi interi, chiavi in più scartate
  assert.deepEqual(parseDoc('setting', 'coach', { value: { ...ok, extra: 1, startedAt: '2026-01-05T09:00:00.500Z' } }), {
    data: { value: { ...ok, program: 'A0000000-0000-4000-8000-000000000001', equipment: ['barbell', 'cable'], startedAt: '2026-01-05T09:00:00Z' } },
  })
  const bad: Record<string, unknown>[] = [
    { program: '' }, { program: 'x' }, { level: 'expert' }, { goal: 'endurance' }, { equipment: ['spoon'] }, { equipment: 'cable' }, { equipment: [...Array(12).fill('cable')] },
    { days: 0 }, { days: 8 }, { days: 2.5 }, { days: '3' }, { minutes: 19 }, { minutes: 121 }, { minutes: 45.5 },
    { focus: ['chest', 'biceps', 'triceps', 'abs', 'calves'] }, { focus: ['foot'] }, { focus: 'chest' }, { deload: 'no' }, { deload: undefined }, { startedAt: '2026-01-05' }, { startedAt: 5 },
  ]
  for (const b of bad) assert.deepEqual(parseDoc('setting', 'coach', { value: { ...ok, ...b } }), { error: 'value' }, JSON.stringify(b))
  for (const missing of Object.keys(ok)) { const { [missing]: _x, ...rest } = ok as Record<string, unknown>; assert.deepEqual(parseDoc('setting', 'coach', { value: rest }), { error: 'value' }, missing) }
  for (const v of ['x', 1, [], undefined]) assert.deepEqual(parseDoc('setting', 'coach', { value: v }), { error: 'value' })
  // il cardio è facoltativo (assente = la regola di prima), ma se c'è dev'essere uno dei tre
  for (const cardio of ['none', 'start', 'end']) assert.deepEqual(parseDoc('setting', 'coach', { value: { ...ok, cardio } }), { data: { value: { ...ok, program: 'A0000000-0000-4000-8000-000000000001', equipment: ['barbell', 'cable'], cardio } } })
  for (const cardio of ['both', 1, null]) assert.deepEqual(parseDoc('setting', 'coach', { value: { ...ok, cardio } }), { error: 'value' }, String(cardio))
  for (const days of [1, 7]) for (const minutes of [20, 120]) assert.ok('data' in parseDoc('setting', 'coach', { value: { ...ok, days, minutes } }))
})

test('esercizi esclusi dall\'allenatore: id del catalogo, senza doppioni, al massimo 300', () => {
  assert.deepEqual(parseDoc('setting', 'excludedExercises', { value: [] }), { data: { value: [] } })
  assert.deepEqual(parseDoc('setting', 'excludedExercises', { value: ['bench-press-barbell', 'push-up', 'push-up'] }), { data: { value: ['bench-press-barbell', 'push-up'] } })
  assert.ok('data' in parseDoc('setting', 'excludedExercises', { value: Array.from({ length: 300 }, (_, i) => `ex-${i}`) }))
  for (const bad of [Array.from({ length: 301 }, (_, i) => `ex-${i}`), ['Bench Press'], [''], ['a'.repeat(81)], [1], 'push-up', null, undefined]) {
    assert.deepEqual(parseDoc('setting', 'excludedExercises', { value: bad }), { error: 'value' })
  }
})

test('recupero dopo il riscaldamento: intero da 0 a 100, predefinito 50', () => {
  assert.equal(SETTING_DEFAULTS.warmupRestPercent, 50)
  for (const ok of [0, 25, 100]) assert.deepEqual(parseDoc('setting', 'warmupRestPercent', { value: ok }), { data: { value: ok } })
  for (const bad of [-1, 101, 12.5, '50', null]) assert.deepEqual(parseDoc('setting', 'warmupRestPercent', { value: bad }), { error: 'value' })
})

test('serie e massimali: singleArm è un booleano, assente = falso', () => {
  const set = { workout: U(1), exercise: null, weight: 40, reps: 8, order: 0, createdAt: '2026-10-01T08:00:00Z' }
  assert.equal((parseDoc('set', U(2), set) as { data: { singleArm: boolean } }).data.singleArm, false)
  assert.equal((parseDoc('set', U(2), { ...set, singleArm: true }) as { data: { singleArm: boolean } }).data.singleArm, true)
  const rec = { exercise: U(1), date: '2026-10-01T08:00:00Z', weight: 40, reps: 8 }
  assert.equal((parseDoc('record', U(3), rec) as { data: { singleArm: boolean } }).data.singleArm, false)
  assert.equal((parseDoc('record', U(3), { ...rec, singleArm: true }) as { data: { singleArm: boolean } }).data.singleArm, true)
})

test('date ISO: le date impossibili non scorrono al giorno dopo', () => {
  assert.equal(parseIso('2026-02-28T10:00:00Z'), Date.UTC(2026, 1, 28, 10))
  assert.equal(parseIso('2024-02-29T10:00:00Z'), Date.UTC(2024, 1, 29, 10))
  assert.equal(parseIso('2026-02-30T10:00:00Z'), null)
  assert.equal(parseIso('2026-13-01T10:00:00Z'), null)
  assert.equal(parseIso('2026-01-01T24:00:00Z'), null)
  assert.equal(parseIso('2026-01-01T10:00:00.250Z'), Date.UTC(2026, 0, 1, 10))
})

test('macchinario: limbs valido o assente, e resta se un client vecchio non lo manda', () => {
  const ex = { name: 'Leg ext', muscleGroup: 'gambe', incrementStep: 5, createdAt: '2026-10-01T08:00:00Z' }
  assert.equal((parseDoc('exercise', U(1), { ...ex, limbs: 'either' }) as { data: { limbs?: string } }).data.limbs, 'either')
  assert.equal((parseDoc('exercise', U(1), { ...ex, limbs: 'tre' }) as { data: { limbs?: string } }).data.limbs, undefined)
  assert.equal((parseDoc('exercise', U(1), ex) as { data: { limbs?: string } }).data.limbs, undefined)
  assert.ok(KEEP_IF_ABSENT.exercise?.includes('limbs'))
})

// ---- campi nati con la fase 0: assenti quando hanno il valore di base --------------------------------------------------------

const R = (n: number, extra: object = {}) => ({ id: U(100 + n), type: 'normal', weight: 60, repsMin: 8, repsMax: 10, ...extra })

test('righe: serie previste, recupero, nota e superset si tengono; ciò che ha il valore di base sparisce', () => {
  const full = { ...item, rows: [R(1), R(2, { type: 'warmup', weight: null, seconds: 30, distance: 400.5 })], rest: 0, note: 'piano', superset: 2 }
  const [a] = cleanItems([{ ...full, rows: [R(1), R(2, { id: U(102).toLowerCase(), type: 'warmup', weight: null, seconds: 30, distance: 400.5 })] }])!
  assert.deepEqual(a, { ...full, rows: [R(1), { ...R(2, { type: 'warmup', weight: null }), seconds: 30, distance: 400.5 }] })
  const [b] = cleanItems([{ ...item, rows: [], note: '', rest: null, superset: null }])!
  assert.deepEqual(b, item, 'rows [], note vuota, null: tutto assente, mai scritto come valore di base')
  assert.ok(!('rows' in b) && !('note' in b) && !('rest' in b) && !('superset' in b))
  assert.deepEqual(cleanItems([{ ...item, rest: 0 }])![0].rest, 0, 'recupero 0 = timer spento, non è il valore di base')
})

test('righe: fuori intervallo o malformate fanno fallire il documento', () => {
  const bad = (extra: object) => assert.equal(cleanItems([{ ...item, ...extra }]), null, JSON.stringify(extra))
  bad({ rest: 3601 }); bad({ rest: -1 }); bad({ rest: 1.5 }); bad({ note: 'x'.repeat(501) }); bad({ note: 5 })
  bad({ superset: 0 }); bad({ superset: 21 }); bad({ rows: 'no' }); bad({ rows: Array.from({ length: 31 }, (_, k) => R(k)) })
  bad({ rows: [R(1, { type: 'strano' })] }); bad({ rows: [R(1, { id: 'x' })] }); bad({ rows: [R(1, { weight: 2001 })] })
  bad({ rows: [R(1, { repsMin: 11, repsMax: 10 })] }); bad({ rows: [R(1, { repsMax: 1001 })] }); bad({ rows: [R(1, { seconds: 86401 })] })
  bad({ rows: [R(1, { distance: 1e6 + 1 })] }); bad({ rows: [R(1, { distance: -1 })] })
  assert.equal(cleanItems([{ ...item, rows: Array.from({ length: 30 }, (_, k) => R(k)) }])![0].rows!.length, 30)
})

test('righe: un id di serie prevista ripetuto nel piano è rifiutato, anche fra righe diverse', () => {
  assert.equal(cleanItems([{ ...item, rows: [R(1), R(1)] }]), null)
  assert.equal(cleanItems([{ ...item, rows: [R(1)] }, { ...item, exercise: U(2), rows: [R(1)] }]), null)
  assert.equal(cleanItems([{ ...item, rows: [R(1)] }, { ...item, exercise: U(2), rows: [R(2)] }])!.length, 2)
  assert.deepEqual(parseDoc('workout', U(9), { date: '2026-10-01T08:00:00Z', plan: [{ ...item, rows: [R(1), R(1)] }] }), { error: 'plan' })
})

test('scheda e allenamento: i campi nuovi passano da parseDoc; un documento senza non ne guadagna', () => {
  const it = { ...item, rows: [R(1)], rest: 45, note: 'n', superset: 1 }
  const t = parseDoc('template', U(5), { name: 'A', items: [it], createdAt: '2026-10-01T08:00:00Z' }) as { data: { items: unknown[] } }
  assert.deepEqual(t.data.items, [it])
  const w = parseDoc('workout', U(9), { date: '2026-10-01T08:00:00Z', plan: [it] }) as { data: { plan: unknown[] } }
  assert.deepEqual(w.data.plan, [it])
  assert.deepEqual(Object.keys((parseDoc('workout', U(9), { date: '2026-10-01T08:00:00Z', plan: [item] }) as { data: { plan: object[] } }).data.plan[0]), Object.keys(item))
})

test('serie: tipo, durata e distanza; sconosciuto o normale = assente, fuori scala = documento rifiutato', () => {
  const set = { workout: U(1), exercise: null, weight: 40, reps: 8, order: 0, createdAt: '2026-10-01T08:00:00Z' }
  const data = (extra: object) => (parseDoc('set', U(2), { ...set, ...extra }) as unknown as { data: Record<string, unknown> }).data
  assert.deepEqual(Object.keys(data({})).sort(), ['createdAt', 'exercise', 'isWarmup', 'noRecord', 'order', 'reps', 'rpe', 'singleArm', 'weight', 'workout'])
  assert.equal(data({ type: 'failure' }).type, 'failure')
  assert.equal(data({ type: 'drop' }).type, 'drop')
  for (const t of ['normal', 'warmup', 'nuovo', '', null, 3]) assert.ok(!('type' in data({ type: t })), String(t))
  assert.deepEqual([data({ seconds: 90, distance: 250.5 }).seconds, data({ seconds: 90, distance: 250.5 }).distance], [90, 250.5])
  assert.equal(data({ seconds: 0 }).seconds, 0)
  assert.ok(!('seconds' in data({ seconds: null, distance: null })) && !('distance' in data({ distance: null })))
  for (const bad of [{ seconds: -1 }, { seconds: 86401 }, { seconds: 1.5 }, { seconds: '9' }]) assert.deepEqual(parseDoc('set', U(2), { ...set, ...bad }), { error: 'seconds' })
  for (const bad of [{ distance: -1 }, { distance: 1e6 + 1 }, { distance: '9' }]) assert.deepEqual(parseDoc('set', U(2), { ...set, ...bad }), { error: 'distance' })
})

test('esercizio: measure valido o assente; weightReps e sconosciuto tornano assenti', () => {
  const ex = { name: 'Trazioni', muscleGroup: 'schiena', incrementStep: 5, createdAt: '2026-10-01T08:00:00Z' }
  const measure = (m: unknown) => (parseDoc('exercise', U(1), { ...ex, measure: m }) as unknown as { data: Record<string, unknown> }).data
  for (const m of ['reps', 'weighted', 'assisted', 'duration', 'durationWeight', 'distanceDuration', 'weightDistance']) assert.equal(measure(m).measure, m)
  for (const m of ['weightReps', 'altro', '', null, 5]) assert.ok(!('measure' in measure(m)), String(m))
  assert.ok(!('measure' in (parseDoc('exercise', U(1), ex) as { data: object }).data))
})

// ---- campi della fase 1: nota di oggi, timer spento per un macchinario, impostazioni dell'allenamento ---------------------------------

test('fase 1: today si tiene, vuoto o assente sparisce, oltre 500 fa fallire il documento', () => {
  assert.equal(cleanItems([{ ...item, today: 'seggiolino al 4' }])![0].today, 'seggiolino al 4')
  for (const v of ['', null, undefined]) assert.ok(!('today' in cleanItems([{ ...item, today: v }])![0]), String(v))
  assert.equal(cleanItems([{ ...item, today: 'x'.repeat(501) }]), null)
  assert.equal(cleanItems([{ ...item, today: 5 }]), null)
  const w = parseDoc('workout', U(9), { date: '2026-10-01T08:00:00Z', plan: [{ ...item, today: 'oggi' }] }) as { data: { plan: { today?: string }[] } }
  assert.equal(w.data.plan[0].today, 'oggi')
})

test('fase 1: esercizio, restOff solo se vero; falso e altro tornano assenti', () => {
  const ex = { name: 'Trazioni', muscleGroup: 'schiena', incrementStep: 5, createdAt: '2026-10-01T08:00:00Z' }
  const data = (v: unknown) => (parseDoc('exercise', U(1), { ...ex, restOff: v }) as unknown as { data: Record<string, unknown> }).data
  assert.equal(data(true).restOff, true)
  for (const v of [false, 0, 'true', null, undefined]) assert.ok(!('restOff' in data(v)), String(v))
})

test('fase 1: allenamento, pause: paused 0..172800 intero, pausedAt data; assenti se di base', () => {
  const base = { date: '2026-10-01T08:00:00Z' }
  const data = (o: object) => (parseDoc('workout', U(9), { ...base, ...o }) as { data?: Record<string, unknown>; error?: string })
  assert.deepEqual([data({ paused: 600, pausedAt: '2026-10-01T08:30:00Z' }).data!.paused, data({ paused: 600, pausedAt: '2026-10-01T08:30:00Z' }).data!.pausedAt], [600, '2026-10-01T08:30:00Z'])
  for (const o of [{}, { paused: 0 }, { paused: null, pausedAt: null }]) { const d = data(o).data!; assert.ok(!('paused' in d) && !('pausedAt' in d), JSON.stringify(o)) }
  assert.equal(data({ paused: 172_800 }).data!.paused, 172_800)
  for (const [o, f] of [[{ paused: -1 }, 'paused'], [{ paused: 172_801 }, 'paused'], [{ paused: 1.5 }, 'paused'], [{ paused: '5' }, 'paused'], [{ pausedAt: 'ieri' }, 'pausedAt']] as const) assert.deepEqual(data(o), { error: f }, JSON.stringify(o))
})

test('fase 1: esercizio, unit solo kg o lb; altro torna assente', () => {
  const ex = { name: 'Trazioni', muscleGroup: 'schiena', incrementStep: 5, createdAt: '2026-10-01T08:00:00Z' }
  const data = (v: unknown) => (parseDoc('exercise', U(1), { ...ex, unit: v }) as unknown as { data: Record<string, unknown> }).data
  assert.equal(data('lb').unit, 'lb')
  assert.equal(data('kg').unit, 'kg')
  for (const v of ['', 'oz', 1, null, undefined]) assert.ok(!('unit' in data(v)), String(v))
})

test('fase 1: impostazioni keepAwake, warmupInStats e volumi con i valori di base', () => {
  assert.deepEqual([SETTING_DEFAULTS.keepAwake, SETTING_DEFAULTS.warmupInStats, SETTING_DEFAULTS.timerVolume, SETTING_DEFAULTS.checkVolume, SETTING_DEFAULTS.recordVolume], [false, false, 100, 80, 80])
  const v = (k: string, value: unknown) => (parseDoc('setting', k, { value }) as { data?: { value: unknown }; error?: string })
  assert.equal(v('keepAwake', true).data!.value, true)
  assert.equal(v('warmupInStats', true).data!.value, true)
  for (const k of ['timerVolume', 'checkVolume', 'recordVolume']) {
    assert.equal(v(k, 0).data!.value, 0, k)
    assert.equal(v(k, 100).data!.value, 100, k)
    for (const bad of [-1, 101, 50.5, '50', null]) assert.deepEqual(v(k, bad), { error: 'value' }, `${k} ${bad}`)
  }
  for (const k of ['keepAwake', 'warmupInStats']) assert.deepEqual(v(k, 1), { error: 'value' }, k)
})

test('fase 1: impostazioni rpeEnabled, previousFrom, supersetScroll con il loro valore di base', () => {
  assert.deepEqual([SETTING_DEFAULTS.rpeEnabled, SETTING_DEFAULTS.previousFrom, SETTING_DEFAULTS.supersetScroll], [false, 'any', true])
  const v = (k: string, value: unknown) => (parseDoc('setting', k, { value }) as { data?: { value: unknown }; error?: string })
  assert.equal(v('rpeEnabled', true).data!.value, true)
  assert.equal(v('supersetScroll', false).data!.value, false)
  assert.equal(v('previousFrom', 'template').data!.value, 'template')
  for (const [k, bad] of [['rpeEnabled', 'sì'], ['supersetScroll', 1], ['previousFrom', 'altro'], ['previousFrom', '']] as const) assert.deepEqual(v(k, bad), { error: 'value' }, `${k} ${bad}`)
})

test('fase 1: impostazione warmupSteps: fino a 8 passi, percentuale 0..100 e ripetizioni 1..50; di base 40, 60 e 80 %', () => {
  assert.deepEqual(SETTING_DEFAULTS.warmupSteps, [{ percent: 40, reps: 10 }, { percent: 60, reps: 6 }, { percent: 80, reps: 3 }])
  const v = (value: unknown) => (parseDoc('setting', 'warmupSteps', { value }) as { data?: { value: unknown }; error?: string })
  assert.deepEqual(v([{ percent: 0, reps: 10 }, { percent: 100, reps: 1, extra: 1 }]).data!.value, [{ percent: 0, reps: 10 }, { percent: 100, reps: 1 }])
  assert.deepEqual(v([]).data!.value, [])
  const eight = Array.from({ length: 8 }, () => ({ percent: 50, reps: 5 }))
  assert.equal((v(eight).data!.value as unknown[]).length, 8)
  for (const bad of [[...eight, { percent: 50, reps: 5 }], [{ percent: 101, reps: 5 }], [{ percent: -1, reps: 5 }], [{ percent: 50, reps: 0 }], [{ percent: 50, reps: 51 }], [{ percent: 50.5, reps: 5 }], [{ percent: 50 }], [5], 'x', null]) assert.deepEqual(v(bad), { error: 'value' }, JSON.stringify(bad))
})

test('fase 1: impostazione bars: fino a 12 sbarre con nome (30) e peso 0..200, id diversi', () => {
  assert.deepEqual(SETTING_DEFAULTS.bars, [])
  const v = (value: unknown) => (parseDoc('setting', 'bars', { value }) as { data?: { value: unknown }; error?: string })
  const ez = { id: 'A', name: 'EZ', weight: 10 }
  assert.deepEqual(v([ez, { id: 'B', name: 'Trap bar', weight: 25, extra: 1 }]).data!.value, [ez, { id: 'B', name: 'Trap bar', weight: 25 }])
  assert.deepEqual(v([]).data!.value, [])
  assert.equal((v(Array.from({ length: 12 }, (_, i) => ({ id: String(i), name: 'x', weight: 1 }))).data!.value as unknown[]).length, 12)
  const bad: unknown[] = [Array.from({ length: 13 }, (_, i) => ({ id: String(i), name: 'x', weight: 1 })), [{ ...ez, name: '' }], [{ ...ez, name: '   ' }], [{ ...ez, name: 'x'.repeat(31) }], [{ ...ez, weight: -1 }], [{ ...ez, weight: 201 }], [{ ...ez, id: '' }], [ez, ez], [5], 'x', null]
  for (const b of bad) assert.deepEqual(v(b), { error: 'value' }, JSON.stringify(b))
})

test('esercizio: equipment solo per i personalizzati, valido o assente', () => {
  const ex = { name: 'Mio', muscleGroup: 'schiena', incrementStep: 5, createdAt: '2026-10-01T08:00:00Z' }
  const data = (extra: object) => (parseDoc('exercise', U(1), { ...ex, ...extra }) as unknown as { data: Record<string, unknown> }).data
  for (const e of EQUIPMENT) assert.equal(data({ equipment: e }).equipment, e)
  for (const e of ['altro', '', null, 5]) assert.ok(!('equipment' in data({ equipment: e })), String(e))
  assert.ok(!('equipment' in data({})))
  // collegato al catalogo l'attrezzo è quello della voce: il campo non resta
  assert.ok(!('equipment' in data({ equipment: 'band', catalog: 'band-row' })))
  assert.ok(!KEEP_IF_ABSENT.exercise?.includes('equipment'), 'un client nuovo che lo toglie lo toglie davvero (vedi keepNew nel server)')
})

test('upgradeDoc non aggiunge i campi nuovi: assenti restano assenti (l\'hash dei documenti dell\'iPhone non deve cambiare)', () => {
  const old = { date: '2026-10-01T08:00:00Z', endedAt: null, note: '', name: '', focus: '' }
  for (const k of ['workout', 'exercise', 'template', 'set', 'record'] as const) {
    const out = upgradeDoc(k, old) as Record<string, unknown>
    for (const f of ['rows', 'rest', 'note2', 'superset', 'today', 'restOff', 'type', 'seconds', 'distance', 'measure']) assert.ok(!(f in out), `${k}.${f}`)
  }
})

test('allenamento: foto (al massimo 3, sha256) e visibilità restano assenti al valore di base', () => {
  const base = { date: '2026-10-01T08:00:00Z', endedAt: null, note: '', name: 'Push', focus: '' }
  const sha = (c: string) => c.repeat(64)
  const ok = parseDoc('workout', U(9), { ...base, photos: [sha('a'), sha('b'), sha('a')], visibility: 'friends' })
  assert.deepEqual(ok, { data: { ...base, template: '', plan: [], photos: [sha('a'), sha('b')], visibility: 'friends' } })
  assert.deepEqual(parseDoc('workout', U(9), { ...base, photos: [], visibility: 'me' }), { data: { ...base, template: '', plan: [] } }, 'array vuoto e «solo io» = assenti')
  assert.deepEqual(parseDoc('workout', U(9), { ...base, visibility: 'tutti' }), { data: { ...base, template: '', plan: [] } }, 'un valore sconosciuto vale «solo tu»')
  for (const bad of [[sha('a'), sha('b'), sha('c'), sha('d')], ['xyz'], [sha('A')], 'abc', [1]]) assert.deepEqual(parseDoc('workout', U(9), { ...base, photos: bad }), { error: 'photos' })
})

test('impostazioni: visibilità di base e amici silenziati', () => {
  assert.deepEqual(SETTING_DEFAULTS.defaultVisibility, '')
  for (const v of ['', 'me', 'friends']) assert.deepEqual(parseDoc('setting', 'defaultVisibility', { value: v }), { data: { value: v } })
  assert.deepEqual(parseDoc('setting', 'defaultVisibility', { value: 'tutti' }), { error: 'value' })
  assert.deepEqual(parseDoc('setting', 'mutedFriends', { value: ['ben', 'ann', 'ben'] }), { data: { value: ['ben', 'ann'] } })
  for (const bad of ['ben', [1], [''], ['x'.repeat(65)], Array.from({ length: 501 }, (_, i) => `u${i}`)]) assert.deepEqual(parseDoc('setting', 'mutedFriends', { value: bad }), { error: 'value' })
})

// Il formato per campo (FIELD_FORMAT): legge i campi che parseDoc, cleanItems e cleanRows leggono dal documento (`o.nome`) e li
// confronta con la tabella. I campi obbligatori sono elencati qui; ogni altro e' opzionale e DEVE stare nella tabella.
const REQUIRED: Record<string, string[]> = {
  setting: ['value'],
  exercise: ['name', 'muscleGroup', 'notes', 'incrementStep', 'sortIndex', 'createdAt', 'glyph', 'photo', 'photoOffset', 'restSeconds', 'catalog', 'muscles', 'view', 'barWeight', 'weightDisplay', 'plateLoaded', 'perSide', 'isArchived', 'isUnilateral', 'hidden', 'custom'],
  record: ['exercise', 'date', 'weight', 'reps', 'note', 'singleArm'],
  workout: ['date', 'endedAt', 'note', 'name', 'focus', 'template', 'plan'],
  set: ['workout', 'exercise', 'weight', 'reps', 'rpe', 'order', 'createdAt', 'isWarmup', 'noRecord', 'singleArm'],
  bodyweight: ['date', 'weight', 'fromHealth'],
  template: ['name', 'items', 'sortIndex', 'createdAt', 'icon', 'program', 'weekday', 'hidden'],
  program: ['name', 'sortIndex', 'createdAt', 'useDays'],
  measurement: ['date'],
  item: ['exercise', 'sets', 'repsMin', 'repsMax', 'weight'],
  row: ['id', 'type', 'weight', 'repsMin', 'repsMax'],
}

test('formato per campo: ogni campo opzionale che parseDoc legge ha la sua voce in FIELD_FORMAT', () => {
  const src = readFileSync(new URL('./docs.ts', import.meta.url), 'utf8')
  const body = (name: string) => src.match(new RegExp(`function ${name}\\([\\s\\S]*?\\n}\\n`))![0]
  const read = (text: string) => new Set([...text.matchAll(/\bo\.(\w+)/g)].map((m) => m[1]))
  const parse = body('parseDoc')
  const cases = parse.split(/\n    case '/).slice(1)
  const found: Record<string, Set<string>> = { item: read(body('cleanItems')), row: read(body('cleanRows')) }
  for (const c of cases) found[c.slice(0, c.indexOf("'"))] = read(c)
  assert.deepEqual(Object.keys(found).sort(), Object.keys(REQUIRED).sort(), 'un tipo nuovo: aggiungilo anche a REQUIRED in questo test')
  for (const [kind, fields] of Object.entries(found)) {
    const table = FIELD_FORMAT[kind as keyof typeof FIELD_FORMAT] ?? {}
    const optional = [...fields].filter((f) => !REQUIRED[kind].includes(f))
    // i campi di `measurement` che non si leggono come `o.nome` (le lunghezze) sono controllati sotto
    for (const f of optional) assert.ok(f in table, `"${kind}.${f}" e' opzionale ma manca in FIELD_FORMAT (common/docs.ts): aggiungilo col numero di formato SUCCESSIVO a FORMAT, alza FORMAT nel web e l'iPhone solo quando SyncDocs lo gestisce`)
    for (const f of Object.keys(table)) assert.ok(fields.has(f) || kind === 'measurement', `FIELD_FORMAT.${kind}.${f} non e' piu' letto da parseDoc: toglilo`)
    for (const f of REQUIRED[kind]) assert.ok(fields.has(f), `REQUIRED.${kind}.${f} non e' letto da parseDoc: aggiorna questo test`)
  }
  for (const f of LENGTH_FIELDS) assert.equal(FIELD_FORMAT.measurement![f], 2, f)
  const all = [...Object.values(FIELD_FORMAT), KIND_FORMAT].flatMap((t) => Object.values(t!))
  assert.ok(Math.max(...all) <= FORMAT, 'un campo nasce in un formato piu\' nuovo di FORMAT')
  assert.ok(all.includes(FORMAT), 'FORMAT non ha nessun campo: e\' salito per niente?')
  for (const kind of Object.keys(KIND_FORMAT)) assert.ok((KINDS as readonly string[]).includes(kind), kind)
})

test('formato per campo: quali tipi un client non conosce', () => {
  assert.deepEqual([kindsNewerThan(0), kindsNewerThan(1), kindsNewerThan(2), kindsNewerThan(FORMAT)], [['measurement'], ['measurement'], [], []])
})

test('un allenamento con un carico oltre MAX_WEIGHT si rifiuta: i campi del client si fermano prima', () => {
  const doc = (weight: number) => ({ date: '2026-01-01T10:00:00Z', endedAt: null, note: '', name: 'x', focus: '', template: '', plan: [{ exercise: newUuid(), sets: 1, repsMin: 5, repsMax: 5, weight }] })
  assert.ok('data' in parseDoc('workout', newUuid(), doc(MAX_WEIGHT)))
  assert.ok('error' in parseDoc('workout', newUuid(), doc(MAX_WEIGHT + 1)))
})
