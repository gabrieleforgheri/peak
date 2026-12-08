// Prova a secco di src/lib/live.ts senza browser (vite con i rune compilati per il client): spunta, doppio tocco, valori nella riga, tipi,
// RPE, superset, recupero, note. Uso: cd web && node scripts/check-live.mjs
import { createServer } from 'vite'
import { svelte } from '@sveltejs/vite-plugin-svelte'
import { fileURLToPath } from 'node:url'

const mem = new Map()
globalThis.localStorage = { getItem: (k) => mem.get(k) ?? null, setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k) }
globalThis.sessionStorage = globalThis.localStorage
globalThis.document = { documentElement: {}, addEventListener() {}, visibilityState: 'visible' }
globalThis.matchMedia = () => ({ matches: false })
globalThis.window = globalThis
globalThis.indexedDB = undefined
globalThis.fetch = async () => { throw new Error('no net') }

const root = fileURLToPath(new URL('..', import.meta.url)).replace(/\/$/, '')
const server = await createServer({
	root, configFile: false, logLevel: 'error', appType: 'custom', server: { middlewareMode: true, fs: { allow: ['..'] } },
	plugins: [svelte({ compilerOptions: { generate: 'client' } })],
	resolve: { alias: { '@common': fileURLToPath(new URL('../common', 'file://' + root + '/')) }, conditions: ['browser'] },
	define: { __APP_VERSION__: '"t"' },
	ssr: { noExternal: ['svelte'] },
})
const load = (p) => server.ssrLoadModule(p)
const store = await load('/src/lib/store.svelte.ts')
const actions = await load('/src/lib/actions.ts')
const live = await load('/src/lib/live.ts')
const { newUuid } = await load('/@fs' + fileURLToPath(new URL('../common/docs.ts', 'file://' + root + '/')))

const assert = (await import('node:assert/strict')).default
const { put, getModel } = store
const U = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`
const iso = (ms) => new Date(ms).toISOString().replace('.000Z', 'Z')
const exDoc = (name, extra = {}) => ({ name, muscleGroup: 'petto', notes: '', incrementStep: 2.5, sortIndex: 0, isArchived: false, createdAt: iso(Date.now() - 1e9), glyph: '', photo: '', photoOffset: 0, isUnilateral: false, restSeconds: 0, catalog: '', hidden: false, custom: true, muscles: [], view: '', barWeight: 0, weightDisplay: 'absolute', plateLoaded: false, perSide: false, ...extra })
put('exercise', U(1), exDoc('Panca'))
put('exercise', U(2), exDoc('Plank', { measure: 'duration' }))
// un allenamento vecchio, concluso, con due serie di panca
put('workout', U(10), { date: iso(Date.now() - 86400000), endedAt: iso(Date.now() - 80000000), note: '', name: '', focus: '', template: '', plan: [] })
put('set', U(11), { workout: U(10), exercise: U(1), weight: 60, reps: 8, rpe: null, isWarmup: false, order: 0, createdAt: iso(Date.now() - 86000000), noRecord: false, singleArm: false })
put('set', U(12), { workout: U(10), exercise: U(1), weight: 62.5, reps: 6, rpe: null, isWarmup: false, order: 1, createdAt: iso(Date.now() - 85000000), noRecord: false, singleArm: false })
// quello in corso, vecchio stile: la panca con sets 3 e senza rows
const wk = actions.startWorkout('', [])
actions.patchWorkout(wk, { plan: [{ exercise: U(1), sets: 3, repsMin: 8, repsMax: 10, weight: null }] })
const W = () => getModel().wkById.get(wk)
const ctx = { measure: undefined, arm: false, prev: null, hint: null }

// 1) aprire non converte
assert.equal(W().plan[0].rows, undefined)
// 2) spuntare con campi vuoti e niente grigio: manca il peso, niente scritto
let r = live.toggleRow(wk, U(1), 'v0', ctx)
assert.deepEqual([r.kind, r.field], ['missing', 'weight'])
assert.equal(W().plan[0].rows, undefined)
assert.equal(W().sets.length, 0)
// 3) col grigio della volta scorsa spunta: converte, crea la serie con l'uuid della riga
r = live.toggleRow(wk, U(1), 'v0', { ...ctx, prev: { weight: 60, reps: 8 } })
assert.equal(r.kind, 'ticked')
assert.equal(W().plan[0].rows.length, 3)
assert.equal(W().sets.length, 1)
assert.equal(W().sets[0].uuid, r.uuid)
assert.equal(W().sets[0].weight, 60)
assert.equal(W().plan[0].rows[0].weight, 60, 'i valori restano nella riga')
// 4) un secondo tocco subito dopo è ignorato (doppio tocco)
assert.equal(live.toggleRow(wk, U(1), r.uuid, ctx).kind, 'ignored')
assert.equal(W().sets.length, 1)
await new Promise((s) => setTimeout(s, 450))
// 5) togliere la spunta cancella la serie, la riga resta con i suoi valori; rispuntare ricrea lo stesso uuid
assert.equal(live.toggleRow(wk, U(1), r.uuid, ctx).kind, 'unticked')
assert.equal(W().sets.length, 0)
assert.equal(W().plan[0].rows[0].weight, 60)
await new Promise((s) => setTimeout(s, 450))
const again = live.toggleRow(wk, U(1), r.uuid, ctx)
assert.deepEqual([again.kind, again.uuid], ['ticked', r.uuid])
// 6) scrivere nella riga non spuntata: cambia la riga; nella spuntata: anche la serie
const rows = W().plan[0].rows
live.editRow(wk, U(1), rows[1].id, { weight: 65, reps: 5 })
assert.deepEqual([W().plan[0].rows[1].weight, W().plan[0].rows[1].repsMin, W().plan[0].rows[1].repsMax], [65, 5, 5])
live.editRow(wk, U(1), rows[0].id, { weight: 70 })
assert.equal(W().sets[0].weight, 70)
assert.equal(W().plan[0].rows[0].weight, 70)
// 7) tipo di serie: drop sulla riga spuntata cambia la serie
live.editRow(wk, U(1), rows[0].id, { type: 'drop' })
assert.equal(W().sets[0].type, 'drop')
live.editRow(wk, U(1), rows[0].id, { type: 'normal' })
assert.ok(!('type' in W().sets[0]) || W().sets[0].type === undefined)
// 8) aggiungere e togliere righe, vecchi campi aggiornati
live.addRow(wk, U(1))
assert.equal(W().plan[0].rows.length, 4)
assert.equal(W().plan[0].sets, 4)
live.removeRow(wk, U(1), rows[2].id)
assert.equal(W().plan[0].rows.length, 3)
live.removeRow(wk, U(1), rows[0].id) // spuntata: via anche la serie
assert.equal(W().sets.length, 0)
// 9) RPE di una riga non spuntata: tenuto da parte, poi sulla serie
live.setRpe(wk, U(1), rows[1].id, 8.5)
await new Promise((s) => setTimeout(s, 450))
const t2 = live.toggleRow(wk, U(1), rows[1].id, ctx)
assert.equal(t2.kind, 'ticked')
assert.equal(W().sets[0].rpe, 8.5)
// 10) aggiungere un esercizio fatto: tante righe quante serie l'ultima volta
const ex1 = getModel().exById.get(U(1))
const model = getModel()
const added = live.addExercises(wk, [model.exById.get(U(2))])
assert.deepEqual(added, [U(2)])
assert.equal(W().plan.find((i) => i.exercise === U(2)).rows.length, 1)
// panca già in lista: niente
assert.deepEqual(live.addExercises(wk, [ex1]), [])
// 11) esercizio a durata: spunta con i secondi
const plank = W().plan.find((i) => i.exercise === U(2)).rows[0]
assert.equal(live.toggleRow(wk, U(2), plank.id, { ...ctx, measure: 'duration' }).field, 'seconds')
live.editRow(wk, U(2), plank.id, { seconds: 45 })
await new Promise((s) => setTimeout(s, 450))
const t3 = live.toggleRow(wk, U(2), plank.id, { ...ctx, measure: 'duration' })
assert.equal(t3.kind, 'ticked')
const ps = W().sets.find((s) => s.exercise === U(2))
assert.deepEqual([ps.seconds, ps.reps, ps.weight], [45, 0, 0])
// 12) superset e riordino
live.addExercises(wk, [])
live.setSuperset(wk, [U(1), U(2)])
assert.deepEqual(W().plan.map((i) => i.superset), [1, 1])
live.clearSuperset(wk, U(2))
assert.deepEqual(W().plan.map((i) => i.superset), [undefined, undefined])
live.reorderExercises(wk, [U(2), U(1)])
assert.deepEqual(W().plan.map((i) => i.exercise), [U(2), U(1)])
// 13) recupero per macchinario e note
live.setExerciseRest(wk, U(1), 'off')
assert.equal(getModel().exById.get(U(1)).restOff, true)
live.setExerciseRest(wk, U(1), 90)
assert.deepEqual([getModel().exById.get(U(1)).restOff, getModel().exById.get(U(1)).restSeconds], [undefined, 90])
live.setNote(wk, U(1), 'today', 'sedile 4')
assert.equal(W().plan.find((i) => i.exercise === U(1)).today, 'sedile 4')
live.setNote(wk, U(1), 'today', '')
assert.ok(!('today' in W().plan.find((i) => i.exercise === U(1))))
// 14) sostituire e togliere con serie fatte
live.removeExercise(wk, U(2))
assert.equal(W().sets.some((s) => s.exercise === U(2)), false)
assert.deepEqual(W().plan.map((i) => i.exercise), [U(1)])
// 15) un allenamento concluso non si converte mai: la riga si corregge sulla serie, la spunta non c'è, togliere una serie la cancella
const old = getModel().wkById.get(U(10))
assert.equal(old.plan.length, 0)
live.editRow(U(10), U(1), U(11), { weight: 61, reps: 9 })
const o2 = getModel().wkById.get(U(10))
assert.deepEqual([o2.sets.find((s) => s.uuid === U(11)).weight, o2.sets.find((s) => s.uuid === U(11)).reps], [61, 9])
assert.equal(o2.plan.length, 0, 'il piano di un allenamento concluso non cambia')
assert.equal(live.toggleRow(U(10), U(1), U(11), ctx).kind, 'ignored')
assert.equal(live.addRow(U(10), U(1)), null)
live.removeRow(U(10), U(1), U(12))
assert.equal(getModel().wkById.get(U(10)).sets.length, 1)
// 16) pausa e durata (1.14): in pausa il tempo si ferma, terminare in pausa la chiude, la durata passa dalla funzione comune
const fmt = await load('/src/lib/fmt.ts')
actions.setPaused(wk, true)
assert.ok(W().pausedAt)
const frozen = fmt.wkSeconds(W(), Date.now())
assert.equal(fmt.wkSeconds(W(), Date.now() + 600_000), frozen, 'in pausa la durata non cresce')
actions.setPaused(wk, false)
assert.ok(!('pausedAt' in W()))
actions.setPaused(wk, true)
actions.endWorkout(wk)
assert.ok(!('pausedAt' in W()) && W().endedMs !== null, 'terminando in pausa la pausa si chiude')
assert.equal(fmt.wkSeconds(W(), Date.now() + 600_000), fmt.wkSeconds(W(), Date.now()), 'concluso: la durata e fissa')
actions.editWorkoutTimes(wk, { seconds: 1800 })
assert.equal(fmt.wkSeconds(W()), 1800)
// 17) record in diretta (1.15): si calcolano sulle serie di prima; la prima volta di un esercizio non c'e' niente da festeggiare, ma il PR resta
put('exercise', U(3), exDoc('Croci'))
const first = actions.addSet(wk, U(3), 20, 12, false)
assert.equal(first.isPR, true, 'il massimale della prima volta resta nello storico')
assert.deepEqual(live.recordsOfSet(getModel().exById.get(U(3)), getModel().exById.get(U(3)).sets[0]), [])
const big = actions.addSet(wk, U(1), 100, 5, false)
const bigSet = getModel().exById.get(U(1)).sets.find((x) => x.uuid === big.uuid)
assert.deepEqual(live.recordsOfSet(getModel().exById.get(U(1)), bigSet), ['weight', 'oneRm'])
const warm = actions.addSet(wk, U(1), 200, 5, true)
assert.deepEqual(live.recordsOfSet(getModel().exById.get(U(1)), getModel().exById.get(U(1)).sets.find((x) => x.uuid === warm.uuid)), [], 'il riscaldamento non e un record')
// 18) riscaldamento in un colpo (1.10): le righe vanno in cima come 'warmup', il carico di arrivo viene dalla prima riga di lavoro
const wk2 = actions.startWorkout('', [])
actions.patchWorkout(wk2, { plan: [{ exercise: U(1), sets: 2, repsMin: 8, repsMax: 10, weight: 80 }] })
const W2 = () => getModel().wkById.get(wk2)
assert.equal(live.warmupTarget(W2(), getModel().exById.get(U(1))), 80)
assert.equal(live.insertWarmup(wk2, U(1), [{ weight: 40, reps: 10 }, { weight: 60, reps: 6 }]), 2)
const r2 = W2().plan[0].rows
assert.deepEqual(r2.map((r) => [r.type, r.weight]), [['warmup', 40], ['warmup', 60], ['normal', 80], ['normal', 80]])
assert.equal(W2().plan[0].sets, 2, 'i vecchi campi seguono le righe di lavoro')
assert.equal(live.insertWarmup(U(10), U(1), [{ weight: 40, reps: 10 }]), 0, 'un allenamento concluso non si tocca')
// 19) kg o lb per un solo macchinario (1.17): i dati restano in kg, il campo segue l'unita' del macchinario; senza, quella generale
actions.setExerciseUnit(U(1), 'lb')
const lbEx = getModel().exById.get(U(1))
assert.equal(lbEx.unit, 'lb')
const lbCodec = live.weightCodec(lbEx)
assert.deepEqual([lbCodec.unit, lbCodec.toField(45.359237), Math.round(lbCodec.toKg(100) * 100) / 100], ['lb', 100, 45.36])
assert.equal(live.weightCodec(getModel().exById.get(U(2))).unit, 'kg', 'gli altri seguono l\'unita\' generale')
actions.setExerciseUnit(U(1), undefined)
assert.ok(!('unit' in getModel().exById.get(U(1))), 'tornando alla generale la chiave sparisce')
console.log('live: ok')
await server.close()
process.exit(0)
